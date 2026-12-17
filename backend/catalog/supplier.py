"""Local supplier review only. No stock, price, prescription decision or publication."""

import hashlib
import json
import re
import unicodedata
from decimal import Decimal
from pathlib import Path
from uuid import NAMESPACE_URL, uuid5
from zipfile import ZipFile

from django.conf import settings
from django.core.exceptions import ValidationError
from django.core.files import File
from django.db import connection, transaction
from django.utils import timezone
from openpyxl import load_workbook

from .models import (
    DosageForm,
    Manufacturer,
    Medicine,
    MedicineImage,
    SupplierReview,
    validate_catalog_image,
    validate_image_size,
)
from .sourced_import import IMPORTER, PROVENANCE_KEY, _digest, _fingerprint

NEW = "CONFIRMED NEW PRODUCT"
STATUSES = {
    NEW,
    "CONFIRMED EXISTING PRODUCT",
    "POSSIBLE DUPLICATE",
    "PACK INFORMATION INCOMPLETE",
    "IMAGE MISSING",
    "IMAGE CONFLICT",
    "PRICE CONFLICT",
    "PHARMACIST REVIEW REQUIRED",
}
IDENTITY = ("brand", "strength", "form", "pack", "maker")
PHOTO = ("photo_id", "photo_path", "photo_sha256", "original_photo_path", "original_photo_sha256")
FIELDS = (
    "sku",
    "row",
    "scope",
    "generic",
    "dari",
    "barcode",
    "unit",
    "source_price_afn",
    "approved_price_afn",
    "primary",
    "flags",
    "question",
    "matched_sku",
    "candidate_photo_ids",
    "batch_sale_afn",
    "photo_review",
    *IDENTITY,
    *PHOTO,
)


def norm(value):
    text = (
        unicodedata.normalize("NFKC", str(value or ""))
        .casefold()
        .translate(str.maketrans("يك", "یک"))
    )
    return "".join(
        str(unicodedata.decimal(c)) if c.isdecimal() else c
        for c in text
        if c.isalnum() or c in "./+"
    )


def check(ok, message):
    if not ok:
        raise ValidationError(message)


def sha(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def validate_files(data, workbook, archive, root):
    check(
        data["workbook"] == workbook.name and sha(workbook) == data["workbook_sha256"],
        "Workbook identity mismatch.",
    )
    check(
        data["archive"] == archive.name and sha(archive) == data["archive_sha256"],
        "Photo archive identity mismatch.",
    )
    book = load_workbook(workbook, read_only=True, data_only=True)
    try:
        sheet = book[data["worksheet"]]
        lines = {
            n: r
            for n, r in enumerate(sheet.iter_rows(values_only=True), 1)
            if r and re.fullmatch(r"MED-\d{4}", str(r[0])) and (r[1] or r[2])
        }
    finally:
        book.close()
    supplied = [r["row"] for r in data["rows"] if r["row"] is not None]
    check(
        set(lines) == set(supplied) and len(lines) == len(supplied),
        "Every named workbook row must appear exactly once.",
    )
    with ZipFile(archive) as z:
        names = z.namelist()
        seen = set()
        for row in data["rows"]:
            key = row["sku"]
            if row["row"] is not None:
                values = lines[row["row"]]
                check(values[0] == key, f"{key}: wrong source row.")
                if row["scope"] == "new":
                    raw, brand = norm(values[2]), norm(row["brand"])
                    suffix = raw.removeprefix(brand)
                    check(
                        raw == brand
                        or (
                            raw.startswith(brand)
                            and re.fullmatch(r"\d+ml", suffix)
                            and norm(row["pack"]).endswith(suffix)
                        ),
                        f"{key}: source brand mismatch.",
                    )
                    if row.get("draft_eligible"):
                        for index, field in (
                            (1, "generic"),
                            (3, "dari"),
                            (4, "strength"),
                            (5, "form"),
                            (7, "maker"),
                            (13, "barcode"),
                        ):
                            check(
                                norm(values[index]) == norm(row.get(field)),
                                f"{key}: {field} differs from the supplied pack.",
                            )
                        check(
                            norm(values[9]) + suffix == norm(row["pack"]),
                            f"{key}: pack size mismatch.",
                        )
            if not any(row.get(k) for k in PHOTO):
                continue
            check(all(row.get(k) for k in PHOTO), f"{key}: incomplete photo evidence.")
            source = row["original_photo_path"]
            check(
                names.count(source) == 1 and z.getinfo(source).file_size <= 25_000_000,
                f"{key}: invalid archive member.",
            )
            digest = hashlib.sha256(z.read(source)).hexdigest()
            check(
                digest == row["original_photo_sha256"] and digest not in seen,
                f"{key}: wrong or duplicated photograph.",
            )
            seen.add(digest)
            rel = row["photo_path"]
            target = (root / rel).resolve()
            check(
                re.fullmatch(r"photos/[A-Za-z0-9_-]+\.(jpg|jpeg|png|webp)", rel)
                and target.is_relative_to(root)
                and target.is_file(),
                f"{key}: invalid photo path.",
            )
            check(sha(target) == row["photo_sha256"], f"{key}: processed image changed.")
            with target.open("rb") as stream:
                f = File(stream)
                validate_image_size(f)
                validate_catalog_image(f)


def manifest(path, workbook, archive):
    data = json.loads(Path(path).read_text(encoding="utf-8-sig"))
    check(isinstance(data.get("rows"), list) and data["rows"], "No reviewed supplier lines.")
    validate_files(data, Path(workbook), Path(archive), Path(settings.MEDIA_ROOT).resolve())
    return data


def snapshot(m):
    return _digest(
        [
            _fingerprint(m),
            m.source_inventory,
            list(m.images.values_list("image", "is_primary", "alt_text")),
        ]
    )


def make_draft(row, evidence, source):
    sku = row["sku"]
    form = DosageForm.objects.filter(name__iexact=row["form"]).first()
    if not form:
        form = DosageForm(name=row["form"], code="SUP-" + _digest(norm(row["form"]))[:16])
        form.full_clean()
        form.save()
    manufacturer = Manufacturer.objects.filter(name__iexact=row["maker"]).first()
    if not manufacturer:
        manufacturer = Manufacturer(name=row["maker"])
        manufacturer.full_clean()
        manufacturer.save()
    meta = {
        "importer": IMPORTER,
        "batch_id": source["workbook_sha256"],
        "source_id": sku,
        "manifest_sha256": source["manifest_sha256"],
        "candidate_sha256": _digest(evidence),
        "source_label_sha256": row.get("original_photo_sha256"),
        "source_candidate": evidence,
        "state": "draft_unreviewed",
        "local_authorization_review": "PENDING",
        "local_prescription_classification": None,
        "review_gaps": row["flags"],
    }
    med = Medicine(
        id=uuid5(NAMESPACE_URL, "darmalton/supplier/" + sku),
        sku=sku,
        brand_name=row["brand"],
        generic_name=row.get("generic") or "",
        brand_name_dari=row.get("dari") or "",
        strength=row.get("strength") or "",
        pack_size=row["pack"],
        barcode=row.get("barcode") or None,
        manufacturer=manufacturer,
        dosage_form=form,
        source_inventory={PROVENANCE_KEY: meta},
        status=Medicine.Status.DRAFT,
        list_price=None,
    )
    med.full_clean(exclude=("category",))
    med.save(force_insert=True)
    if row.get("photo_path"):
        image = MedicineImage(
            medicine=med, image=row["photo_path"], alt_text=med.brand_name, is_primary=True
        )
        image.full_clean()
        image.save()
    return med


def counts():
    return {
        "products": Medicine.objects.count(),
        "active": Medicine.objects.filter(status="ACTIVE").count(),
        "drafts": Medicine.objects.filter(status="DRAFT").count(),
        "reviews": SupplierReview.objects.filter(archived_at=None).count(),
        "draft_images": MedicineImage.objects.filter(medicine__status="DRAFT").count(),
    }


def require_stage():
    name = connection.settings_dict["NAME"]
    check(
        not settings.PRODUCTION
        and not settings.COMMERCIAL_ORDERING_OPEN
        and connection.vendor == "postgresql"
        and name == settings.SUPPLIER_STAGE_DB
        and re.fullmatch(r"(test_)?catalogue_stage[a-z0-9_]+", name or "")
        and connection.settings_dict["HOST"] in ("127.0.0.1", "localhost", "::1"),
        "Use local PostgreSQL catalogue_stage with commercial ordering closed.",
    )


@transaction.atomic
def reconcile(data, *, apply=False, rollback=False):
    require_stage()
    before = counts()
    base = {
        m.sku: m
        for m in Medicine.objects.select_for_update(of=("self",)).select_related(
            "dosage_form", "manufacturer"
        )
    }
    checksum = data["workbook_sha256"]
    source = {
        key: data[key]
        for key in ("workbook", "workbook_sha256", "archive", "archive_sha256", "worksheet")
    }
    source["manifest_sha256"] = _digest(data)
    existing = {
        r.sku: r
        for r in SupplierReview.objects.select_for_update().filter(workbook_sha256=checksum)
    }
    rows = data["rows"]
    keys = {row["sku"] for row in rows}
    check(
        len(keys) == len(rows) and (not existing or set(existing) == keys),
        "Duplicate SKU or incomplete replay.",
    )
    check(not rollback or existing, "Unknown batch.")
    check(
        {k for k, m in base.items() if m.status == Medicine.Status.ACTIVE}
        == {r["sku"] for r in rows if r["scope"] == "existing"},
        "Existing catalogue differs from the approved snapshot.",
    )
    identities = {
        tuple(
            map(
                norm,
                (
                    m.brand_name,
                    m.strength,
                    m.dosage_form.name,
                    m.pack_size,
                    m.manufacturer.name if m.manufacturer else "",
                ),
            )
        )
        for m in base.values()
    }
    actions = []
    for row in rows:
        sku = row["sku"]
        check(
            isinstance(sku, str)
            and re.fullmatch(r"[A-Za-z0-9_.-]{1,64}", sku)
            and row["primary"] in STATUSES
            and row["scope"] in {"new", "existing"},
            f"{sku}: unsupported status or identifier.",
        )
        draft = row["primary"] == NEW
        check(
            row["draft_eligible"] is draft and isinstance(row["flags"], list),
            f"{sku}: conflicting review disposition.",
        )
        if row["scope"] == "existing":
            check(
                not draft
                and str(row.get("approved_price_afn") or "")
                and Decimal(row["approved_price_afn"]) == base[sku].list_price,
                f"{sku}: approved price does not agree.",
            )
        else:
            check(row.get("row") and row.get("question"), f"{sku}: source row or question missing.")
        if draft:
            check(
                not row.get("matched_sku")
                and all(str(row.get(k) or "").strip() for k in ("brand", "form", "pack", "maker")),
                f"{sku}: incomplete or ambiguous identity.",
            )
            check(
                not row.get("photo_path") or row.get("photo_review") == "Label match",
                f"{sku}: unresolved image.",
            )
        previous = existing.get(sku)
        if previous:
            check(
                previous.manifest_sha256 == source["manifest_sha256"],
                f"{sku}: changed evidence. Review the prior batch first.",
            )
            state = "unchanged"
            if previous.created_draft:
                m = base.get(sku)
                check(
                    m is not None
                    and m.pk == previous.medicine_id
                    and snapshot(m) == previous.draft_snapshot,
                    f"{sku}: edited or missing draft. Stop and review.",
                )
            if bool(previous.archived_at) != rollback:
                if previous.created_draft:
                    m = base[sku]
                    for related in Medicine._meta.related_objects:
                        accessor = related.get_accessor_name()
                        if accessor not in {"images", "supplier_reviews"}:
                            manager = getattr(m, accessor, None)
                            check(
                                not (hasattr(manager, "exists") and manager.exists()),
                                f"{sku}: referenced draft. Stop and review.",
                            )
                    check(
                        not m.supplier_reviews.exclude(pk=previous.pk).exists(),
                        f"{sku}: another review references this draft.",
                    )
                    m.status = Medicine.Status.INACTIVE if rollback else Medicine.Status.DRAFT
                    m.save(update_fields=["status", "updated_at"])
                    previous.draft_snapshot = snapshot(m)
                previous.archived_at = timezone.now() if rollback else None
                previous.save()
                state = "archived" if rollback else "restored"
        else:
            check(
                row["scope"] == "existing" or norm(sku) not in {norm(key) for key in base},
                f"{sku}: SKU collision.",
            )
            match = row.get("matched_sku")
            check(not match or match in base, f"{sku}: unknown proposed match.")
            med = base.get(match)
            evidence = {**source, **{k: row.get(k) for k in FIELDS}}
            if draft:
                identity = tuple(norm(row.get(k)) for k in IDENTITY)
                check(identity not in identities, f"{sku}: duplicate pack identity.")
                identities.add(identity)
                med = make_draft(row, evidence, source)
            previous = SupplierReview(
                workbook_sha256=checksum,
                manifest_sha256=source["manifest_sha256"],
                worksheet=data["worksheet"],
                source_row=row["row"],
                sku=sku,
                scope=row["scope"],
                name=row["brand"],
                disposition=row["primary"],
                flags=row["flags"],
                question=row.get("question") or "",
                medicine=med,
                created_draft=draft,
                draft_snapshot=snapshot(med) if draft else "",
                evidence=evidence,
            )
            previous.full_clean(exclude=("medicine", "source_row"))
            previous.save()
            state = "draft" if draft else "review"
        actions.append(
            {
                "sku": sku,
                "action": state,
                "medicine_id": str(previous.medicine_id) if previous.medicine_id else None,
            }
        )
    after = counts()
    if not apply:
        transaction.set_rollback(True)
    return {
        "applied": apply,
        "rollback": rollback,
        "before": before,
        "projected": after,
        "after": after if apply else before,
        "rows": actions,
    }
