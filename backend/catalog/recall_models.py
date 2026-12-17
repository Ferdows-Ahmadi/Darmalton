from django.conf import settings
from django.db import models

from common.models import TimeStampedUUIDModel


class ClinicalBranchAssignment(models.Model):
    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.PROTECT)
    branch = models.ForeignKey("catalog.PharmacyBranch", on_delete=models.PROTECT)

    class Meta:
        constraints = [
            models.UniqueConstraint(fields=("user", "branch"), name="unique_clinical_branch")
        ]

    def __str__(self):
        return f"{self.user_id} at {self.branch_id}"


class BatchRecall(TimeStampedUUIDModel):
    batch = models.ForeignKey("catalog.InventoryBatch", on_delete=models.PROTECT)
    opened_by = models.ForeignKey(
        settings.AUTH_USER_MODEL, on_delete=models.PROTECT, related_name="+"
    )
    reference = models.CharField(max_length=100)
    reason = models.CharField(max_length=460)
    resolved_at = models.DateTimeField(null=True)
    resolved_by = models.ForeignKey(
        settings.AUTH_USER_MODEL, null=True, on_delete=models.PROTECT, related_name="+"
    )
    disposition = models.CharField(max_length=460, blank=True)

    class Meta:
        constraints = [
            models.UniqueConstraint(fields=("batch", "reference"), name="unique_batch_recall_ref"),
            models.UniqueConstraint(
                fields=("batch",),
                condition=models.Q(resolved_at__isnull=True),
                name="one_open_recall_per_batch",
            ),
        ]

    def __str__(self):
        return self.reference


class RecallFollowup(TimeStampedUUIDModel):
    recall = models.ForeignKey(BatchRecall, related_name="followups", on_delete=models.PROTECT)
    order = models.ForeignKey("commerce.Order", on_delete=models.PROTECT)
    initial_status = models.CharField(max_length=24)
    completed_at = models.DateTimeField(null=True)
    completed_by = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, on_delete=models.PROTECT)
    outcome = models.CharField(max_length=460, blank=True)

    class Meta:
        constraints = [
            models.UniqueConstraint(fields=("recall", "order"), name="unique_recall_order")
        ]

    def __str__(self):
        return f"{self.recall_id} / {self.order_id}"
