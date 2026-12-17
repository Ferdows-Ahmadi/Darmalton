"""One staff projection of confirmed packs, proposed changes and unresolved supplier rows."""

from datetime import date, timedelta
from hashlib import sha256
from uuid import UUID

from django.db.models import Sum
from django.utils import timezone
from rest_framework.exceptions import NotFound, PermissionDenied, ValidationError

from commerce.models import OrderItemAllocation
from operations.models import InventoryTransaction, StoreControls
from operations.pharmacy_catalogue import catalogue, historic, saleable, version
from operations.services import UNSHIPPED_STATUSES

from .dispensing_review import current_classification
from .models import CatalogueProposal, Category, DosageForm, Manufacturer
from .supplier import norm
from .working_catalogue import access, fingerprint, product_fields

FILTERS = (
    "available",
    "out",
    "low",
    "expiring",
    "expired",
    "pending",
    "quarantine",
    "review",
    "incomplete",
    "inactive",
)
TYPES = ("medicine", "equipment", "supplies", "supplement", "care", "baby", "other")


def uuid_value(value, field="branch"):
    try:
        return UUID(str(value))
    except (TypeError, ValueError) as exc:
        raise ValidationError({field: "Select a valid record."}) from exc


def permitted(actor, branch):
    allowed = access(actor)
    if not branch:
        return allowed
    key = uuid_value(branch)
    if key not in allowed:
        raise PermissionDenied()
    return {key: allowed[key]}


def preferences():
    return StoreControls.objects.filter(pk=1).first() or StoreControls()


def choices(actor):
    branches = access(actor)
    settings = preferences()
    return {
        "branches": [{"id": key, "name": br.name} for key, br in branches.items()],
        "branch": settings.branch_id
        if settings.branch_id in branches
        else next(iter(branches), None),
        "category": list(Category.objects.filter(status="ACTIVE").values_list("name", flat=True)),
        "manufacturer": list(
            Manufacturer.objects.filter(status="ACTIVE").values_list("name", flat=True)
        ),
        "dosage_form": list(DosageForm.objects.order_by("name").values_list("name", flat=True)),
        "low": settings.low_stock,
        "days": settings.warn_days,
        "require_photo": settings.require_photo,
        "admin": actor.role == "ADMIN",
    }


def held_units(branches):
    if not branches:
        return {}
    from operations.counter_models import CounterLine

    return dict(
        CounterLine.objects.filter(
            transaction__kind="PURCHASE", transaction__branch_id__in=branches, movement__isnull=True
        )
        .values("medicine_id")
        .annotate(count=Sum("quantity"))
        .values_list("medicine_id", "count")
    )


def reservations(branches):
    if not branches:
        return {}
    return dict(
        OrderItemAllocation.objects.filter(
            batch__branch_id__in=branches, order_item__order__status__in=UNSHIPPED_STATUSES
        )
        .values("batch_id")
        .annotate(count=Sum("quantity"))
        .values_list("batch_id", "count")
    )


def signature(pack, proposal):
    return sha256(
        f"{version(pack) if pack else ''}:{proposal.revision if proposal else 0}".encode()
    ).hexdigest()


def fields_for(pack, proposal):
    live = product_fields(pack) if pack else {}
    data = (proposal.fields or {}) if proposal else {}
    if not pack or (proposal and (proposal.pending or pack.status == "DRAFT")):
        return {**live, **data}
    return {**data, **live}


def gallery(pack, proposal):
    photos = list(proposal.photos) if proposal else []
    if pack:
        for pic in pack.images.all():
            ref = f"live:{pic.pk}"
            if pic.image and ref not in photos:
                photos.append(ref)
    return photos


def batch_row(lot, reserved, today):
    return {
        "id": lot.pk,
        "batch": lot.batch_number,
        "branch": lot.branch_id,
        "expiry": None if lot.expiry_date == date.max else lot.expiry_date,
        "expired": lot.expiry_date <= today,
        "recalled": lot.recalled,
        "status": lot.quality_status,
        "historical": historic(lot),
        "quantity": lot.available_quantity,
        "reserved": reserved,
        "physical": lot.available_quantity + reserved
        if lot.available_quantity is not None
        else None,
        "purchase_price": str(lot.purchase_price),
        "selling_price": str(lot.selling_price),
    }


def supplier_info(source):
    if not source:
        return None
    origin = source.evidence
    return {
        "name": source.name,
        "row": source.source_row,
        "flags": source.flags,
        "question": source.question,
        "origin": origin.get("source", {}),
        "photo": origin.get("photo_id"),
        "comparisons": origin.get("candidate_photo_ids") or [],
        "sale": origin.get("source_price_afn"),
        "batch_sale": origin.get("batch_sale_afn"),
        "needs_resolution": source.scope == "new",
    }


def rows(actor, branch=None, key=None, *, detail=False):
    branches = permitted(actor, branch)
    settings = preferences()
    today = timezone.localdate()
    end = today + timedelta(days=settings.warn_days)
    reserved = reservations(branches)
    held = held_units(branches)
    packs = catalogue(branches)
    proposals = CatalogueProposal.objects.select_related("source")
    if key:
        from django.db.models import Q

        proposals = proposals.filter(Q(pk=key) | Q(medicine_id=key))
        packs = packs.filter(Q(pk=key) | Q(catalogue_proposal__pk=key))
    linked = {}
    others = []
    for proposal in proposals:
        if proposal.medicine_id:
            linked[proposal.medicine_id] = proposal
        else:
            others.append((None, proposal))

    def one(pack, proposal):
        fields = fields_for(pack, proposal)
        name = (
            fields.get("brand_name")
            or (proposal.source.name if proposal and proposal.source else "")
            or fields.get("brand_name_dari")
            or ""
        )
        photos = gallery(pack, proposal)
        key = pack.pk if pack else proposal.pk
        kind = fields.get("kind") or "medicine"
        live = bool(pack and pack.status == "ACTIVE")
        review = current_classification(pack) if pack else "unverified"
        archived = bool(
            (proposal and proposal.archived)
            or (pack and pack.status == "INACTIVE" and not (proposal and proposal.pending))
        )
        lots = pack.assigned_lots if pack else []
        price = pack.list_price if pack else None
        waiting = held.get(key, 0)
        physical = (
            sum((lot.available_quantity or 0) + reserved.get(lot.pk, 0) for lot in lots) + waiting
        )
        eligible = [
            lot
            for lot in lots
            if lot.available_quantity and saleable(lot) and lot.selling_price > 0
        ]
        unit = getattr(getattr(pack, "pharmacy_product", None), "selling_unit", "")
        available = (
            sum(lot.available_quantity for lot in eligible)
            if live and unit and review != "unverified"
            else 0
        )
        dated = [
            lot.expiry_date
            for lot in lots
            if lot.expiry_date != date.max and (lot.available_quantity or reserved.get(lot.pk))
        ]
        next_exp = min((d for d in dated if d > today), default=max(dated, default=None))
        required = [
            "brand_name",
            "manufacturer",
            "pack_size",
            "category",
            "selling_unit",
            "selling_price",
        ]
        if kind == "medicine":
            required.extend(("strength", "dosage_form"))
        missing = [f for f in required if not fields.get(f)]
        if settings.require_photo and not photos:
            missing.append("photos")
        if review == "unverified":
            missing.append("classification")
        flags = {
            "inactive": archived,
            "review": bool(
                not archived
                and proposal
                and proposal.source_id
                and (proposal.pending or not pack or pack.status == "DRAFT")
            ),
            "incomplete": not archived
            and bool(missing or not live or (proposal and proposal.pending)),
            "available": bool(branches and available),
            "out": bool(branches and not available and not archived and live),
            "low": bool(branches and 0 < available <= settings.low_stock),
            "expiring": any(today < d <= end for d in dated),
            "expired": any(d <= today for d in dated),
            "pending": bool(waiting or any(lot.quality_status == "PENDING" for lot in lots)),
            "quarantine": bool(
                (pack and pack.status == "RECALLED")
                or any(
                    lot.quality_status in ("QUARANTINED", "REJECTED") or lot.recalled
                    for lot in lots
                )
            ),
        }
        latest = max(lots, key=lambda lot: lot.created_at, default=None)
        result = {
            "id": key,
            "name": name,
            "sku": pack.sku if pack else proposal.sku,
            "kind": kind,
            "type": fields.get("product_type") or kind,
            "brand_name_dari": fields.get("brand_name_dari", ""),
            "brand_name_pashto": fields.get("brand_name_pashto", ""),
            "category": fields.get("category", ""),
            "manufacturer": fields.get("manufacturer", ""),
            "generic": fields.get("generic_name", ""),
            "strength": fields.get("strength", ""),
            "pack_size": fields.get("pack_size", ""),
            "barcode": fields.get("barcode", ""),
            "selling_unit": unit if live else fields.get("selling_unit", ""),
            "selling_price": str(price)
            if price is not None and live
            else fields.get("selling_price") or None,
            "purchase_price": (
                str(latest.purchase_price) if latest else fields.get("purchase_cost") or None
            )
            if branches
            else None,
            "expiry": next_exp,
            "available": available if branches else None,
            "physical": physical if branches else None,
            "held": waiting,
            "prescription_required": pack.prescription_required if review != "unverified" else None,
            "classification": review,
            "photos": photos,
            "linked": bool(pack),
            "active": live,
            "flags": [f for f, v in flags.items() if v],
            "missing": missing,
            "signature": signature(pack, proposal),
            "batches": [batch_row(lot, reserved.get(lot.pk, 0), today) for lot in lots],
        }
        if detail:
            result["fields"] = {k: v for k, v in fields.items() if branches or k != "purchase_cost"}
            result["source"] = supplier_info(proposal.source if proposal else None)
            result["history"] = (
                list(
                    InventoryTransaction.objects.filter(
                        batch__medicine_id=key, batch__branch_id__in=branches
                    ).values(
                        "created_at",
                        "batch__batch_number",
                        "transaction_type",
                        "direction",
                        "quantity",
                        "resulting_quantity",
                        "notes",
                    )[:100]
                )
                if branches
                else []
            )
            result["changes"] = (
                list(
                    proposal.decisions.order_by("-created_at").values(
                        "created_at", "action", "notes"
                    )[:20]
                )
                if proposal
                else []
            )
            result["proposed"] = bool(proposal and proposal.pending)
            result["stale"] = bool(
                proposal and pack and proposal.pending and proposal.base != fingerprint(pack)
            )
            result["listed_name"] = pack.brand_name if live else None
        return result

    return [one(pack, linked.get(pack.pk)) for pack in packs] + [one(*item) for item in others]


def get_row(actor, key, branch=None):
    found = rows(actor, branch, key, detail=True)
    if len(found) != 1:
        raise NotFound()
    return found[0]


def filtered(actor, params):
    data = rows(actor, params.get("branch"))
    query = norm(params.get("search", ""))
    if query:
        data = [
            r
            for r in data
            if any(
                query in norm(r[f])
                for f in (
                    "name",
                    "brand_name_dari",
                    "brand_name_pashto",
                    "sku",
                    "barcode",
                    "generic",
                    "strength",
                    "manufacturer",
                    "category",
                )
            )
        ]
    if category := params.get("category"):
        data = [r for r in data if r["category"] == category]
    for key in ("filter", "expiry"):
        if flag := params.get(key):
            if flag not in FILTERS:
                raise ValidationError({"filter": "Choose a valid filter."})
            data = [r for r in data if flag in r["flags"]]
    return sorted(data, key=lambda r: (norm(r["name"]), r["sku"]))


def overview(actor, branch=None):
    data = rows(actor, branch)

    def sample(kind):
        selected = [r for r in data if kind in r["flags"]]
        selected.sort(key=lambda r: r["expiry"] if kind == "expiring" else r["available"])
        return [{k: r[k] for k in ("id", "name", "available", "expiry")} for r in selected[:5]]

    counts = {k: sum(k in r["flags"] for r in data) for k in FILTERS}
    return {
        "total": len(data),
        **counts,
        "expiring_items": sample("expiring"),
        "low_items": sample("low"),
        "stock_visible": bool(access(actor)),
    }
