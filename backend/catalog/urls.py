from django.urls import path
from rest_framework.routers import DefaultRouter

from .safety_views import PackReadinessView, RecallViewSet
from .views import (
    CategoryViewSet,
    DosageFormViewSet,
    ManufacturerViewSet,
    MedicineImageViewSet,
    MedicineImportViewSet,
    MedicineViewSet,
    StaffCategoryViewSet,
    StaffManufacturerViewSet,
    StaffMedicineViewSet,
)
from .working_views import CatalogueEntry, WorkingCatalogue

router = DefaultRouter()
router.register("categories", CategoryViewSet, basename="category")
router.register("manufacturers", ManufacturerViewSet, basename="manufacturer")
router.register("dosage-forms", DosageFormViewSet, basename="dosage-form")
router.register("medicines", MedicineViewSet, basename="medicine")
router.register("medicine-images", MedicineImageViewSet, basename="medicine-image")
router.register("staff/medicines", StaffMedicineViewSet, basename="staff-medicine")
router.register("staff/medicine-imports", MedicineImportViewSet, basename="staff-medicine-import")
router.register("staff/categories", StaffCategoryViewSet, basename="staff-category")
router.register("staff/manufacturers", StaffManufacturerViewSet, basename="staff-manufacturer")

router.register("staff/recalls", RecallViewSet, basename="staff-recall")

urlpatterns = [
    path("staff/catalogue/", WorkingCatalogue.as_view(), name="catalogue-work"),
    path("staff/catalogue/<uuid:key>/", CatalogueEntry.as_view(), name="catalogue-entry"),
    path(
        "staff/branches/<uuid:branch_id>/pack-readiness/",
        PackReadinessView.as_view(),
        name="pack-readiness",
    ),
    *router.urls,
]
