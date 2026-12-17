import logging
import uuid
from io import BytesIO

from cryptography.fernet import InvalidToken
from django.core.exceptions import ImproperlyConfigured
from django.core.files.base import ContentFile
from django.db import transaction
from django.http import FileResponse, Http404
from drf_spectacular.utils import OpenApiTypes, extend_schema, inline_serializer
from PIL import Image, ImageOps, UnidentifiedImageError
from rest_framework import serializers
from rest_framework.parsers import MultiPartParser
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from accounts.throttles import UploadThrottle
from prescriptions.scanning import DocumentUnavailable, scan_private_upload

from .models import User
from .serializers import UserSerializer

logger = logging.getLogger(__name__)


def normalized_avatar(upload):
    if not upload or upload.size > 8 * 1024 * 1024:
        raise serializers.ValidationError({"image": "Choose an image up to 8 MB."})
    scan_private_upload(upload)
    try:
        with Image.open(upload) as photo:
            if photo.format not in {"JPEG", "PNG", "WEBP"}:
                raise ValueError("Unsupported image format")
            if photo.width * photo.height > 32_000_000 or getattr(photo, "is_animated", False):
                raise ValueError("Unsupported image dimensions or frame count")
            output = BytesIO()
            clean = ImageOps.exif_transpose(photo).convert("RGB")
            clean.thumbnail((512, 512), Image.Resampling.LANCZOS)
            # Copy pixels so EXIF, location and color metadata cannot survive the upload.
            pixels = Image.new("RGB", clean.size)
            pixels.paste(clean)
            pixels.save(output, format="JPEG", quality=87)
    except (UnidentifiedImageError, Image.DecompressionBombError, OSError, ValueError) as error:
        raise serializers.ValidationError(
            {"image": "Choose a valid JPEG, PNG or WebP photo."}
        ) from error
    return ContentFile(output.getvalue(), name=f"{uuid.uuid4().hex}.jpg")


def remove_photo(storage, name):
    if name:
        try:
            storage.delete(name)
        except OSError:
            logger.error("Could not remove a replaced profile photo")


class MyAvatarView(APIView):
    permission_classes = [IsAuthenticated]
    throttle_classes = (UploadThrottle,)
    parser_classes = [MultiPartParser]

    @extend_schema(responses={(200, "image/jpeg"): OpenApiTypes.BINARY})
    def get(self, request):
        avatar = request.user.avatar
        if not avatar:
            raise Http404
        try:
            photo = avatar.storage.open(avatar.name, "rb")
        except FileNotFoundError as error:
            raise Http404 from error
        except (InvalidToken, ImproperlyConfigured, OSError):
            raise DocumentUnavailable() from None
        response = FileResponse(photo, content_type="image/jpeg")
        response["Cache-Control"] = "private, no-store"
        response["X-Content-Type-Options"] = "nosniff"
        return response

    @extend_schema(
        request=inline_serializer(
            name="MyAvatarUpload", fields={"image": serializers.ImageField()}
        ),
        responses=UserSerializer,
    )
    def post(self, request):
        return self._replace(request.user.pk, normalized_avatar(request.FILES.get("image")))

    @extend_schema(responses=UserSerializer)
    def delete(self, request):
        return self._replace(request.user.pk, None)

    def _replace(self, owner, image):
        new_name = None
        try:
            with transaction.atomic():
                user = User.objects.select_for_update().get(pk=owner)
                storage, old_name = user.avatar.storage, user.avatar.name
                if image is None:
                    user.avatar = ""
                else:
                    user.avatar.save(image.name, image, save=False)
                    new_name = user.avatar.name
                user.save(update_fields=("avatar", "updated_at"))
                if old_name:
                    transaction.on_commit(lambda: remove_photo(storage, old_name))
        except Exception:
            if new_name:
                remove_photo(storage, new_name)
            raise
        return Response(UserSerializer(user).data)
