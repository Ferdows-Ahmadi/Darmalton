"""Safety checks for the exact inventory already allocated to an order."""

from django.utils import timezone
from rest_framework.exceptions import ValidationError

from .dispensing import purchase_requires_prescription, require_dispensing_clearance
from .models import InventoryBatch, Medicine


def require_eligible_lots(order):
    # Use the same medicine-first lock ordering as checkout. A recall or a
    # withdrawn classification must also stop an order already being filled.
    lines = {line.medicine_id: line for line in order.items.all()}
    if not lines or None in lines:
        raise ValidationError("An allocated pack needs investigation.")
    packs = Medicine.objects.select_for_update(of=("self",)).filter(pk__in=lines).order_by("pk")
    # Lock the prescription after the medicine locks, as in checkout.
    packs = list(packs)
    approved = {}
    if order.prescription_id:
        from prescriptions.models import Prescription

        rx = Prescription.objects.select_for_update().get(pk=order.prescription_id)
        if (
            rx.customer_id != order.customer_id
            or rx.status != Prescription.Status.APPROVED
            or not rx.expires_at
            or rx.expires_at <= timezone.now()
        ):
            raise ValidationError("The prescription needs renewed review.")
        from prescriptions.services import require_authorized_pack

        selected = {pack.pk: pack for pack in packs}
        for approval in rx.authorized_medicines.filter(medicine_id__in=lines):
            require_authorized_pack(approval, selected[approval.medicine_id])
            approved[approval.medicine_id] = approval.max_quantity
    for pack in packs:
        require_dispensing_clearance(pack)
        if pack.status != Medicine.Status.ACTIVE:
            raise ValidationError("An allocated pack is inactive.")
        line = lines[pack.pk]
        snapshot = line.pricing_snapshot or {}
        if "dispensing_review" in snapshot and snapshot["dispensing_review"] != str(
            pack.current_dispensing_review_id or ""
        ):
            raise ValidationError("The pack decision has changed since checkout.")
        if purchase_requires_prescription(pack) and approved.get(pack.pk, 0) < line.quantity:
            raise ValidationError("This exact pack requires a current authorization.")
    lots = list(
        InventoryBatch.objects.select_for_update(of=("self",))
        .filter(order_allocations__order_item__order=order)
        .order_by("medicine_id", "expiry_date", "created_at", "id")
    )
    today = timezone.localdate()
    if not lots or any(
        lot.branch_id != order.branch_id
        or not lot.is_active
        or lot.quality_status != InventoryBatch.QualityStatus.APPROVED
        or lot.expiry_date <= today
        for lot in lots
    ):
        raise ValidationError("An allocated lot is unavailable for fulfillment.")
