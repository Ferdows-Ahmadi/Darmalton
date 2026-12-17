from drf_spectacular.utils import extend_schema
from rest_framework import generics, permissions, serializers
from rest_framework.response import Response

from .mfa import enroll
from .throttles import IdentityThrottle


class EnrollmentInput(serializers.Serializer):
    email = serializers.EmailField(max_length=254)
    password = serializers.CharField(trim_whitespace=False, max_length=1024, write_only=True)
    ticket = serializers.CharField(max_length=128, write_only=True)
    code = serializers.RegexField(r"^[0-9]{6}$", required=False)


class EnrollmentResult(serializers.Serializer):
    secret = serializers.CharField(required=False)
    recovery_codes = serializers.ListField(child=serializers.CharField(), required=False)


class StaffEnrollmentView(generics.GenericAPIView):
    authentication_classes = ()
    permission_classes = (permissions.AllowAny,)
    security_scope = "mfa_enroll"
    throttle_classes = (IdentityThrottle,)
    serializer_class = EnrollmentInput

    @extend_schema(responses=EnrollmentResult)
    def post(self, request):
        data = self.get_serializer(data=request.data)
        data.is_valid(raise_exception=True)
        result = Response(enroll(request=request, **data.validated_data))
        result["Cache-Control"] = "private, no-store"
        return result
