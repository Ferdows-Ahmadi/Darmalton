from drf_spectacular.contrib.rest_framework_simplejwt import SimpleJWTScheme


class StaffBoundJWTScheme(SimpleJWTScheme):
    target_class = "accounts.mfa.StaffBoundJWTAuthentication"
