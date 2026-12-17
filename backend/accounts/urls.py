from django.urls import include, path
from rest_framework.routers import DefaultRouter

from . import email_views, workforce_views
from .avatar import MyAvatarView
from .mfa_view import StaffEnrollmentView
from .retention_views import RetentionView
from .views import (
    ChangePasswordView,
    CustomerMedicalProfileView,
    DeactivateAccountView,
    GoogleLoginView,
    GoogleSignInChallengeView,
    LoginView,
    MeView,
    RefreshView,
    RegisterView,
    StaffCustomerListView,
    StaffUserViewSet,
)

router = DefaultRouter()
router.register("staff/users", StaffUserViewSet, basename="staff-user")

urlpatterns = [
    path("email/request/", email_views.RequestEmailActionView.as_view(), name="email-request"),
    path("email/confirm/", email_views.ConfirmEmailActionView.as_view(), name="email-confirm"),
    path("me/change-email/", email_views.ChangeEmailView.as_view(), name="change-email"),
    path(
        "me/request-deletion/", email_views.DeletionRequestView.as_view(), name="request-deletion"
    ),
    path("logout/", email_views.LogoutView.as_view(), name="customer-logout"),
    path("staff/retention/", RetentionView.as_view(), name="retention-review"),
    path("staff/enroll/", StaffEnrollmentView.as_view(), name="staff-enroll"),
    path("staff/activate/", workforce_views.StaffSetup.as_view(), name="staff-activate"),
    path("staff/access/", workforce_views.StaffAccess.as_view(), name="staff-access"),
    path("register/", RegisterView.as_view(), name="register"),
    path("login/", LoginView.as_view(), name="login"),
    path("google/", GoogleLoginView.as_view(), name="google-login"),
    path("google/challenge/", GoogleSignInChallengeView.as_view(), name="google-sign-in-challenge"),
    path("refresh/", RefreshView.as_view(), name="token-refresh"),
    path("me/", MeView.as_view(), name="me"),
    path("me/avatar/", MyAvatarView.as_view(), name="my-avatar"),
    path("me/change-password/", ChangePasswordView.as_view(), name="change-password"),
    path("me/deactivate/", DeactivateAccountView.as_view(), name="deactivate-account"),
    path("staff/customers/", StaffCustomerListView.as_view(), name="staff-customers"),
    path(
        "me/medical-profile/",
        CustomerMedicalProfileView.as_view(),
        name="medical-profile",
    ),
    path("", include(router.urls)),
]
