"""Install a fixed, reviewed intake. This command never edits existing products or prices."""

import hashlib
import json
from decimal import Decimal
from io import BytesIO
from pathlib import Path
from uuid import NAMESPACE_URL, uuid5
from zipfile import ZipFile

from django.conf import settings
from django.core.management.base import BaseCommand, CommandError
from django.db import transaction

from catalog.models import (
    CatalogueEvidence,
    CataloguePicture,
    CatalogueProposal,
    DosageForm,
    Manufacturer,
    Medicine,
    SupplierReview,
)
from catalog.supplier import norm
from catalog.working_catalogue import fingerprint, product_fields, supplier_fields
from operations.models import PharmacyProduct

# These fingerprints identify the authorized files, not credentials.
PACKAGE = "691d9ec69cf405be81a0d69e8ba154771fe2b9911b52b3f61f25512e3685e19c"
MIMES = {"JPEG": "image/jpeg", "PNG": "image/png", "WEBP": "image/webp", "AVIF": "image/avif"}


def require(condition, message):
    if not condition:
        raise CommandError(message)


def digest(payload):
    return hashlib.sha256(payload).hexdigest()


def picture_assets(batch, package, source, data):
    photos = source["photographs"]["files"]
    require(len(photos) == 109, "Incomplete photograph manifest.")
    confirmed = {r["photo_id"]: r for r in data["rows"] if r["photo_id"]}
    with ZipFile(BytesIO(package.read(data["archive"]))) as archive:
        for item in photos:
            ref = item["id"]
            raw = archive.read(item["original"])
            require(digest(raw) == item["sha256"], "Original photo checksum mismatch.")
            content_type = MIMES[item["format"]]
            if ref in confirmed:
                row = confirmed[ref]
                require(item["matched_sku"] == row["sku"], "Photo association mismatch.")
                raw = package.read(row["photo_path"])
                require(digest(raw) == row["photo_sha256"], "Prepared photo checksum mismatch.")
                content_type = "image/jpeg"
            CataloguePicture.objects.create(
                batch=batch,
                reference=ref,
                photo=raw,
                mime_type=content_type,
                title=" · ".join(str(v) for v in (item["brand"], item["label"]) if v)[:300] or ref,
                related=item["compared_skus"] or [],
                observations=" · ".join(v for v in (item["decision"], item["reason"]) if v),
            )


def new_pack(row, data, source_id):
    form = DosageForm.objects.filter(name__iexact=row["form"]).first()
    if not form:
        form = DosageForm(name=row["form"], code="SUP-" + digest(norm(row["form"]).encode())[:16])
        form.full_clean()
        form.save()
    maker = Manufacturer.objects.filter(name__iexact=row["maker"]).first()
    if not maker:
        maker = Manufacturer(name=row["maker"])
        maker.full_clean()
        maker.save()
    pk = uuid5(NAMESPACE_URL, "darmalton/supplier/" + row["sku"])
    require(str(pk) == source_id, "Converted draft identity mismatch.")
    pack = Medicine(
        id=pk,
        sku=row["sku"],
        brand_name=row["brand"],
        brand_name_dari=row["dari"] or "",
        generic_name=row["generic"] or "",
        strength=row["strength"] or "",
        pack_size=row["pack"],
        dosage_form=form,
        manufacturer=maker,
        status=Medicine.Status.DRAFT,
        source_inventory={"original_sku": row["sku"], "supplier_batch": data["workbook_sha256"]},
    )
    pack.full_clean(exclude=("category",))
    pack.save(force_insert=True)
    PharmacyProduct.objects.create(medicine=pack, kind="medicine")
    return pack


def identity(brand, strength, form, maker, pack):
    return tuple(map(norm, (brand, strength, form, maker, pack)))


@transaction.atomic
def install(raw, *, apply=False):
    require(not settings.COMMERCIAL_ORDERING_OPEN, "Close ordering before catalogue intake.")
    require(digest(raw) == PACKAGE, "Unexpected intake package. Verify the reviewed file.")
    with ZipFile(BytesIO(raw)) as package:
        source = json.loads(package.read("manifest.json"))
        data = json.loads(package.read("handoff.json"))
        for file in ("archive", "workbook"):
            require(
                digest(package.read(data[file])) == data[file + "_sha256"],
                "Original file mismatch.",
            )
        key = data["workbook_sha256"]
        prior = CatalogueEvidence.objects.select_for_update().filter(workbook_sha256=key).first()
        if prior:
            require(
                prior.package_sha256 == PACKAGE
                and digest(prior.originals) == PACKAGE
                and CataloguePicture.objects.filter(batch=prior).count() == 109
                and CatalogueProposal.objects.filter(source__workbook_sha256=key).count() == 121,
                "Incomplete prior import. Restore the verified backup.",
            )
            return {"applied": False, "result": "already installed", "review_rows": 121}
        base = {
            m.sku: m
            for m in Medicine.objects.select_for_update(of=("self",))
            .select_related("manufacturer", "dosage_form", "category", "pharmacy_product")
            .prefetch_related("images")
        }
        prior_rows = {r["sku"] for r in data["rows"] if r["scope"] == "existing"}
        additions = {r["sku"] for r in data["rows"] if r["scope"] == "new"}
        require(
            len(data["rows"]) == 121 and len(prior_rows) == 62 and len(additions) == 59,
            "Unexpected intake scope.",
        )
        require(
            prior_rows.issubset(base), "An earlier catalogue SKU is absent. Check this database."
        )
        require(
            not set(map(norm, base)).intersection(map(norm, additions)), "A new SKU already exists."
        )
        seen = {
            identity(
                m.brand_name,
                m.strength,
                m.dosage_form.name,
                m.manufacturer.name if m.manufacturer_id else "",
                m.pack_size,
            )
            for m in base.values()
        }
        batch = CatalogueEvidence.objects.create(
            workbook_sha256=key, package_sha256=PACKAGE, originals=raw
        )
        picture_assets(batch, package, source, data)
        ids = {m["sku"]: m["staging_product_id"] for m in source["medicines"]}
        created = attached = price_differences = 0
        for row in data["rows"]:
            sku = row["sku"]
            pack = base.get(sku)
            if pack and pack.list_price != Decimal(row["approved_price_afn"]):
                price_differences += 1
            if row["draft_eligible"]:
                signature = identity(
                    row["brand"], row["strength"], row["form"], row["maker"], row["pack"]
                )
                require(signature not in seen, f"{sku} may duplicate an existing pack.")
                seen.add(signature)
                pack = new_pack(row, data, ids[sku])
                created += 1
            proposal = SupplierReview.objects.create(
                workbook_sha256=key,
                manifest_sha256=digest(package.read("handoff.json")),
                worksheet=data["worksheet"],
                source_row=row["row"],
                sku=sku,
                scope=row["scope"],
                name=row["brand"],
                disposition=row["primary"],
                question=row["question"] or "",
                flags=row["flags"],
                created_draft=row["draft_eligible"],
                medicine=pack if (row["draft_eligible"] or row["matched_sku"] == sku) else None,
                evidence={k: v for k, v in row.items() if k != "photo_path"},
            )
            previous = sku in prior_rows
            fields = product_fields(pack) if previous else supplier_fields(row)
            photos = [row["photo_id"]] if row["photo_id"] and not previous else []
            if previous:
                photos = ["live:" + str(pic.pk) for pic in pack.images.all()]
            elif photos:
                attached += 1
            CatalogueProposal.objects.create(
                sku=sku,
                medicine=pack,
                source=proposal,
                fields=fields,
                photos=photos,
                base=fingerprint(pack),
                pending=not previous,
            )
        require(created == 19 and attached == 8, "Unexpected draft or photo count.")
        if not apply:
            transaction.set_rollback(True)
        return {
            "applied": apply,
            "before": len(base),
            "after": len(base) + (created if apply else 0),
            "drafts": created,
            "held": 59 - created,
            "retained": 62,
            "private_images": 109,
            "draft_photos": attached,
            "price_differences_preserved": price_differences,
        }


class Command(BaseCommand):
    help = "Validate a pinned private intake and add unverified draft and review data only."

    def add_arguments(self, parser):
        parser.add_argument("package", type=Path)
        parser.add_argument("--apply", action="store_true")

    def handle(self, *args, **kwargs):
        path = kwargs["package"]
        require(path.is_file() and path.stat().st_size <= 8 * 1024 * 1024, "Invalid intake file.")
        self.stdout.write(json.dumps(install(path.read_bytes(), apply=kwargs["apply"])))
