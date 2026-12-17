from django import forms
from django.conf import settings
from django.contrib.admin.forms import AdminAuthenticationForm
from django.contrib.auth import logout
from django.http import HttpResponseNotFound
from rest_framework.exceptions import PermissionDenied

from pharmacy.security_copy import security_message

from .mfa import StaffFactorUnavailable, verify_staff
from .security_models import StaffFactor
from .throttles import client_address, consume


class StaffAdminForm(AdminAuthenticationForm):
    mfa_code = forms.CharField(
        label="Authenticator or recovery code",
        max_length=64,
        widget=forms.PasswordInput(attrs={"autocomplete": "one-time-code"}),
    )

    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        self.fields["mfa_code"].label = security_message("staff_factor_label", self.request)

    def confirm_login_allowed(self, user):
        super().confirm_login_allowed(user)
        try:
            version = verify_staff(user, self.cleaned_data.get("mfa_code"))
        except (PermissionDenied, StaffFactorUnavailable) as exc:
            raise forms.ValidationError(
                security_message("staff_factor_failed", self.request)
            ) from exc
        self.request.session["staff_factor"] = version


class AdminBoundaryMiddleware:
    def __init__(self, get_response):
        self.get_response = get_response

    def __call__(self, request):
        if request.path_info.startswith("/admin/") and settings.PRODUCTION:
            addr = client_address(request)
            if addr is None or not any(addr in network for network in settings.ADMIN_NETWORKS):
                return HttpResponseNotFound()
            if request.path_info == "/admin/login/" and request.method == "POST":
                from django.http import HttpResponse
                from rest_framework.exceptions import Throttled

                try:
                    consume("admin-login:network", str(addr), 30, 300)
                    username = request.POST.get("username", "").strip().casefold()
                    if username:
                        consume("admin-login:identity", username[:254], 12, 300)
                except Throttled as exc:
                    return HttpResponse(status=429, headers={"Retry-After": str(exc.wait)})
            if request.user.is_authenticated:
                version = (
                    StaffFactor.objects.filter(user=request.user, confirmed=True)
                    .values_list("version", flat=True)
                    .first()
                )
                if not version or str(version) != request.session.get("staff_factor"):
                    logout(request)
        return self.get_response(request)
