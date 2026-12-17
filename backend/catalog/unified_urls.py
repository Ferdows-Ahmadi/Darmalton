import json

from django.http import HttpResponse
from django.urls import path
from drf_spectacular.utils import extend_schema, extend_schema_view
from rest_framework.exceptions import NotFound, ValidationError
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from .models import CataloguePicture, MedicineImage
from .unified import choices, filtered, get_row, uuid_value
from .unified_workbook import export, upload
from .unified_write import submit
from .working_catalogue import access, plain_photo


@extend_schema(tags=["Staff products"], request=dict, responses=dict)
class Products(APIView):
    permission_classes = [IsAuthenticated]

    def finalize_response(self, *args, **kwargs):
        response = super().finalize_response(*args, **kwargs)
        response["Cache-Control"] = "private, no-store"
        response["X-Content-Type-Options"] = "nosniff"
        return response

    def get(self, request, key=None):
        actor = request.user
        options = request.query_params
        if key:
            return Response(get_row(actor, key, options.get("branch")))
        if ref := options.get("photo"):
            access(actor)
            if ref.startswith("live:"):
                pic = MedicineImage.objects.filter(pk=uuid_value(ref[5:], "photo")).first()
                if not pic or not pic.image or not pic.image.storage.exists(pic.image.name):
                    raise NotFound()
                with pic.image.open("rb") as stream:
                    return HttpResponse(plain_photo(stream), content_type="image/webp")
            pic = CataloguePicture.objects.filter(reference=ref).first()
            if not pic:
                raise NotFound()
            return HttpResponse(pic.photo, content_type=pic.mime_type)
        if options.get("export") == "xlsx":
            return export(actor, options)
        if options.get("choices"):
            return Response(choices(actor))
        data = filtered(actor, options)
        try:
            page = max(1, int(options.get("page", "1")))
            limit = max(1, min(100, int(options.get("limit", "25"))))
        except ValueError as exc:
            raise ValidationError({"page": "Choose a page."}) from exc
        return Response({"count": len(data), "results": data[(page - 1) * limit : page * limit]})

    def post(self, request, key=None):
        if not key and request.data.get("action") == "excel":
            return Response(
                upload(request.user, request.FILES.get("file"), request.data.get("digest"))
            )
        payload = request.data
        if "payload" in request.data:
            try:
                payload = json.loads(request.data["payload"])
            except (TypeError, ValueError) as exc:
                raise ValidationError("Check product fields.") from exc
        pk = submit(request.user, key, payload, request.FILES.getlist("photo"))
        return Response({"id": pk})


@extend_schema_view(
    get=extend_schema(operation_id="unified_product_details"),
    post=extend_schema(operation_id="unified_product_change"),
)
class Product(Products):
    """One medicine, merchandise item or incomplete supplier entry."""


urlpatterns = [
    path("", Products.as_view(), name="unified-products"),
    path("<uuid:key>/", Product.as_view(), name="unified-product"),
]
