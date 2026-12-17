from drf_spectacular.utils import extend_schema
from rest_framework import generics, serializers
from rest_framework.response import Response

from .retention import review_document


class RetentionInput(serializers.Serializer):
    kind = serializers.ChoiceField(choices=("prescription", "message"))
    resource_id = serializers.UUIDField()
    action = serializers.ChoiceField(choices=("hold", "release", "approve", "remove"))


class RetentionReceipt(serializers.Serializer):
    held = serializers.BooleanField()
    approved_at = serializers.DateTimeField(allow_null=True)
    removed_at = serializers.DateTimeField(allow_null=True)


class RetentionView(generics.GenericAPIView):
    serializer_class = RetentionInput

    @extend_schema(responses=RetentionReceipt)
    def post(self, request):
        form = self.get_serializer(data=request.data)
        form.is_valid(raise_exception=True)
        result = review_document(actor=request.user, **form.validated_data)
        response = Response(RetentionReceipt(result).data)
        response["Cache-Control"] = "private, no-store"
        return response
