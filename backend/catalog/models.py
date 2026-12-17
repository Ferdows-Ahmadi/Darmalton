from pathlib import Path

from django.conf import settings
from django.core.exceptions import ValidationError
from django.core.validators import FileExtensionValidator, MinValueValidator
from django.db import models, transaction
from django.db.models import Q
from PIL import Image, UnidentifiedImageError

from common.models import TimeStampedUUIDModel

from .recall_models import BatchRecall, ClinicalBranchAssignment, RecallFollowup  # noqa: F401


class RecordStatus(models.TextChoices):
    ACTIVE = "ACTIVE", "Active"
    INACTIVE = "INACTIVE", "Inactive"


def validate_image_size(value):
    if value.size > 5 * 1024 * 1024:
        raise ValidationError("Images must be 5 MB or smaller.")


def validate_catalog_image(value):
    position = value.tell() if hasattr(value, "tell") else 0
    try:
        value.seek(0)
        with Image.open(value) as image:
            image.verify()
        value.seek(0)
        with Image.open(value) as image:
            image_format = (image.format or "").upper()
            width, height = image.size
    except (UnidentifiedImageError, OSError, ValueError) as exc:
        raise ValidationError("Upload a valid JPEG, PNG, or WebP image.") from exc
    finally:
        if hasattr(value, "seek"):
            value.seek(position)

    if image_format not in {"JPEG", "PNG", "WEBP"}:
        raise ValidationError("Upload a JPEG, PNG, or WebP image.")
    if width < 128 or height < 128:
        raise ValidationError("Images must be at least 128 by 128 pixels.")
    if width > 6000 or height > 6000:
        raise ValidationError("Images must not exceed 6000 pixels per side.")


class Pharmacy(TimeStampedUUIDModel):
    name = models.CharField(max_length=160)
    legal_name = models.CharField(max_length=200, blank=True)
    license_number = models.CharField(max_length=100, unique=True)
    status = models.CharField(
        max_length=16, choices=RecordStatus.choices, default=RecordStatus.ACTIVE
    )

    def __str__(self):
        return self.name


class PharmacyBranch(TimeStampedUUIDModel):
    class Status(models.TextChoices):
        ACTIVE = "ACTIVE", "Active"
        TEMP_CLOSED = "TEMP_CLOSED", "Temporarily closed"
        INACTIVE = "INACTIVE", "Inactive"

    pharmacy = models.ForeignKey(Pharmacy, on_delete=models.RESTRICT, related_name="branches")
    name = models.CharField(max_length=160)
    phone = models.CharField(max_length=32, blank=True)
    address_text = models.TextField()
    status = models.CharField(max_length=16, choices=Status.choices, default=Status.ACTIVE)

    class Meta:
        indexes = [models.Index(fields=("status", "name"))]

    def __str__(self):
        return f"{self.pharmacy.name} - {self.name}"


class Category(TimeStampedUUIDModel):
    parent = models.ForeignKey(
        "self", null=True, blank=True, on_delete=models.SET_NULL, related_name="children"
    )
    name = models.CharField(max_length=120)
    name_dari = models.CharField(max_length=120, blank=True)
    name_pashto = models.CharField(max_length=120, blank=True)
    slug = models.SlugField(max_length=140, unique=True)
    image = models.ImageField(
        upload_to="categories/%Y/%m/",
        blank=True,
        validators=[
            FileExtensionValidator(["jpg", "jpeg", "png", "webp"]),
            validate_image_size,
            validate_catalog_image,
        ],
    )
    display_order = models.PositiveIntegerField(default=0)
    status = models.CharField(
        max_length=16, choices=RecordStatus.choices, default=RecordStatus.ACTIVE
    )

    class Meta:
        ordering = ("display_order", "name")
        verbose_name_plural = "categories"

    def clean(self):
        if self.parent_id and self.parent_id == self.id:
            raise ValidationError({"parent": "A category cannot be its own parent."})

    def save(self, *args, **kwargs):
        self.full_clean()
        super().save(*args, **kwargs)

    def __str__(self):
        return self.name


class Manufacturer(TimeStampedUUIDModel):
    name = models.CharField(max_length=180, unique=True)
    name_dari = models.CharField(max_length=180, blank=True)
    name_pashto = models.CharField(max_length=180, blank=True)
    country_code = models.CharField(max_length=2, blank=True)
    website = models.URLField(blank=True)
    logo = models.ImageField(
        upload_to="manufacturers/%Y/%m/",
        blank=True,
        validators=[
            FileExtensionValidator(["jpg", "jpeg", "png", "webp"]),
            validate_image_size,
            validate_catalog_image,
        ],
    )
    display_order = models.PositiveIntegerField(default=0)
    status = models.CharField(
        max_length=16, choices=RecordStatus.choices, default=RecordStatus.ACTIVE
    )

    class Meta:
        ordering = ("display_order", "name")

    def __str__(self):
        return self.name


class DosageForm(TimeStampedUUIDModel):
    code = models.CharField(max_length=40, unique=True)
    name = models.CharField(max_length=80, unique=True)
    name_dari = models.CharField(max_length=80, blank=True)
    name_pashto = models.CharField(max_length=80, blank=True)

    def __str__(self):
        return self.name


class SourcedMedicineQuerySet(models.QuerySet):
    def update(self, **kwargs):
        from copy import copy

        from .sourced_import import validate_sourced_medicine_write

        with transaction.atomic():
            sourced = self.select_for_update().filter(
                Q(source_inventory__has_key="sourced_catalogue")
                | Q(source_inventory__has_key="supplier_batch")
            )
            if "source_inventory" in kwargs:
                sourced = self.select_for_update().filter(
                    Q(source_inventory__has_key="sourced_catalogue")
                    | Q(source_inventory__has_key="supplier_batch")
                    | Q(source_inventory__has_key="Medicine Code / SKU")
                    | Q(source_inventory__has_key="original_sku")
                    | Q(source_inventory__has_key="test_fixture")
                    | Q(source_inventory__has_key="phase3_synthetic")
                )
            for original in sourced:
                candidate = copy(original)
                for field, value in kwargs.items():
                    if hasattr(value, "resolve_expression"):
                        raise ValidationError(
                            "Update source-imported medicines individually "
                            "through reviewed catalogue editing."
                        )
                    setattr(candidate, field, value)
                validate_sourced_medicine_write(candidate, original=original)
                candidate._validate_supplier(original)
            return super().update(**kwargs)

    def bulk_create(self, objs, *args, **kwargs):
        from .sourced_import import validate_sourced_medicine_write

        objs = list(objs)
        for obj in objs:
            validate_sourced_medicine_write(obj)
            obj._validate_supplier(None)
        return super().bulk_create(objs, *args, **kwargs)


class Medicine(TimeStampedUUIDModel):
    class Status(models.TextChoices):
        DRAFT = "DRAFT", "Draft"
        ACTIVE = "ACTIVE", "Active"
        INACTIVE = "INACTIVE", "Inactive"
        RECALLED = "RECALLED", "Recalled"

    sku = models.CharField(max_length=64, unique=True)
    brand_name = models.CharField(max_length=180)
    brand_name_dari = models.CharField(max_length=180, blank=True)
    brand_name_pashto = models.CharField(max_length=180, blank=True)
    generic_name = models.CharField(max_length=180, blank=True)
    generic_name_dari = models.CharField(max_length=180, blank=True)
    generic_name_pashto = models.CharField(max_length=180, blank=True)
    manufacturer = models.ForeignKey(
        Manufacturer, null=True, on_delete=models.SET_NULL, related_name="medicines"
    )
    category = models.ForeignKey(
        Category, null=True, on_delete=models.SET_NULL, related_name="medicines"
    )
    dosage_form = models.ForeignKey(DosageForm, on_delete=models.RESTRICT, related_name="medicines")
    strength = models.CharField(max_length=100, blank=True)
    pack_size = models.CharField(max_length=100, blank=True)
    barcode = models.CharField(max_length=64, unique=True, null=True, blank=True)
    description = models.TextField(blank=True)
    description_dari = models.TextField(blank=True)
    description_pashto = models.TextField(blank=True)
    storage_instructions = models.TextField(blank=True)
    country_of_manufacture = models.CharField(max_length=120, blank=True)
    source_inventory = models.JSONField(default=dict, blank=True)
    current_dispensing_review = models.ForeignKey(
        "DispensingReview",
        null=True,
        blank=True,
        editable=False,
        on_delete=models.PROTECT,
        related_name="+",
    )
    list_price = models.DecimalField(
        max_digits=14, decimal_places=2, null=True, blank=True, validators=[MinValueValidator(0)]
    )
    prescription_required = models.BooleanField(default=False)
    family_code = models.SlugField(max_length=180, blank=True, db_index=True)

    class ShopperCategory(models.TextChoices):
        MEDICINES = "medicines", "Medicines"
        VITAMINS_SUPPLEMENTS = "vitamins-supplements", "Vitamins & supplements"
        PERSONAL_CARE = "personal-care", "Personal care"
        BABY_CARE = "baby-care", "Baby care"
        MEDICAL_DEVICES = "medical-devices", "Medical devices"
        SKIN_CARE = "skin-care", "Skin care"

    shopper_category = models.CharField(
        max_length=32,
        choices=ShopperCategory.choices,
        default=ShopperCategory.MEDICINES,
        db_index=True,
    )
    status = models.CharField(max_length=16, choices=Status.choices, default=Status.ACTIVE)
    objects = SourcedMedicineQuerySet.as_manager()

    class Meta:
        ordering = ("brand_name",)
        indexes = [
            models.Index(fields=("status", "category")),
            models.Index(fields=("brand_name",)),
            models.Index(fields=("generic_name",)),
        ]

    def __str__(self):
        return f"{self.brand_name} {self.strength}".strip()

    def clean(self):
        super().clean()
        self._validate_sourced_write()

    def _validate_sourced_write(self):
        from .sourced_import import validate_sourced_medicine_write

        original = None if self._state.adding else type(self).objects.filter(pk=self.pk).first()
        validate_sourced_medicine_write(self, original=original)
        self._validate_supplier(original)

    def _validate_supplier(self, original):
        marker = (self.source_inventory or {}).get("supplier_batch")
        previous = (original.source_inventory or {}).get("supplier_batch") if original else None
        if previous and marker != previous:
            raise ValidationError({"source_inventory": "Retain the original supplier batch."})
        if marker and self.status == self.Status.ACTIVE:
            from .dispensing_review import current_classification

            if (
                not self.list_price
                or not self.category_id
                or not self.pack_size
                or not getattr(getattr(self, "pharmacy_product", None), "selling_unit", "")
                or current_classification(self) == "unverified"
            ):
                raise ValidationError(
                    {"status": "Review this exact pack in the catalogue before publication."}
                )

    def save(self, *args, **kwargs):
        self._validate_sourced_write()
        super().save(*args, **kwargs)


class DispensingAuditQuerySet(models.QuerySet):
    def update(self, **kwargs):
        raise ValidationError("Issue a new pharmacist review to supersede this decision.")

    def delete(self):
        raise ValidationError("Dispensing reviews are historical records.")


class DispensingReview(TimeStampedUUIDModel):
    """Immutable pharmacist decision for one source workbook SKU and exact pack."""

    objects = DispensingAuditQuerySet.as_manager()
    medicine = models.ForeignKey(
        Medicine, on_delete=models.PROTECT, related_name="dispensing_reviews"
    )
    reviewer = models.ForeignKey(
        settings.AUTH_USER_MODEL, on_delete=models.PROTECT, related_name="+"
    )
    evidence = models.CharField(max_length=300)
    classification = models.CharField(
        max_length=20,
        choices=(
            ("prescription", "Prescription required"),
            ("non_prescription", "Non-prescription"),
            ("unverified", "Withdraw verification"),
        ),
    )
    source = models.JSONField()
    sku = models.CharField(max_length=64)
    brand_name = models.CharField(max_length=180)
    brand_name_dari = models.CharField(max_length=180)
    brand_name_pashto = models.CharField(max_length=180)
    generic_name = models.CharField(max_length=180)
    generic_name_dari = models.CharField(max_length=180)
    generic_name_pashto = models.CharField(max_length=180)
    strength = models.CharField(max_length=100)
    pack_size = models.CharField(max_length=100)
    barcode = models.CharField(max_length=64)
    manufacturer_key = models.UUIDField()
    dosage_form_key = models.UUIDField()
    form_code = models.CharField(max_length=40, default="")
    form_name = models.CharField(max_length=80, default="")
    form_name_dari = models.CharField(max_length=80, default="")
    form_name_pashto = models.CharField(max_length=80, default="")
    maker_name = models.CharField(max_length=180, default="")
    maker_name_dari = models.CharField(max_length=180, default="")
    maker_name_pashto = models.CharField(max_length=180, default="")
    maker_country = models.CharField(max_length=2, default="")
    country_of_manufacture = models.CharField(max_length=120)

    class Meta:
        ordering = ("-created_at", "-pk")

    def save(self, *args, **kwargs):
        if not self._state.adding:
            raise ValidationError("Issue a new dispensing decision to supersede this one.")
        return super().save(*args, **kwargs)

    def delete(self, *args, **kwargs):
        raise ValidationError("Dispensing reviews are historical records.")


class MedicineImportJob(TimeStampedUUIDModel):
    class Mode(models.TextChoices):
        CREATE_NEW = "CREATE_NEW", "Create new only"
        UPDATE_EXISTING = "UPDATE_EXISTING", "Update existing metadata"
        SKIP_EXISTING = "SKIP_EXISTING", "Skip existing"

    class Status(models.TextChoices):
        PREVIEWED = "PREVIEWED", "Previewed"
        COMPLETED = "COMPLETED", "Completed"
        FAILED = "FAILED", "Failed"

    uploaded_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.RESTRICT,
        related_name="medicine_import_jobs",
    )
    original_filename = models.CharField(max_length=255)
    mode = models.CharField(max_length=24, choices=Mode.choices)
    status = models.CharField(max_length=16, choices=Status.choices, default=Status.PREVIEWED)
    normalized_payload = models.JSONField(default=dict)
    validation_report = models.JSONField(default=dict)
    result_report = models.JSONField(default=dict, blank=True)
    confirmed_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ("-created_at",)
        indexes = [models.Index(fields=("uploaded_by", "status", "-created_at"))]

    def __str__(self):
        return f"{self.original_filename} / {self.status}"


def validate_medicine_image(value):
    validate_catalog_image(value)


class MedicineImage(TimeStampedUUIDModel):
    medicine = models.ForeignKey(Medicine, on_delete=models.CASCADE, related_name="images")
    image = models.ImageField(
        upload_to="medicines/%Y/%m/",
        blank=True,
        validators=[
            FileExtensionValidator(["jpg", "jpeg", "png", "webp"]),
            validate_image_size,
            validate_medicine_image,
        ],
    )
    alt_text = models.CharField(max_length=180, blank=True)
    is_primary = models.BooleanField(default=False)

    class Meta:
        ordering = ("-is_primary", "created_at")
        constraints = [
            models.UniqueConstraint(
                fields=("medicine",),
                condition=Q(is_primary=True),
                name="unique_primary_image_per_medicine",
            )
        ]

    def clean(self):
        if self.image and Path(self.image.name).suffix.lower() not in {
            ".jpg",
            ".jpeg",
            ".png",
            ".webp",
        }:
            raise ValidationError({"image": "Unsupported image type."})

    def save(self, *args, **kwargs):
        if self.is_primary:
            self.medicine.images.exclude(pk=self.pk).filter(is_primary=True).update(
                is_primary=False
            )
        elif not self.medicine.images.exclude(pk=self.pk).exists():
            self.is_primary = True
        super().save(*args, **kwargs)


class SupplierReview(TimeStampedUUIDModel):
    """A private proposal. Neither a stock receipt nor authority to publish a pack."""

    workbook_sha256 = models.CharField(max_length=64)
    manifest_sha256 = models.CharField(max_length=64)
    worksheet = models.CharField(max_length=80)
    source_row = models.PositiveIntegerField(null=True)
    sku = models.CharField(max_length=64)
    scope = models.CharField(max_length=12)
    name = models.CharField(max_length=180)
    disposition = models.CharField(max_length=48)
    question = models.TextField(blank=True)
    flags = models.JSONField(default=list, blank=True)
    evidence = models.JSONField()
    medicine = models.ForeignKey(
        Medicine, null=True, on_delete=models.PROTECT, related_name="supplier_reviews"
    )
    created_draft = models.BooleanField(default=False)
    draft_snapshot = models.CharField(max_length=64, blank=True)
    archived_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ("sku",)
        constraints = [
            models.UniqueConstraint(fields=("workbook_sha256", "sku"), name="unique_supplier_sku"),
            models.UniqueConstraint(
                fields=("workbook_sha256", "worksheet", "source_row"), name="unique_supplier_line"
            ),
        ]

    def __str__(self):
        return f"{self.sku} / {self.name}"


class CatalogueEvidence(TimeStampedUUIDModel):
    """Restricted intake originals. Never served through public media or serializers."""

    workbook_sha256 = models.CharField(max_length=64, unique=True)
    package_sha256 = models.CharField(max_length=64)
    originals = models.BinaryField()


class CatalogueProposal(TimeStampedUUIDModel):
    """Editable proposal distinct from the immutable supplier statement and live item."""

    sku = models.CharField(max_length=64, unique=True)
    medicine = models.OneToOneField(
        Medicine, null=True, on_delete=models.PROTECT, related_name="catalogue_proposal"
    )
    source = models.OneToOneField(SupplierReview, null=True, on_delete=models.PROTECT)
    fields = models.JSONField(default=dict)
    photos = models.JSONField(default=list)
    base = models.CharField(max_length=64, blank=True)
    revision = models.PositiveIntegerField(default=1)
    archived = models.BooleanField(default=False)
    pending = models.BooleanField(default=True)


class CataloguePicture(TimeStampedUUIDModel):
    """Private comparison assets and staff uploads. Only a reviewed selection is published."""

    batch = models.ForeignKey(CatalogueEvidence, null=True, on_delete=models.PROTECT)
    proposal = models.ForeignKey(CatalogueProposal, null=True, on_delete=models.PROTECT)
    reference = models.CharField(max_length=48, unique=True)
    title = models.CharField(max_length=300)
    observations = models.TextField(blank=True)
    related = models.JSONField(default=list)
    photo = models.BinaryField()
    mime_type = models.CharField(max_length=40)


class CatalogueDecision(TimeStampedUUIDModel):
    proposal = models.ForeignKey(
        CatalogueProposal, related_name="decisions", on_delete=models.PROTECT
    )
    actor = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.PROTECT)
    action = models.CharField(max_length=24)
    notes = models.CharField(max_length=500, blank=True)
    changes = models.JSONField(default=dict)


class InventoryBatch(TimeStampedUUIDModel):
    class QualityStatus(models.TextChoices):
        PENDING = "PENDING", "Pending inspection"
        APPROVED = "APPROVED", "Approved"
        QUARANTINED = "QUARANTINED", "Quarantined"
        REJECTED = "REJECTED", "Rejected"

    medicine = models.ForeignKey(Medicine, on_delete=models.RESTRICT, related_name="batches")
    branch = models.ForeignKey(PharmacyBranch, on_delete=models.RESTRICT, related_name="batches")
    storage_location = models.ForeignKey(
        "operations.StorageLocation",
        null=True,
        blank=True,
        on_delete=models.SET_NULL,
        related_name="batches",
    )
    batch_number = models.CharField(max_length=100)
    expiry_date = models.DateField()
    available_quantity = models.PositiveIntegerField(default=0)
    source_import_key = models.CharField(max_length=180, unique=True, null=True, blank=True)
    source_inventory = models.JSONField(default=dict, blank=True)
    source_location = models.CharField(max_length=180, null=True, blank=True)
    source_shelf = models.CharField(max_length=100, null=True, blank=True)
    source_supplier = models.CharField(max_length=200, null=True, blank=True)
    received_date = models.DateField(null=True, blank=True)
    purchase_price = models.DecimalField(
        max_digits=14, decimal_places=2, validators=[MinValueValidator(0)]
    )
    selling_price = models.DecimalField(
        max_digits=14, decimal_places=2, validators=[MinValueValidator(0)]
    )
    quality_status = models.CharField(
        max_length=16,
        choices=QualityStatus.choices,
        default=QualityStatus.APPROVED,
    )
    inspection_notes = models.TextField(blank=True)
    inspected_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        null=True,
        blank=True,
        on_delete=models.SET_NULL,
        related_name="inventory_batches_inspected",
    )
    inspected_at = models.DateTimeField(null=True, blank=True)
    verified_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        null=True,
        blank=True,
        on_delete=models.SET_NULL,
        related_name="inventory_batches_verified",
    )
    verified_at = models.DateTimeField(null=True, blank=True)
    is_active = models.BooleanField(default=True)

    class Meta:
        constraints = [
            models.UniqueConstraint(
                fields=("branch", "medicine", "batch_number"), name="unique_branch_medicine_batch"
            ),
            models.CheckConstraint(
                condition=Q(available_quantity__gte=0), name="batch_quantity_nonnegative"
            ),
            models.CheckConstraint(
                condition=Q(selling_price__gte=0), name="selling_price_nonnegative"
            ),
            models.CheckConstraint(
                condition=Q(purchase_price__gte=0), name="purchase_price_nonnegative"
            ),
        ]
        indexes = [
            models.Index(fields=("branch", "medicine", "is_active", "expiry_date")),
            models.Index(fields=("quality_status", "expiry_date")),
            models.Index(fields=("storage_location", "is_active")),
        ]
        ordering = ("expiry_date", "created_at")

    def __str__(self):
        return f"{self.medicine} / {self.batch_number}"


class AutomaticPromotion(TimeStampedUUIDModel):
    """One exact SKU, fulfillment branch and channel; no campaign stacking."""

    class Channel(models.TextChoices):
        MOBILE = "mobile", "Mobile"
        WEB = "web", "Website"

    name = models.CharField(max_length=160)
    medicine = models.ForeignKey(Medicine, on_delete=models.RESTRICT, related_name="promotions")
    branch = models.ForeignKey(PharmacyBranch, on_delete=models.RESTRICT, related_name="promotions")
    channel = models.CharField(max_length=12, choices=Channel.choices)
    percent_off = models.DecimalField(max_digits=5, decimal_places=2, null=True, blank=True)
    fixed_off = models.DecimalField(max_digits=12, decimal_places=2, null=True, blank=True)
    enabled = models.BooleanField(default=False)
    starts_at = models.DateTimeField()
    ends_at = models.DateTimeField()
    is_development_test = models.BooleanField(default=False)
    development_tag = models.CharField(max_length=100, blank=True, db_index=True)

    class Meta:
        ordering = ("-created_at",)
        constraints = [
            models.CheckConstraint(
                condition=(
                    Q(
                        percent_off__isnull=False,
                        percent_off__gt=0,
                        percent_off__lt=100,
                        fixed_off__isnull=True,
                    )
                    | Q(percent_off__isnull=True, fixed_off__isnull=False, fixed_off__gt=0)
                ),
                name="promotion_one_reduction",
            ),
            models.CheckConstraint(
                condition=Q(ends_at__gt=models.F("starts_at")), name="promotion_window_valid"
            ),
        ]
        indexes = [models.Index(fields=("medicine", "branch", "channel", "enabled"))]

    def clean(self):
        super().clean()
        if self.starts_at and self.ends_at and self.ends_at <= self.starts_at:
            raise ValidationError({"ends_at": "End time must be after the start time."})
        if (self.percent_off is None) == (self.fixed_off is None):
            raise ValidationError("Choose one percentage or one fixed AFN reduction.")
        if self.fixed_off is not None and self.fixed_off <= 0:
            raise ValidationError({"fixed_off": "Use a positive AFN amount."})
        if self.enabled and self.medicine_id:
            from .dispensing import dispensing_status

            if dispensing_status(self.medicine) != "non_prescription":
                raise ValidationError("Only cleared non-prescription packs qualify for promotions.")
        if self.percent_off is not None and not 0 < self.percent_off < 100:
            raise ValidationError(
                {"percent_off": "Use a percentage greater than zero and less than 100."}
            )
        if self.enabled and self.medicine_id and self.branch_id and self.starts_at and self.ends_at:
            conflict = (
                type(self)
                .objects.filter(
                    medicine_id=self.medicine_id,
                    branch_id=self.branch_id,
                    channel=self.channel,
                    enabled=True,
                    starts_at__lt=self.ends_at,
                    ends_at__gt=self.starts_at,
                )
                .exclude(pk=self.pk)
            )
            if conflict.exists():
                raise ValidationError(
                    "An enabled promotion already overlaps this exact SKU, branch and channel."
                )

    def save(self, *args, **kwargs):
        # A persistent SKU row acts as the mutex even when the scope has no
        # promotion yet. PostgreSQL row locks prevent concurrent first inserts.
        with transaction.atomic():
            old_id = (
                type(self).objects.filter(pk=self.pk).values_list("medicine_id", flat=True).first()
            )
            ids = {value for value in (old_id, self.medicine_id) if value}
            list(Medicine.objects.select_for_update().filter(pk__in=ids).order_by("pk"))
            self.full_clean()
            super().save(*args, **kwargs)

    def delete(self, *args, **kwargs):
        with transaction.atomic():
            Medicine.objects.select_for_update().get(pk=self.medicine_id)
            return super().delete(*args, **kwargs)

    def __str__(self):
        return f"{self.name} / {self.medicine.sku} / {self.channel}"
