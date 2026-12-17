from rest_framework.routers import DefaultRouter

from .delivery_views import DeliveryViewSet
from .pharmacy_views import PharmacyProducts, PharmacyReferences
from .views import (
    InventoryBatchOperationsViewSet,
    InventoryTransactionViewSet,
    PharmacyBranchOperationsViewSet,
    PurchaseOrderViewSet,
    ReturnRequestViewSet,
    StaffReturnRequestViewSet,
    StorageLocationViewSet,
    SupplierViewSet,
    WarehouseViewSet,
)

router = DefaultRouter()
router.register("staff/pharmacy/products", PharmacyProducts, basename="pharmacy-product")
router.register("staff/pharmacy/references", PharmacyReferences, basename="pharmacy-reference")
router.register("operations/deliveries", DeliveryViewSet, basename="delivery")
router.register(
    "operations/branches",
    PharmacyBranchOperationsViewSet,
    basename="operations-branch",
)
router.register("operations/suppliers", SupplierViewSet, basename="supplier")
router.register(
    "operations/purchase-orders",
    PurchaseOrderViewSet,
    basename="purchase-order",
)
router.register("operations/warehouses", WarehouseViewSet, basename="warehouse")
router.register(
    "operations/storage-locations",
    StorageLocationViewSet,
    basename="storage-location",
)
router.register(
    "operations/inventory-batches",
    InventoryBatchOperationsViewSet,
    basename="operations-inventory-batch",
)
router.register(
    "operations/inventory-transactions",
    InventoryTransactionViewSet,
    basename="inventory-transaction",
)
router.register("returns", ReturnRequestViewSet, basename="return-request")
router.register(
    "operations/returns",
    StaffReturnRequestViewSet,
    basename="operations-return-request",
)

urlpatterns = router.urls
