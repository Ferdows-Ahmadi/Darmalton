from django.urls import include, path
from rest_framework.routers import DefaultRouter

from .push_views import PushRegistrationView, PushUnregistrationView
from .views import NotificationViewSet, PrescriptionViewSet, StaffPrescriptionViewSet

router = DefaultRouter()
router.register("prescriptions", PrescriptionViewSet, basename="prescription")
router.register(
    "staff/prescriptions",
    StaffPrescriptionViewSet,
    basename="staff-prescription",
)
router.register("notifications", NotificationViewSet, basename="notification")

urlpatterns = [
    path("push/registration/", PushRegistrationView.as_view(), name="push-registration"),
    path("push/unregister/", PushUnregistrationView.as_view(), name="push-unregister"),
    path("", include(router.urls)),
]
