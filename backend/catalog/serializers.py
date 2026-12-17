from copy import copy

from django.conf import settings
from django.core.exceptions import ValidationError as DjangoValidationError
from django.db import transaction
from django.urls import reverse
from drf_spectacular.utils import extend_schema_field
from rest_framework import serializers

from .customer_identity import customer_copy, detail_evidence
from .dispensing import dispensing_status
from .display_labels import CATEGORY_LABELS, FORM_LABELS, MANUFACTURERS
from .models import (
    Category,
    DosageForm,
    Manufacturer,
    Medicine,
    MedicineImage,
    MedicineImportJob,
)
from .pharmacy_availability import report_label, reported
from .pricing import eligible_batches, quote_price, request_pricing_context
from .retail import customer_retail
from .review_photos import photo_fields


class CustomerLabelSerializer(serializers.ModelSerializer):
    labels = {}

    def to_representation(self, instance):
        data = super().to_representation(instance)
        view = self.context.get("view")
        if (getattr(view, "basename", "") or "").startswith("staff-"):
            return data
        key = " ".join(instance.name.casefold().split())
        labels = self.labels.get(key)
        if labels:
            for field, value in zip(("name_dari", "name_pashto"), labels, strict=True):
                if not data[field].strip():
                    data[field] = value
        return data


class CategorySerializer(CustomerLabelSerializer):
    labels = CATEGORY_LABELS
    image_url = serializers.SerializerMethodField()

    class Meta:
        model = Category
        fields = (
            "id",
            "name",
            "name_dari",
            "name_pashto",
            "slug",
            "parent_id",
            "image_url",
            "display_order",
        )

    def get_image_url(self, obj: Category) -> str:
        if not obj.image:
            return ""
        view = self.context.get("view")
        basename = getattr(view, "basename", "category")
        route = "staff-category-image" if basename == "staff-category" else "category-image"
        path = reverse(route, kwargs={"pk": obj.pk})
        request = self.context.get("request")
        return request.build_absolute_uri(path) if request else path


class StaffCategorySerializer(CategorySerializer):
    class Meta(CategorySerializer.Meta):
        fields = CategorySerializer.Meta.fields + ("image", "status", "created_at", "updated_at")
        extra_kwargs = {"image": {"write_only": True, "required": False}}
        read_only_fields = ("id", "image_url", "created_at", "updated_at")

    def update(self, instance, validated_data):
        old_image = instance.image
        replacing = "image" in validated_data
        updated = super().update(instance, validated_data)
        if replacing and old_image and old_image.name != updated.image.name:
            old_image.storage.delete(old_image.name)
        return updated


class NamedSerializer(serializers.ModelSerializer):
    class Meta:
        fields = ("id", "name")


class ManufacturerSerializer(CustomerLabelSerializer):
    labels = {key: (name, name) for key, name in MANUFACTURERS.items()}
    logo_url = serializers.SerializerMethodField()
    product_count = serializers.IntegerField(read_only=True, default=0)

    class Meta:
        model = Manufacturer
        fields = (
            "id",
            "name",
            "name_dari",
            "name_pashto",
            "country_code",
            "website",
            "logo_url",
            "display_order",
            "product_count",
        )

    def get_logo_url(self, obj: Manufacturer) -> str:
        if not obj.logo:
            return ""
        view = self.context.get("view")
        basename = getattr(view, "basename", "manufacturer")
        route = (
            "staff-manufacturer-logo" if basename == "staff-manufacturer" else "manufacturer-logo"
        )
        path = reverse(route, kwargs={"pk": obj.pk})
        request = self.context.get("request")
        return request.build_absolute_uri(path) if request else path


class StaffManufacturerSerializer(ManufacturerSerializer):
    class Meta(ManufacturerSerializer.Meta):
        fields = ManufacturerSerializer.Meta.fields + (
            "logo",
            "status",
            "created_at",
            "updated_at",
        )
        extra_kwargs = {"logo": {"write_only": True, "required": False}}
        read_only_fields = ("id", "logo_url", "created_at", "updated_at")

    def validate_country_code(self, value):
        normalized = value.strip().upper()
        if normalized and (len(normalized) != 2 or not normalized.isalpha()):
            raise serializers.ValidationError("Use a two-letter country code.")
        return normalized

    def update(self, instance, validated_data):
        old_logo = instance.logo
        replacing = "logo" in validated_data
        updated = super().update(instance, validated_data)
        if replacing and old_logo and old_logo.name != updated.logo.name:
            old_logo.storage.delete(old_logo.name)
        return updated


class DosageFormSerializer(CustomerLabelSerializer):
    labels = FORM_LABELS

    class Meta:
        model = DosageForm
        fields = ("id", "code", "name", "name_dari", "name_pashto")


class MedicineImageSerializer(serializers.ModelSerializer):
    medicine_id = serializers.PrimaryKeyRelatedField(
        source="medicine",
        queryset=Medicine.objects.all(),
    )
    image_url = serializers.SerializerMethodField()

    class Meta:
        model = MedicineImage
        # Primary-image replacement locks the medicine and demotes the previous image.
        # The partial unique index then checks the resulting state at the database.
        validators = []
        fields = (
            "id",
            "medicine_id",
            "image",
            "image_url",
            "alt_text",
            "is_primary",
            "created_at",
            "updated_at",
        )
        extra_kwargs = {"image": {"write_only": True}}
        read_only_fields = ("id", "image_url", "created_at", "updated_at")

    def get_image_url(self, obj) -> str:
        path = reverse("medicine-image-content", kwargs={"pk": obj.pk})
        request = self.context.get("request")
        return request.build_absolute_uri(path) if request else path

    def validate_image(self, value):
        if getattr(value, "content_type", "") not in {
            "image/jpeg",
            "image/png",
            "image/webp",
        }:
            raise serializers.ValidationError("Upload a JPEG, PNG, or WebP image.")
        return value

    def validate(self, attrs):
        if self.instance is None and not attrs.get("image"):
            raise serializers.ValidationError({"image": "A medicine image is required."})
        if (
            self.instance is not None
            and self.instance.is_primary
            and attrs.get("is_primary") is False
        ):
            raise serializers.ValidationError(
                {"is_primary": "Select another primary image before unsetting this one."}
            )
        return attrs

    @transaction.atomic
    def create(self, validated_data):
        medicine = Medicine.objects.select_for_update().get(pk=validated_data["medicine"].pk)
        validated_data["medicine"] = medicine
        if validated_data.get("is_primary") or not medicine.images.exists():
            medicine.images.filter(is_primary=True).update(is_primary=False)
            validated_data["is_primary"] = True
        return super().create(validated_data)

    @transaction.atomic
    def update(self, instance, validated_data):
        Medicine.objects.select_for_update().get(pk=instance.medicine_id)
        old_image = instance.image
        replacing_image = "image" in validated_data
        if validated_data.get("is_primary"):
            instance.medicine.images.exclude(pk=instance.pk).filter(is_primary=True).update(
                is_primary=False
            )
        updated = super().update(instance, validated_data)
        if replacing_image and old_image and old_image.name != updated.image.name:
            old_image.storage.delete(old_image.name)
        return updated


class MedicineSerializer(serializers.ModelSerializer):
    def to_representation(self, instance):
        # Already imported workbook rows remain byte-for-byte untouched in storage.
        if isinstance(self, StaffMedicineSerializer):
            return super().to_representation(instance)
        result = super().to_representation(customer_copy(instance))
        if instance.current_dispensing_review_id:
            # A corrected display name is not a different record for clinical purposes.
            result["dispensing_status"] = dispensing_status(instance)
        # Keep in_stock, FEFO quantities, prices and dispensing decisions independent.
        result["pharmacy_in_stock"] = reported(instance)
        report_label(instance, result)
        profile = getattr(instance, "pharmacy_product", None)
        if profile and profile.photo_id:
            from .retail_media import retail_image

            # Evaluate the stored identity before applying any legacy customer aliases.
            # Never send superseded or mismatched pictures to another client gallery.
            kind, url = retail_image(instance, self._photo_url)
            result["retail"].update(
                image_kind=kind, image_url=url, thumbnail_url=url, detail_image_url=url
            )
            reviewed = (instance.source_inventory or {}).get("approved_photos", [])
            if (
                not isinstance(reviewed, list)
                or not reviewed
                or str(profile.photo_id) != reviewed[0]
            ):
                reviewed = []
            result["images"] = [
                image
                for image in result["images"]
                if url and (image["image_url"] == url or str(image["id"]) in reviewed)
            ]
            if reviewed and url:
                result["retail"]["gallery_urls"] = [
                    image["image_url"] for image in result["images"]
                ]
            fallback = "/static/medicine-fallback.svg"
            request = self.context.get("request")
            result["image_url"] = url or (
                request.build_absolute_uri(fallback) if request else fallback
            )
            return result
        # Tie temporary images to the stored pack, before customer label aliases.
        result["retail"].update(
            photo_fields(instance, result["retail"], self._photo_url, self.context.get("request"))
        )
        return result

    manufacturer = ManufacturerSerializer(read_only=True)
    category = CategorySerializer(read_only=True)
    dosage_form = DosageFormSerializer(read_only=True)
    image_url = serializers.SerializerMethodField()
    images = MedicineImageSerializer(many=True, read_only=True)
    price = serializers.SerializerMethodField()
    pricing = serializers.SerializerMethodField()
    available_quantity = serializers.SerializerMethodField()
    in_stock = serializers.SerializerMethodField()
    retail = serializers.SerializerMethodField()
    dispensing_status = serializers.SerializerMethodField()
    demo_purchase_mode = serializers.SerializerMethodField()

    class Meta:
        model = Medicine
        fields = (
            "id",
            "sku",
            "brand_name",
            "brand_name_dari",
            "brand_name_pashto",
            "generic_name",
            "generic_name_dari",
            "generic_name_pashto",
            "manufacturer",
            "category",
            "dosage_form",
            "strength",
            "pack_size",
            "description",
            "description_dari",
            "description_pashto",
            "storage_instructions",
            "family_code",
            "shopper_category",
            "prescription_required",
            "dispensing_status",
            "demo_purchase_mode",
            "retail",
            "image_url",
            "images",
            "price",
            "pricing",
            "available_quantity",
            "in_stock",
        )

    @extend_schema_field(serializers.JSONField())
    def get_retail(self, obj):
        result = customer_retail(obj, self._photo_url)
        if getattr(self.context.get("view"), "action", "") == "retrieve":
            result["source_detail"] = detail_evidence(obj)
        if settings.SETTINGS_MODULE == "pharmacy.emulator_settings" and obj.sku.startswith(
            "REVIEW-SHOWCASE-"
        ):
            images = [
                self._photo_url(photo)
                for photo in obj.images.all()
                if photo.image and photo.image.storage.exists(photo.image.name)
            ]
            if images:
                result.update(
                    image_kind="synthetic review gallery",
                    image_url=images[0],
                    detail_image_url=images[0],
                    thumbnail_url=images[0],
                    gallery_urls=images,
                )
        return result

    def _photo_url(self, picture):
        return MedicineImageSerializer(picture, context=self.context).data["image_url"]

    def get_dispensing_status(self, obj) -> str:
        return dispensing_status(obj)

    def get_demo_purchase_mode(self, obj) -> str | None:
        # Legacy clients accept this nullable field. Checkout always uses dispensing_status.
        return None

    def eligible_batches(self, obj):
        branch, _ = self.pricing_context()
        key = str(branch.pk) if branch else "none"
        cache = getattr(obj, "_eligible_batch_cache", {}).get(key)
        if cache is None:
            cache = list(eligible_batches(obj, branch))
            obj._eligible_batch_cache = {key: cache}
        return cache

    def pricing_context(self):
        if not hasattr(self, "_pricing_scope"):
            self._pricing_scope = request_pricing_context(self.context.get("request"))
        return self._pricing_scope

    @extend_schema_field(serializers.JSONField())
    def get_pricing(self, obj):
        branch, channel = self.pricing_context()
        key = (str(branch.pk) if branch else None, channel)
        cache = getattr(obj, "_price_quote_cache", {})
        if key not in cache:
            cache[key] = quote_price(obj, branch=branch, channel=channel)
            obj._price_quote_cache = cache
        return cache[key]

    def get_price(self, obj) -> str | None:
        return self.get_pricing(obj)["selling_price"]

    def get_available_quantity(self, obj) -> int:
        return sum(batch.available_quantity for batch in self.eligible_batches(obj))

    def get_in_stock(self, obj) -> bool:
        return bool(self.eligible_batches(obj))

    def get_image_url(self, obj) -> str:
        primary = obj.images.first()
        if primary and primary.image and primary.image.storage.exists(primary.image.name):
            return MedicineImageSerializer(primary, context=self.context).data["image_url"]
        request = self.context.get("request")
        path = "/static/medicine-fallback.svg"
        return request.build_absolute_uri(path) if request else path


class StaffMedicineSerializer(MedicineSerializer):
    def update(self, instance, validated_data):
        from django.db import transaction

        with transaction.atomic():
            current = Medicine.objects.select_for_update().get(pk=instance.pk)
            if hasattr(current, "pharmacy_product"):
                from rest_framework.exceptions import PermissionDenied

                raise PermissionDenied("Use the assigned pharmacy workflow for this product.")
            # Re-evaluate the capability and source constraints against the locked row.
            self.instance = current
            self.validate(validated_data)
            return super().update(current, validated_data)

    def validate(self, attrs):
        from common.capabilities import require_pharmaceutical_authority

        from .sourced_import import validate_sourced_medicine_write

        if self.instance is None or (
            "prescription_required" in attrs
            and attrs["prescription_required"] != self.instance.prescription_required
        ):
            request = self.context.get("request")
            require_pharmaceutical_authority(getattr(request, "user", None))
        candidate = copy(self.instance) if self.instance is not None else Medicine()
        for field, value in attrs.items():
            setattr(candidate, field, value)
        try:
            validate_sourced_medicine_write(candidate, original=self.instance)
        except DjangoValidationError as exc:
            raise serializers.ValidationError(exc.message_dict) from exc
        return attrs

    manufacturer_id = serializers.PrimaryKeyRelatedField(
        source="manufacturer",
        queryset=Manufacturer.objects.all(),
        allow_null=True,
        required=False,
    )
    category_id = serializers.PrimaryKeyRelatedField(
        source="category",
        queryset=Category.objects.all(),
        allow_null=True,
        required=False,
    )
    dosage_form_id = serializers.PrimaryKeyRelatedField(
        source="dosage_form",
        queryset=DosageForm.objects.all(),
    )

    class Meta(MedicineSerializer.Meta):
        fields = MedicineSerializer.Meta.fields + (
            "manufacturer_id",
            "category_id",
            "dosage_form_id",
            "barcode",
            "status",
            "created_at",
            "updated_at",
        )
        read_only_fields = (
            "id",
            "manufacturer",
            "category",
            "dosage_form",
            "image_url",
            "images",
            "price",
            "available_quantity",
            "in_stock",
            "created_at",
            "updated_at",
        )


class MedicineImportJobSerializer(serializers.ModelSerializer):
    uploaded_by_email = serializers.EmailField(source="uploaded_by.email", read_only=True)

    class Meta:
        model = MedicineImportJob
        fields = (
            "id",
            "original_filename",
            "mode",
            "status",
            "validation_report",
            "result_report",
            "uploaded_by_email",
            "confirmed_at",
            "created_at",
            "updated_at",
        )
        read_only_fields = fields


class DispensingReviewInputSerializer(serializers.Serializer):
    classification = serializers.ChoiceField(
        choices=["prescription", "non_prescription", "unverified"]
    )
    evidence = serializers.CharField(max_length=300)
    review_token = serializers.RegexField(r"^[0-9a-f]{64}$")


class DispensingReviewSummarySerializer(serializers.Serializer):
    medicine_id = serializers.UUIDField()
    sku = serializers.CharField()
    review_eligible = serializers.BooleanField()
    brand_name = serializers.CharField()
    generic_name = serializers.CharField()
    strength = serializers.CharField()
    pack_size = serializers.CharField()
    dosage_form = serializers.CharField()
    manufacturer = serializers.CharField()
    dispensing_status = serializers.CharField()
    review_token = serializers.CharField()
    review_id = serializers.UUIDField(allow_null=True)
