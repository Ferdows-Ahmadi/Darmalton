"""Temporary product photography for the isolated Stitch review catalogue."""

import json
from functools import lru_cache

from django.conf import settings
from django.http import FileResponse, Http404
from django.urls import reverse
from django.views.decorators.http import require_safe

IMAGE_KIND = "temporary AI-generated review photograph"


@lru_cache
def photo_manifest(root):
    try:
        with (root / "manifest.json").open(encoding="utf8") as manifest:
            return json.load(manifest)
    except FileNotFoundError:
        return {}


def review_photo_entry(medicine):
    root = getattr(settings, "REVIEW_PRODUCT_PHOTO_ROOT", None)
    if root is None or settings.PRODUCTION:
        return {}
    entry = photo_manifest(root).get(medicine.sku)
    if not entry or entry["identity"] != [
        medicine.brand_name,
        medicine.generic_name,
        medicine.strength,
        medicine.pack_size,
    ]:
        return None
    return entry


def photo_fields(medicine, retail, image_url, request):
    entry = review_photo_entry(medicine)
    if not entry:
        return {}
    root = settings.REVIEW_PRODUCT_PHOTO_ROOT

    # Existing verified derivatives are already available through the normal route.
    existing = retail.get("image_url") or ""
    kind = retail["image_kind"]
    if "?size=detail" in existing and "illustration" not in kind.lower():
        return {}
    existing_photo = None
    for photo in medicine.images.all():
        field = photo.image
        if field and field.storage.exists(field.name):
            url = image_url(photo)
            if existing == url and kind != "fallback":
                return {}
            if existing_photo is None and field.name.startswith("medicines/"):
                # Staff can replace a temporary photo through the normal catalog upload.
                existing_photo = url
    if existing_photo is not None:
        return _fields("catalogue upload", existing_photo)

    revision = entry["sha256"]
    if not (root / f"{revision}.webp").is_file():
        return {}
    url = reverse("review-product-photo", kwargs={"revision": revision})
    if request is not None:
        url = request.build_absolute_uri(url)
    return _fields(IMAGE_KIND, url)


def _fields(kind, url):
    return {
        "image_kind": kind,
        "image_url": url,
        "thumbnail_url": url,
        "detail_image_url": url,
    }


@require_safe
def product_photo(request, revision):
    root = getattr(settings, "REVIEW_PRODUCT_PHOTO_ROOT", None)
    if root is None or settings.PRODUCTION:
        raise Http404
    try:
        stream = (root / f"{revision}.webp").open("rb")
    except FileNotFoundError as error:
        raise Http404 from error
    response = FileResponse(stream, content_type="image/webp")
    response["Cache-Control"] = "public, max-age=31536000, immutable"
    response["X-Content-Type-Options"] = "nosniff"
    return response
