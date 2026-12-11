from django.urls import path
from rest_framework.routers import SimpleRouter

from .views import CustomerThreads, StaffThreads, SupportChannels

router = SimpleRouter()
router.register("support/conversations", CustomerThreads, basename="support-conversation")
router.register("staff/support/conversations", StaffThreads, basename="staff-support-conversation")
urlpatterns = [path("support/channels/", SupportChannels.as_view()), *router.urls]
