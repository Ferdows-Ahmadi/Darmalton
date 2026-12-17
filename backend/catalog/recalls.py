from django.db import transaction
from django.utils import timezone
from rest_framework.exceptions import NotFound, ValidationError

from catalog.models import InventoryBatch
from catalog.recall_models import BatchRecall, ClinicalBranchAssignment, RecallFollowup
from commerce.models import Order
from common.capabilities import require_pharmaceutical_authority
from operations.services import inspect_inventory_batch


def clinical_branches(actor):
    require_pharmaceutical_authority(actor)
    return ClinicalBranchAssignment.objects.filter(user=actor).values_list("branch_id", flat=True)


def scoped_recalls(actor):
    return BatchRecall.objects.filter(batch__branch_id__in=clinical_branches(actor))


@transaction.atomic
def open_recall(*, actor, batch_id, reference, reason):
    batch = (
        InventoryBatch.objects.select_for_update()
        .filter(pk=batch_id, branch_id__in=clinical_branches(actor))
        .first()
    )
    if not batch:
        raise NotFound()
    previous = BatchRecall.objects.filter(batch=batch, reference=reference).first()
    if previous:
        if previous.reason != reason:
            raise ValidationError({"reference": "Reference already has a different reason."})
        return previous
    if BatchRecall.objects.filter(batch=batch, resolved_at__isnull=True).exists():
        raise ValidationError({"batch": "An open recall already covers this batch."})
    inspect_inventory_batch(
        batch=batch, actor=actor, decision=InventoryBatch.QualityStatus.QUARANTINED, notes=reason
    )
    recall = BatchRecall.objects.create(
        batch=batch, opened_by=actor, reference=reference, reason=reason
    )
    affected = (
        Order.objects.filter(items__allocations__batch=batch).values_list("pk", "status").distinct()
    )
    RecallFollowup.objects.bulk_create(
        [
            RecallFollowup(recall=recall, order_id=pk, initial_status=status)
            for pk, status in affected
        ]
    )
    return recall


def locked_recall(actor, recall_id):
    recall = scoped_recalls(actor).select_for_update(of=("self",)).filter(pk=recall_id).first()
    if not recall:
        raise NotFound()
    return recall


@transaction.atomic
def complete_followup(*, actor, recall_id, order_id, outcome):
    recall = locked_recall(actor, recall_id)
    task = recall.followups.filter(order_id=order_id).first()
    if not task:
        raise NotFound()
    if task.completed_at:
        if task.outcome != outcome:
            raise ValidationError({"outcome": "Follow-up already has a recorded outcome."})
        return task
    task.completed_by, task.completed_at, task.outcome = actor, timezone.now(), outcome
    task.save(update_fields=["completed_by", "completed_at", "outcome", "updated_at"])
    return task


@transaction.atomic
def resolve_recall(*, actor, recall_id, disposition):
    recall = locked_recall(actor, recall_id)
    if recall.resolved_at:
        if recall.disposition != disposition:
            raise ValidationError({"disposition": "A final disposition is already recorded."})
        return recall
    if recall.followups.filter(completed_at__isnull=True).exists():
        raise ValidationError({"followups": "Record the outcome for every affected order first."})
    recall.resolved_by, recall.resolved_at, recall.disposition = actor, timezone.now(), disposition
    recall.save(update_fields=["resolved_by", "resolved_at", "disposition", "updated_at"])
    return recall
