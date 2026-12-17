from io import BytesIO
from pathlib import Path

from django.conf import settings
from django.core.exceptions import ValidationError
from django.core.files.uploadedfile import SimpleUploadedFile
from PIL import Image, ImageOps, UnidentifiedImageError
from pypdf import PdfReader
from pypdf.generic import ArrayObject, DictionaryObject, IndirectObject

from .scanning import scan_private_upload

ALLOWED_TYPES = {
    ".jpg": "image/jpeg",
    ".jpeg": "image/jpeg",
    ".png": "image/png",
    ".pdf": "application/pdf",
}


def validate_prescription_document(upload):
    extension = Path(upload.name).suffix.lower()
    expected_type = ALLOWED_TYPES.get(extension)
    if not expected_type:
        raise ValidationError("فقط فایل‌های JPG، PNG یا PDF پذیرفته می‌شود.")
    if upload.size > settings.PRESCRIPTION_MAX_UPLOAD_BYTES:
        raise ValidationError("حجم نسخه نباید بیشتر از ۱۰ مگابایت باشد.")
    if upload.size == 0:
        raise ValidationError("فایل نسخه خالی است.")

    declared_type = (getattr(upload, "content_type", "") or "").lower()
    if declared_type != expected_type or upload.content_type != expected_type:
        raise ValidationError("نوع فایل با پسوند نسخه مطابقت ندارد.")

    scan_private_upload(upload)
    upload.seek(0)
    header = upload.read(16)
    upload.seek(max(upload.size - 2048, 0))
    trailer = upload.read(2048)
    upload.seek(0)
    try:
        if expected_type == "image/jpeg":
            if not header.startswith(b"\xff\xd8\xff"):
                raise ValidationError("فایل JPEG معتبر نیست.")
            _verify_image(upload)
        elif expected_type == "image/png":
            if not header.startswith(b"\x89PNG\r\n\x1a\n"):
                raise ValidationError("فایل PNG معتبر نیست.")
            _verify_image(upload)
        elif not header.startswith(b"%PDF-") or b"%%EOF" not in trailer:
            raise ValidationError("فایل PDF معتبر نیست.")
        else:
            _verify_pdf(upload)
    except (UnidentifiedImageError, OSError, SyntaxError, Image.DecompressionBombError) as exc:
        raise ValidationError("تصویر نسخه قابل خواندن نیست.") from exc
    finally:
        upload.seek(0)


def _verify_image(upload):
    with Image.open(upload) as image:
        if image.width * image.height > 24_000_000 or getattr(image, "is_animated", False):
            raise ValidationError("Choose a smaller, still image.", code="unsupported_dimensions")
        image.verify()


def _verify_pdf(upload):
    # Parse referenced objects rather than matching raw text in compressed streams.
    try:
        reader = PdfReader(upload, strict=True)
        if reader.is_encrypted or not 1 <= len(reader.pages) <= 40:
            raise ValueError
        stack = [reader.trailer]
        seen = set()
        forbidden = {
            "/AA",
            "/OpenAction",
            "/JS",
            "/JavaScript",
            "/Launch",
            "/EmbeddedFiles",
            "/EmbeddedFile",
            "/RichMedia",
            "/XFA",
            "/AcroForm",
            "/A",
            "/EF",
        }
        while stack:
            obj = stack.pop()
            if isinstance(obj, IndirectObject):
                key = (obj.idnum, obj.generation)
                if key in seen:
                    continue
                seen.add(key)
                if len(seen) > 8000:
                    raise ValueError
                obj = obj.get_object()
            if isinstance(obj, DictionaryObject):
                if forbidden.intersection(obj) or obj.get("/Type") == "/EmbeddedFile":
                    raise ValueError
                stack.extend(obj.values())
            elif isinstance(obj, ArrayObject):
                stack.extend(obj)
            if len(stack) > 16000:
                raise ValueError
    except Exception:
        # Parser diagnostics may include untrusted input. Give clients a stable error.
        raise ValidationError("فایل PDF معتبر نیست.") from None


def prepare_document(upload):
    validate_prescription_document(upload)
    if upload.content_type.lower() == "application/pdf":
        return upload
    try:
        with Image.open(upload) as image:
            image.load()
            source = ImageOps.exif_transpose(image)
            mode = "RGBA" if "A" in source.getbands() and image.format == "PNG" else "RGB"
            converted = source.convert(mode)
            # Recreate pixels to drop EXIF, ICC profile, text chunks and trailing bytes.
            clean = Image.new(mode, converted.size)
            clean.paste(converted)
            result = BytesIO()
            if image.format == "JPEG":
                clean.save(result, "JPEG", quality=95, subsampling=0)
            else:
                clean.save(result, "PNG")
        if result.tell() > settings.PRESCRIPTION_MAX_UPLOAD_BYTES:
            raise ValidationError("حجم نسخه نباید بیشتر از ۱۰ مگابایت باشد.")
        return SimpleUploadedFile(upload.name, result.getvalue(), content_type=upload.content_type)
    except (OSError, ValueError, Image.DecompressionBombError):
        raise ValidationError("تصویر نسخه قابل خواندن نیست.") from None
