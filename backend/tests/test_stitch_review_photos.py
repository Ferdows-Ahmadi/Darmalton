import hashlib
import json
from contextlib import closing
from io import BytesIO
from pathlib import Path
from tempfile import TemporaryDirectory
from types import SimpleNamespace
from unittest.mock import Mock

from django.http import Http404
from django.test import RequestFactory, TestCase
from django.urls import Resolver404, resolve
from PIL import Image

from catalog.review_photos import IMAGE_KIND, photo_fields, photo_manifest


class ReviewProductPhotoTests(TestCase):
    def setUp(self):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.addCleanup(photo_manifest.cache_clear)
        root = Path(temp.name)
        buffer = BytesIO()
        Image.new("RGB", (128, 128), "white").save(buffer, format="WEBP")
        self.content = buffer.getvalue()
        revision = hashlib.sha256(self.content).hexdigest()
        (root / f"{revision}.webp").write_bytes(self.content)
        (root / "manifest.json").write_text(
            json.dumps(
                {
                    "PACK": {
                        "identity": ["Pack", "Ingredient", "5 mg", "10 tablets"],
                        "sha256": revision,
                    }
                }
            ),
            encoding="utf8",
        )
        self.settings_override = dict(
            REVIEW_PRODUCT_PHOTO_ROOT=root, ROOT_URLCONF="pharmacy.emulator_urls"
        )
        self.path = f"/review-product-photos/{revision}.webp"
        self.request = RequestFactory().get("/", HTTP_HOST="testserver")
        self.medicine = SimpleNamespace(
            sku="PACK",
            brand_name="Pack",
            generic_name="Ingredient",
            strength="5 mg",
            pack_size="10 tablets",
            images=Mock(),
        )
        self.medicine.images.all.return_value = []
        self.retail = {"image_kind": "fallback", "image_url": None, "curated": False}

    def fields(self, retail=None):
        return photo_fields(
            self.medicine,
            self.retail if retail is None else retail,
            lambda photo: "/existing-photo",
            self.request,
        )

    def test_only_review_settings_project_and_serve_the_asset(self):
        self.assertEqual(self.fields(), {})
        with self.assertRaises(Resolver404):
            resolve(self.path)
        with self.settings(**self.settings_override):
            fields = self.fields()
            self.assertEqual(fields["image_kind"], IMAGE_KIND)
            self.assertEqual(fields["image_url"], "http://testserver" + self.path)
            self.assertEqual(fields["thumbnail_url"], fields["detail_image_url"])
            self.assertNotIn("curated", fields)
            route = resolve(self.path)
            with closing(route.func(self.request, **route.kwargs)) as response:
                self.assertEqual(response.status_code, 200)
                self.assertEqual(response["Content-Type"], "image/webp")
                self.assertEqual(b"".join(response.streaming_content), self.content)
            with self.assertRaises(Resolver404):
                resolve("/review-product-photos/missing.webp")
            post = RequestFactory().post(self.path)
            self.assertEqual(route.func(post, **route.kwargs).status_code, 405)
            with self.settings(PRODUCTION=True):
                self.assertEqual(self.fields(), {})
                with self.assertRaises(Http404):
                    route.func(self.request, **route.kwargs)

    def test_verified_derivative_or_staff_upload_takes_precedence(self):
        with self.settings(**self.settings_override):
            self.assertEqual(
                self.fields(
                    {"image_kind": "Manufacturer pack photograph", "image_url": "/pack?size=detail"}
                ),
                {},
            )
            storage = Mock()
            storage.exists.return_value = True
            self.medicine.images.all.return_value = [
                SimpleNamespace(
                    image=SimpleNamespace(name="medicines/2026/12/upload.webp", storage=storage)
                )
            ]
            fields = self.fields()
            self.assertEqual(fields["image_kind"], "catalogue upload")
            self.assertEqual(fields["image_url"], "/existing-photo")

    def test_changed_pack_does_not_inherit_a_temporary_photo(self):
        with self.settings(**self.settings_override):
            self.medicine.pack_size = "12 tablets"
            self.assertEqual(self.fields(), {})
