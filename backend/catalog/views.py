import hashlib
import mimetypes
import re
from decimal import Decimal, InvalidOperation
from functools import cached_property
from uuid import UUID

from django.conf import settings
from django.db import transaction
from django.db.models import (
    Case,
    CharField,
    Count,
    Exists,
    F,
    IntegerField,
    OuterRef,
    Q,
    Value,
    When,
)
from django.http import FileResponse, Http404, HttpResponse, HttpResponseNotModified
from django.utils import timezone
from drf_spectacular.utils import extend_schema
from rest_framework import filters, permissions, viewsets
from rest_framework.decorators import action
from rest_framework.exceptions import PermissionDenied, ValidationError
from rest_framework.pagination import PageNumberPagination
from rest_framework.parsers import FormParser, JSONParser, MultiPartParser
from rest_framework.response import Response

from accounts.models import User
from operations.permissions import IsOperationsStaff, is_operations_staff

from .bulk_import import build_import_preview, confirm_import, import_template_bytes
from .customer_identity import IRON_CATEGORIES, legacy_identity, workbook_family_hashes
from .dispensing import confirmed_nonprescription, needs_prescription
from .models import (
    AutomaticPromotion,
    Category,
    DosageForm,
    InventoryBatch,
    Manufacturer,
    Medicine,
    MedicineImage,
    MedicineImportJob,
    RecordStatus,
)
from .package_derivatives import (
    SIZES,
    demo_illustration_source,
    derivative_path,
    indexed_sources,
    local_pack_source,
    local_review_store,
    storefront_pack_source,
)
from .pricing import prime_catalogue_quotes, request_pricing_context
from .retail import CURATED_SKUS, label_receipts
from .retail_media import DOCUMENTED_PACKS
from .serializers import (
    CategorySerializer,
    DispensingReviewInputSerializer,
    DispensingReviewSummarySerializer,
    DosageFormSerializer,
    ManufacturerSerializer,
    MedicineImageSerializer,
    MedicineImportJobSerializer,
    MedicineSerializer,
    StaffCategorySerializer,
    StaffManufacturerSerializer,
    StaffMedicineSerializer,
)


class CanManageMedicineImages(permissions.BasePermission):
    message = "Only pharmacy staff can manage medicine images."

    def has_permission(self, request, view):
        return is_operations_staff(request.user)


class IsCatalogueAdministrator(permissions.BasePermission):
    message = "Only administrators may perform bulk catalogue imports."

    def has_permission(self, request, view):
        user = request.user
        return bool(is_operations_staff(user) and user.role == User.Role.ADMIN)


class CategoryViewSet(viewsets.ReadOnlyModelViewSet):
    permission_classes = [permissions.AllowAny]
    pagination_class = None
    serializer_class = CategorySerializer
    public_medicines = Medicine.objects.filter(status=Medicine.Status.ACTIVE).exclude(
        sku__startswith="DEMO-"
    )
    queryset = (
        Category.objects.filter(status=RecordStatus.ACTIVE)
        .annotate(has_public_medicines=Exists(public_medicines.filter(category_id=OuterRef("pk"))))
        .filter(has_public_medicines=True)
        .select_related("parent")
    )

    def get_queryset(self):
        queryset = super().get_queryset()
        if self.action == "list" and queryset.filter(slug=IRON_CATEGORIES[0]).exists():
            return queryset.exclude(slug=IRON_CATEGORIES[1])
        return queryset

    def get_object(self):
        # Historical links to either iron category UUID remain valid after the
        # assignments move to the canonical category on the isolated demo.
        pk = self.kwargs.get("pk")
        try:
            category_id = UUID(str(pk))
        except (ValueError, TypeError):
            return super().get_object()
        if Category.objects.filter(pk=category_id, slug=IRON_CATEGORIES[1]).exists():
            canonical = self.get_queryset().filter(slug=IRON_CATEGORIES[0]).first()
            if canonical is not None:
                return canonical
        return super().get_object()

    @action(detail=True, methods=("get",), url_path="image")
    def image(self, request, pk=None):
        instance = self.get_object()
        if not instance.image:
            fallback = settings.BASE_DIR / "static" / "medicine-fallback.svg"
            return FileResponse(fallback.open("rb"), content_type="image/svg+xml")
        content_type = mimetypes.guess_type(instance.image.name)[0] or "application/octet-stream"
        response = FileResponse(instance.image.open("rb"), content_type=content_type)
        response["Cache-Control"] = "public, max-age=3600, stale-while-revalidate=86400"
        response["X-Content-Type-Options"] = "nosniff"
        return response


class StaffCategoryViewSet(viewsets.ModelViewSet):
    serializer_class = StaffCategorySerializer
    permission_classes = (IsOperationsStaff,)
    parser_classes = (MultiPartParser, FormParser, JSONParser)
    filter_backends = (filters.SearchFilter, filters.OrderingFilter)
    search_fields = ("name", "name_dari", "slug")
    ordering_fields = ("display_order", "name", "created_at", "updated_at")
    ordering = ("display_order", "name")
    queryset = Category.objects.select_related("parent").all()

    def get_queryset(self):
        queryset = super().get_queryset()
        status = self.request.query_params.get("status", "").strip()
        return queryset.filter(status=status) if status else queryset

    @action(detail=True, methods=("get",), url_path="image")
    def image(self, request, pk=None):
        instance = self.get_object()
        if not instance.image:
            fallback = settings.BASE_DIR / "static" / "medicine-fallback.svg"
            return FileResponse(fallback.open("rb"), content_type="image/svg+xml")
        content_type = mimetypes.guess_type(instance.image.name)[0] or "application/octet-stream"
        return FileResponse(instance.image.open("rb"), content_type=content_type)

    def perform_destroy(self, instance):
        image = instance.image
        if instance.children.exists() or instance.medicines.exists():
            raise ValidationError("Deactivate categories that are already in use.")
        super().perform_destroy(instance)
        if image:
            image.storage.delete(image.name)


class ManufacturerViewSet(viewsets.ReadOnlyModelViewSet):
    permission_classes = [permissions.AllowAny]
    pagination_class = None
    serializer_class = ManufacturerSerializer
    queryset = (
        Manufacturer.objects.filter(status=RecordStatus.ACTIVE)
        .annotate(
            product_count=Count(
                "medicines",
                filter=Q(
                    medicines__status=Medicine.Status.ACTIVE,
                )
                & ~Q(medicines__sku__startswith="DEMO-"),
                distinct=True,
            )
        )
        .filter(product_count__gt=0)
    )

    @action(detail=True, methods=("get",), url_path="logo")
    def logo(self, request, pk=None):
        instance = self.get_object()
        if not instance.logo:
            fallback = settings.BASE_DIR / "static" / "medicine-fallback.svg"
            return FileResponse(fallback.open("rb"), content_type="image/svg+xml")
        content_type = mimetypes.guess_type(instance.logo.name)[0] or "application/octet-stream"
        response = FileResponse(instance.logo.open("rb"), content_type=content_type)
        response["Cache-Control"] = "public, max-age=3600, stale-while-revalidate=86400"
        response["X-Content-Type-Options"] = "nosniff"
        return response


class StaffManufacturerViewSet(viewsets.ModelViewSet):
    serializer_class = StaffManufacturerSerializer
    permission_classes = (IsOperationsStaff,)
    parser_classes = (MultiPartParser, FormParser, JSONParser)
    filter_backends = (filters.SearchFilter, filters.OrderingFilter)
    search_fields = ("name", "name_dari", "country_code")
    ordering_fields = ("display_order", "name", "created_at", "updated_at")
    ordering = ("display_order", "name")
    queryset = Manufacturer.objects.all()

    def get_queryset(self):
        queryset = super().get_queryset()
        status = self.request.query_params.get("status", "").strip()
        return queryset.filter(status=status) if status else queryset

    @action(detail=True, methods=("get",), url_path="logo")
    def logo(self, request, pk=None):
        instance = self.get_object()
        if not instance.logo:
            fallback = settings.BASE_DIR / "static" / "medicine-fallback.svg"
            return FileResponse(fallback.open("rb"), content_type="image/svg+xml")
        content_type = mimetypes.guess_type(instance.logo.name)[0] or "application/octet-stream"
        return FileResponse(instance.logo.open("rb"), content_type=content_type)

    def perform_destroy(self, instance):
        logo = instance.logo
        if instance.medicines.exists():
            raise ValidationError("Deactivate manufacturers that are already in use.")
        super().perform_destroy(instance)
        if logo:
            logo.storage.delete(logo.name)


class DosageFormViewSet(viewsets.ReadOnlyModelViewSet):
    permission_classes = [permissions.AllowAny]
    pagination_class = None
    serializer_class = DosageFormSerializer
    queryset = DosageForm.objects.order_by("name")


class CataloguePagination(PageNumberPagination):
    page_size_query_param = "page_size"
    max_page_size = 60


class MedicineViewSet(viewsets.ReadOnlyModelViewSet):
    permission_classes = [permissions.AllowAny]
    serializer_class = MedicineSerializer
    pagination_class = CataloguePagination
    queryset = (
        Medicine.objects.filter(status=Medicine.Status.ACTIVE)
        .exclude(sku__startswith="DEMO-")
        .select_related(
            "manufacturer",
            "category",
            "dosage_form",
            "current_dispensing_review",
            "pharmacy_product",
        )
        .prefetch_related("images")
    )

    @cached_property
    def pricing_scope(self):
        return request_pricing_context(self.request)

    @cached_property
    def legacy_catalogue_rows(self):
        if getattr(settings, "CUSTOMER_DEMO", False) or isinstance(self, StaffMedicineViewSet):
            return {}
        # Bound to the exact known old workbook hashes. Edited records, new staff
        # uploads and other manufacturers retain the identity supplied by staff.
        rows = (
            Medicine.objects.filter(
                sku__in=workbook_family_hashes(),
                family_code__in=set(workbook_family_hashes().values()),
                status=Medicine.Status.ACTIVE,
            )
            .select_related("manufacturer", "dosage_form")
            .only(
                "sku",
                "family_code",
                "brand_name",
                "generic_name",
                "source_inventory",
                "manufacturer__name",
                "dosage_form__name",
            )
        )
        return {item.pk: decision for item in rows if (decision := legacy_identity(item))}

    def identity_queryset(self, queryset):
        if not self.legacy_catalogue_rows:
            return queryset
        expressions = {}
        for field in ("family_code", "brand_name"):
            partitions = {}
            for pk, decision in self.legacy_catalogue_rows.items():
                partitions.setdefault(decision[field], []).append(pk)
            expressions["customer_" + field] = Case(
                *[When(pk__in=ids, then=Value(value)) for value, ids in partitions.items()],
                default=F(field),
                output_field=CharField(),
            )
        return queryset.annotate(**expressions)

    def identity_field(self, field):
        return "customer_" + field if self.legacy_catalogue_rows else field

    @cached_property
    def quote_time(self):
        return timezone.now()

    def _serialize_medicines(self, medicines):
        prime_catalogue_quotes(medicines, *self.pricing_scope, self.quote_time)
        serializer = self.get_serializer(medicines, many=True)
        serializer.child._pricing_scope = self.pricing_scope
        return serializer.data

    def retrieve(self, request, *args, **kwargs):
        include = request.query_params.get("include_variants", "").strip()
        if not include or not self._boolean_parameter("include_variants", include):
            return super().retrieve(request, *args, **kwargs)
        selected = self.get_object()
        members = [selected]
        family_field = self.identity_field("family_code")
        code = getattr(selected, family_field)
        if code:
            siblings = list(
                self.identity_queryset(self.queryset)
                .filter(**{family_field: code})
                .exclude(pk=selected.pk)
            )
            makers = {
                item.manufacturer_id for item in [selected, *siblings] if item.manufacturer_id
            }
            members.extend(
                item
                for item in siblings
                if len(makers) <= 1 or item.manufacturer_id == selected.manufacturer_id
            )
        rows = self._serialize_medicines(members)
        return Response({**rows[0], "family_variants": sorted(rows, key=lambda row: row["sku"])})

    def list(self, request, *args, **kwargs):
        """Return family-aware catalogue pages without changing SKU resources.

        Normal API consumers still receive the existing SKU-paginated response.
        Storefront listings opt in with ``family_listing=true`` and receive one
        representative row per family. Detail clients can request its members.
        """
        family_listing = request.query_params.get("family_listing", "").strip()
        family_enabled = (
            self._boolean_parameter("family_listing", family_listing) if family_listing else False
        )
        queryset = self.filter_queryset(self.get_queryset())
        if not family_enabled:
            page = self.paginate_queryset(queryset)
            rows = self._serialize_medicines(page if page is not None else list(queryset))
        else:
            include = request.query_params.get("include_variants", "").strip()
            include_variants = (
                self._boolean_parameter("include_variants", include)
                if include
                else request.query_params.get("offers", "").strip().lower() != "true"
            )
            # Choose among matching SKUs independently of the requested display order.
            # A blank family code is a standalone SKU, even if its name is shared.
            families = {}
            candidates = list(
                queryset.values_list(
                    "pk", self.identity_field("family_code"), "sku", "manufacturer_id"
                )
            )
            known_makers = {}
            missing_maker = set()
            for _, code, _, maker in candidates:
                if maker and code:
                    known_makers.setdefault(code, set()).add(maker)
                elif code:
                    missing_maker.add(code)
            collisions = {code for code, makers in known_makers.items() if len(makers) > 1}
            # A filter can remove the second known manufacturer from today's
            # candidates. It must not merge an ambiguous legacy row into the first.
            mixed = missing_maker.intersection(known_makers) - collisions
            if mixed:
                family_field = self.identity_field("family_code")
                collisions.update(
                    self.identity_queryset(self.queryset)
                    .filter(**{family_field + "__in": mixed})
                    .order_by()
                    .values(family_field)
                    .annotate(maker_count=Count("manufacturer_id", distinct=True))
                    .filter(maker_count__gt=1)
                    .values_list(family_field, flat=True)
                )
            for rank, (pk, code, sku, maker) in enumerate(candidates):
                # Older hand-curated families may lack a manufacturer on one
                # member. Preserve explicit family membership in that case.
                partition = maker if code in collisions else None
                families.setdefault((partition, bool(code), code or sku), []).append(
                    (sku, pk, rank)
                )
            groups = [sorted(members) for members in families.values()]
            # Sort families by the exact representative's price/name rank.
            groups.sort(key=lambda members: members[0][2])
            page = self.paginate_queryset(groups)
            visible = page if page is not None else groups
            visible = [
                [pk for _, pk, _ in (group if include_variants else group[:1])] for group in visible
            ]
            ids = [pk for group in visible for pk in group]
            medicines = list(queryset.filter(pk__in=ids).order_by())
            details = {row["id"]: row for row in self._serialize_medicines(medicines)}
            rows = []
            for group in visible:
                representative = details.get(str(group[0]))
                if representative is None:
                    continue
                if include_variants:
                    variants = [details[str(pk)] for pk in group if str(pk) in details]
                    representative = {**representative, "family_variants": variants}
                rows.append(representative)
        if page is not None:
            return self.get_paginated_response(rows)
        return Response(rows)

    def get_queryset(self):
        from .pharmacy_availability import with_batch_history

        queryset = with_batch_history(self.identity_queryset(super().get_queryset()))
        if settings.SETTINGS_MODULE != "pharmacy.emulator_settings":
            queryset = queryset.exclude(sku__startswith="REVIEW-SHOWCASE-")
        curated = self.request.query_params.get("curated", "")
        curated_only = self._boolean_parameter("curated", curated) if curated else False
        if curated_only:
            queryset = queryset.filter(
                sku__in=CURATED_SKUS,
                prescription_required=False,
                source_inventory__has_key="verified_retail_image_id",
                images__isnull=False,
            ).distinct()
            queryset = (
                queryset.filter(source_inventory__phase3_synthetic=True)
                if getattr(settings, "CUSTOMER_DEMO", False)
                else confirmed_nonprescription(queryset)
            )
        if "ids" in self.request.query_params:
            identifiers = self.request.query_params["ids"].split(",")
            if len(identifiers) > 60:
                raise ValidationError({"ids": "Request up to 60 medicine IDs at a time."})
            try:
                selected_ids = {UUID(identifier.strip()) for identifier in identifiers}
            except ValueError:
                raise ValidationError({"ids": "Use a comma-separated list of UUIDs."}) from None
            queryset = queryset.filter(pk__in=selected_ids)
        retail_image = self.request.query_params.get("retail_image", "").strip()
        if retail_image:
            has_image = self._boolean_parameter("retail_image", retail_image)
            reviewed = (
                Q(source_inventory__has_key="verified_retail_image_id")
                | Q(pharmacy_product__photo__isnull=False)
                | Q(source_inventory__image_type__in=sorted(DOCUMENTED_PACKS))
            ) & Q(images__isnull=False)
            if local_review_store():
                local_ids = [
                    row.pk
                    for row in self.queryset.filter(
                        sku__in=[s for s in indexed_sources() if s.startswith("MED-")]
                    )
                    if storefront_pack_source(row) and row.images.all()
                ]
                reviewed |= Q(pk__in=local_ids)
            if has_image:
                queryset = queryset.filter(reviewed).distinct()
            else:
                queryset = queryset.exclude(pk__in=self.queryset.filter(reviewed).values("pk"))
        excluded = self.request.query_params.get("exclude_families", "").strip()
        if excluded:
            codes = [code.strip() for code in excluded.split(",")]
            if len(codes) > 120 or any(not re.fullmatch(r"[-\w]{1,180}", code) for code in codes):
                raise ValidationError(
                    {"exclude_families": "Use up to 120 comma-separated family codes."}
                )
            queryset = queryset.exclude(**{self.identity_field("family_code") + "__in": codes})
        search = self.request.query_params.get("search", "").strip()
        category = self.request.query_params.get("category", "").strip()
        collection = self.request.query_params.get("collection", "").strip()
        if collection:
            supplement_categories = (
                "dietary-supplement",
                "nutrition-and-dietary-supplements",
                "vitamins",
                "iron-supplement",
                "iron-supplements",
                "herbal-and-nutracatical-dietary-suppelments",
                "netritional-and-mineral-suppelment-tonics",
            )
            predicates = {
                "daily-supplements": Q(category__slug__in=supplement_categories)
                | Q(shopper_category=Medicine.ShopperCategory.VITAMINS_SUPPLEMENTS),
                "iron-supplements": Q(category__slug__in=("iron-supplement", "iron-supplements")),
                "everyday-care": Q(prescription_required=False)
                & (
                    Q(
                        shopper_category__in=(
                            Medicine.ShopperCategory.PERSONAL_CARE,
                            Medicine.ShopperCategory.BABY_CARE,
                            Medicine.ShopperCategory.SKIN_CARE,
                            Medicine.ShopperCategory.MEDICAL_DEVICES,
                        )
                    )
                    | Q(category__slug__in=("pain-relief", "dietary-supplement", "vitamins"))
                ),
            }
            if collection not in predicates:
                raise ValidationError({"collection": "Choose a valid collection."})
            queryset = queryset.filter(predicates[collection])
            if collection == "everyday-care":
                queryset = confirmed_nonprescription(queryset)
        if search:
            terms = search.translate(
                str.maketrans("۰۱۲۳۴۵۶۷۸۹٠١٢٣٤٥٦٧٨٩", "01234567890123456789")
            ).split()
            for term in terms[:12]:
                predicate = Q()
                from .pharmacy_availability import report

                for key, entry in report().items():
                    if term.casefold() in entry.get("display", {}).get("brand", "").casefold():
                        predicate |= Q(pk=key, sku=entry["sku"], updated_at=entry["updated_at"])
                if any("\u0600" <= ch <= "\u06ff" for ch in term):
                    matching = [
                        sku
                        for sku, receipt in label_receipts().items()
                        if term
                        in receipt.get("title_fa", "").translate(
                            str.maketrans("۰۱۲۳۴۵۶۷۸۹", "0123456789")
                        )
                        or term in receipt.get("generic_fa", "")
                    ]
                    predicate |= Q(sku__in=matching, source_inventory__test_fixture="phase2")
                for field in (
                    "sku",
                    "brand_name",
                    "brand_name_dari",
                    "brand_name_pashto",
                    "generic_name",
                    "generic_name_dari",
                    "generic_name_pashto",
                    "strength",
                    "pack_size",
                    "dosage_form__name",
                    "dosage_form__name_dari",
                    "dosage_form__name_pashto",
                ):
                    predicate |= Q(**{field + "__icontains": term})
                if self.legacy_catalogue_rows:
                    predicate |= Q(customer_brand_name__icontains=term)
                # '250mg' should find a source stored as '250 mg', and vice versa.
                compact = re.fullmatch(r"(\d+(?:\.\d+)?)(mg|mcg|ml|g)", term, re.I)
                if compact:
                    predicate |= Q(strength__icontains=" ".join(compact.groups()))
                queryset = queryset.filter(predicate)
        if category:
            try:
                category_id = UUID(category)
            except ValueError:
                queryset = (
                    queryset.filter(category__slug__in=IRON_CATEGORIES)
                    if category in IRON_CATEGORIES
                    else queryset.filter(category__slug=category)
                )
            else:
                if Category.objects.filter(pk=category_id, slug__in=IRON_CATEGORIES).exists():
                    queryset = queryset.filter(category__slug__in=IRON_CATEGORIES)
                else:
                    queryset = queryset.filter(category_id=category_id)

        shopper_category = self.request.query_params.get("shopper_category", "").strip()
        if shopper_category:
            if shopper_category not in Medicine.ShopperCategory.values:
                raise ValidationError({"shopper_category": "Choose a valid shopper category."})
            queryset = queryset.filter(shopper_category=shopper_category)

        family_code = self.request.query_params.get("family_code", "").strip()
        if family_code:
            queryset = queryset.filter(
                Q(family_code=family_code) | Q(**{self.identity_field("family_code"): family_code})
            )

        manufacturer = self.request.query_params.get("manufacturer", "").strip()
        if manufacturer:
            try:
                manufacturer_id = UUID(manufacturer)
            except ValueError:
                queryset = queryset.filter(manufacturer__name__iexact=manufacturer)
            else:
                queryset = queryset.filter(manufacturer_id=manufacturer_id)

        prescription_required = self.request.query_params.get("prescription_required", "").strip()
        if prescription_required:
            required = self._boolean_parameter("prescription_required", prescription_required)
            queryset = (
                needs_prescription(queryset) if required else confirmed_nonprescription(queryset)
            )

        branch, channel = self.pricing_scope
        in_stock = self.request.query_params.get("in_stock", "").strip()
        if in_stock or curated_only:
            stock = InventoryBatch.objects.filter(
                Q(selling_price__isnull=False) | Q(medicine__list_price__isnull=False),
                medicine=OuterRef("pk"),
                is_active=True,
                quality_status=InventoryBatch.QualityStatus.APPROVED,
                expiry_date__gt=timezone.localdate(self.quote_time),
                available_quantity__gt=0,
                branch__status="ACTIVE",
                branch=branch,
            )
            wanted = self._boolean_parameter("in_stock", in_stock) if in_stock else True
            available = Q(catalogue_in_stock=wanted)
            if (
                wanted
                and not curated_only
                and not isinstance(self, StaffMedicineViewSet)
                and self.request.query_params.get("include_pharmacy") == "true"
            ):
                from .pharmacy_availability import report, reported_filter

                if report():
                    available |= reported_filter()
            queryset = queryset.alias(catalogue_in_stock=Exists(stock)).filter(available)
            if curated_only and in_stock and not self._boolean_parameter("in_stock", in_stock):
                return queryset.none()

        minimum = self._decimal_parameter("min_price")
        maximum = self._decimal_parameter("max_price")
        if minimum is not None and maximum is not None and minimum > maximum:
            raise ValidationError({"max_price": "Must be greater than or equal to min_price."})
        ordering = self.request.query_params.get("ordering", "name").strip()
        if ordering not in {"name", "-name", "price", "-price"}:
            raise ValidationError({"ordering": "Use name, -name, price, or -price."})
        offers = self.request.query_params.get("offers", "").strip()
        offers_only = self._boolean_parameter("offers", offers) if offers else False
        if offers_only or minimum is not None or maximum is not None or "price" in ordering:
            # The same quote function drives sale filtering and price ordering;
            # SQL batch prices alone would sort/filter undiscounted amounts.
            if offers_only:
                queryset = queryset.filter(
                    pk__in=AutomaticPromotion.objects.filter(
                        branch=branch,
                        channel=channel,
                        enabled=True,
                        starts_at__lte=self.quote_time,
                        ends_at__gt=self.quote_time,
                    ).values("medicine_id")
                )
            candidates = list(
                queryset.select_related(None)
                .prefetch_related(None)
                .only("id", "sku", "status", "list_price")
            )
            prime_catalogue_quotes(candidates, branch, channel, self.quote_time)
            scope_key = (str(branch.pk) if branch else None, channel)
            quotes = {}
            for medicine in candidates:
                quote = medicine._price_quote_cache[scope_key]
                value = (
                    Decimal(quote["selling_price"]) if quote["selling_price"] is not None else None
                )
                if offers_only and not quote["eligible"]:
                    continue
                if minimum is not None and (value is None or value < minimum):
                    continue
                if maximum is not None and (value is None or value > maximum):
                    continue
                quotes[medicine.pk] = value
            queryset = queryset.filter(pk__in=quotes)
            if "price" in ordering:
                # Null/unavailable prices sort after priced rows in either direction.
                ordered_ids = sorted(
                    quotes,
                    key=lambda pk: (
                        quotes[pk] is None,
                        -(quotes[pk] or 0) if ordering.startswith("-") else (quotes[pk] or 0),
                        str(pk),
                    ),
                )
                return queryset.order_by(
                    Case(
                        *[When(pk=pk, then=rank) for rank, pk in enumerate(ordered_ids)],
                        default=len(ordered_ids),
                        output_field=IntegerField(),
                    )
                )
        brand = self.identity_field("brand_name")
        if curated_only and "ordering" not in self.request.query_params:
            return queryset.order_by(
                Case(
                    *[When(sku=sku, then=rank) for rank, sku in enumerate(CURATED_SKUS)],
                    default=len(CURATED_SKUS),
                    output_field=IntegerField(),
                ),
                "sku",
            )
        return queryset.order_by("-" + brand if ordering.startswith("-") else brand, "id")

    def _boolean_parameter(self, name, value):
        normalized = value.lower()
        if normalized not in {"true", "false"}:
            raise ValidationError({name: "Use true or false."})
        return normalized == "true"

    def _decimal_parameter(self, name):
        value = self.request.query_params.get(name, "").strip()
        if not value:
            return None
        try:
            parsed = Decimal(value)
        except InvalidOperation as exc:
            raise ValidationError({name: "Enter a valid non-negative price."}) from exc
        if not parsed.is_finite() or parsed < 0:
            raise ValidationError({name: "Enter a valid non-negative price."})
        return parsed


class StaffMedicineViewSet(MedicineViewSet, viewsets.ModelViewSet):
    permission_classes = (IsOperationsStaff,)
    serializer_class = StaffMedicineSerializer
    filter_backends = (filters.SearchFilter, filters.OrderingFilter)
    search_fields = ("brand_name", "brand_name_dari", "generic_name", "sku", "barcode")
    ordering_fields = ("brand_name", "sku", "created_at", "updated_at")
    ordering = ("brand_name",)
    http_method_names = ("get", "post", "patch", "put", "head", "options")
    queryset = (
        Medicine.objects.select_related(
            "manufacturer", "category", "dosage_form", "current_dispensing_review"
        )
        .prefetch_related("images", "batches__branch")
        .all()
    )

    @extend_schema(methods=["GET"], responses=DispensingReviewSummarySerializer)
    @extend_schema(
        methods=["POST"],
        request=DispensingReviewInputSerializer,
        responses=DispensingReviewSummarySerializer,
    )
    @action(detail=True, methods=("get", "post"), url_path="dispensing-review")
    def dispensing_review(self, request, pk=None):
        from .dispensing import dispensing_status
        from .dispensing_review import (
            classify_workbook_pack,
            require_pharmacist,
            review_eligible,
            review_token,
        )

        require_pharmacist(request.user)
        medicine = self.get_object()
        if request.method == "POST":
            form = DispensingReviewInputSerializer(data=request.data)
            form.is_valid(raise_exception=True)
            medicine = classify_workbook_pack(
                actor=request.user,
                medicine_id=medicine.pk,
                classification=form.validated_data["classification"],
                evidence=form.validated_data["evidence"],
                token=form.validated_data["review_token"],
            )
        return Response(
            {
                "medicine_id": str(medicine.pk),
                "sku": medicine.sku,
                "review_eligible": review_eligible(medicine),
                "brand_name": medicine.brand_name,
                "generic_name": medicine.generic_name,
                "strength": medicine.strength,
                "pack_size": medicine.pack_size,
                "dosage_form": medicine.dosage_form.name,
                "manufacturer": medicine.manufacturer.name if medicine.manufacturer else "",
                "dispensing_status": dispensing_status(medicine),
                "review_token": review_token(medicine),
                "review_id": str(medicine.current_dispensing_review_id)
                if medicine.current_dispensing_review_id
                else None,
            }
        )

    def get_queryset(self):
        queryset = self.queryset
        status = self.request.query_params.get("status", "").strip()
        prescription_required = self.request.query_params.get("prescription_required", "").strip()
        if status:
            queryset = queryset.filter(status=status)
        if prescription_required:
            queryset = queryset.filter(
                prescription_required=self._boolean_parameter(
                    "prescription_required", prescription_required
                )
            )
        search = self.request.query_params.get("search", "").strip()
        if search:
            queryset = queryset.filter(
                Q(brand_name__icontains=search)
                | Q(brand_name_dari__icontains=search)
                | Q(generic_name__icontains=search)
                | Q(sku__icontains=search)
                | Q(barcode__icontains=search)
            )
        ordering = self.request.query_params.get("ordering", "brand_name").strip()
        allowed = {
            "brand_name",
            "-brand_name",
            "sku",
            "-sku",
            "created_at",
            "-created_at",
            "updated_at",
            "-updated_at",
        }
        if ordering not in allowed:
            raise ValidationError({"ordering": "Select a supported medicine ordering."})
        return queryset.order_by(ordering, "id")


class MedicineImportViewSet(viewsets.GenericViewSet):
    permission_classes = (IsCatalogueAdministrator,)
    parser_classes = (MultiPartParser, FormParser, JSONParser)
    serializer_class = MedicineImportJobSerializer
    queryset = MedicineImportJob.objects.select_related("uploaded_by")
    http_method_names = ("post", "get", "head", "options")

    def get_queryset(self):
        return super().get_queryset().filter(uploaded_by=self.request.user)

    @action(detail=False, methods=("get",), url_path="template")
    def template(self, request):
        response = HttpResponse(
            import_template_bytes(),
            content_type="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
        )
        response["Content-Disposition"] = 'attachment; filename="darmalton-import-template.xlsx"'
        response["X-Content-Type-Options"] = "nosniff"
        return response

    @action(detail=False, methods=("post",), url_path="preview")
    def preview(self, request):
        upload = request.FILES.get("file")
        if upload is None:
            raise ValidationError({"file": "Choose an XLSX or CSV file."})
        job = build_import_preview(
            upload=upload,
            mode=str(request.data.get("mode", "")).strip(),
            actor=request.user,
        )
        return Response(self.get_serializer(job).data, status=201)

    @action(detail=True, methods=("post",), url_path="confirm")
    def confirm(self, request, pk=None):
        job = confirm_import(job=self.get_object(), actor=request.user)
        return Response(self.get_serializer(job).data)


class MedicineImageViewSet(viewsets.ModelViewSet):
    serializer_class = MedicineImageSerializer
    parser_classes = (MultiPartParser, FormParser)
    permission_classes = (CanManageMedicineImages,)
    queryset = MedicineImage.objects.select_related(
        "medicine__manufacturer", "medicine__dosage_form"
    )
    pagination_class = None

    def get_permissions(self):
        if self.action == "content":
            return [permissions.AllowAny()]
        return super().get_permissions()

    def _legacy_upload(self, medicine_id):
        if hasattr(Medicine.objects.select_for_update().get(pk=medicine_id), "pharmacy_product"):
            raise PermissionDenied("Confirm the exact photograph in the pharmacy workflow.")

    @transaction.atomic
    def perform_create(self, serializer):
        self._legacy_upload(serializer.validated_data["medicine"].pk)
        serializer.save()

    @transaction.atomic
    def perform_update(self, serializer):
        self._legacy_upload(serializer.instance.medicine_id)
        if "medicine" in serializer.validated_data:
            self._legacy_upload(serializer.validated_data["medicine"].pk)
        serializer.save()

    @action(detail=True, methods=("get",), url_path="content")
    def content(self, request, pk=None):
        instance = self.get_object()
        published = instance.medicine.status == Medicine.Status.ACTIVE
        if not published:
            from .working_catalogue import access

            try:
                access(request.user)
            except PermissionDenied as exc:
                raise Http404 from exc
        cache = (
            "public, max-age=3600, stale-while-revalidate=86400"
            if published
            else "private, no-store"
        )
        variant = request.query_params.get("size")
        if variant is not None:
            if variant not in SIZES:
                raise ValidationError({"size": "Choose thumbnail or detail."})
            source = local_pack_source(instance.medicine)
            revision = request.query_params.get("v")
            if revision and (not source or revision != source[1]):
                source = demo_illustration_source(instance.medicine)
            if revision and (not source or revision != source[1]):
                raise Http404
            selected_id = (instance.medicine.source_inventory or {}).get("verified_retail_image_id")
            if source and (str(instance.pk) == selected_id if selected_id else instance.is_primary):
                path = derivative_path(source[1], variant)
                if path.is_file():
                    etag = f'"{source[1]}-v4-{variant}"'
                    if request.headers.get("If-None-Match") == etag:
                        response = HttpResponseNotModified()
                    else:
                        response = FileResponse(path.open("rb"), content_type="image/webp")
                    response["Cache-Control"] = cache
                    response["ETag"] = etag
                    response["X-Content-Type-Options"] = "nosniff"
                    return response
            if revision:
                raise Http404
        if not instance.image or not instance.image.storage.exists(instance.image.name):
            fallback = settings.BASE_DIR / "static" / "medicine-fallback.svg"
            response = FileResponse(
                fallback.open("rb"),
                content_type="image/svg+xml",
            )
            response["Cache-Control"] = "public, max-age=300"
            response["X-Content-Type-Options"] = "nosniff"
            return response

        storage = instance.image.storage
        size = storage.size(instance.image.name)
        etag = hashlib.sha256(
            f"{instance.pk}:{instance.updated_at.timestamp()}:{size}".encode()
        ).hexdigest()
        if request.headers.get("If-None-Match", "").strip('"') == etag:
            return HttpResponseNotModified()

        content_type = mimetypes.guess_type(instance.image.name)[0] or "application/octet-stream"
        response = FileResponse(storage.open(instance.image.name, "rb"), content_type=content_type)
        response["Cache-Control"] = cache
        response["ETag"] = f'"{etag}"'
        response["X-Content-Type-Options"] = "nosniff"
        return response

    @transaction.atomic
    def perform_destroy(self, instance):
        self._legacy_upload(instance.medicine_id)
        medicine = instance.medicine
        was_primary = instance.is_primary
        image = instance.image
        super().perform_destroy(instance)
        if image:
            image.storage.delete(image.name)
        if was_primary:
            replacement = medicine.images.order_by("created_at").first()
            if replacement:
                replacement.is_primary = True
                replacement.save(update_fields=("is_primary", "updated_at"))
