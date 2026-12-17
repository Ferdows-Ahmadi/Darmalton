from io import BytesIO

import pytest
from django.core.files.uploadedfile import SimpleUploadedFile
from django.urls import reverse
from PIL import Image

from accounts.models import User

pytestmark = pytest.mark.django_db


def photo(color):
    data = BytesIO()
    Image.new("RGB", (650, 800), color).save(data, format="PNG")
    return SimpleUploadedFile("photo.png", data.getvalue(), content_type="image/png")


def test_avatar_is_private_validated_replaceable_and_removable(
    api_client,
    authenticated_client,
    user,
    tmp_path,
    monkeypatch,
    django_capture_on_commit_callbacks,
):
    storage = User._meta.get_field("avatar").storage
    monkeypatch.setattr(storage, "location", str(tmp_path))
    path = reverse("my-avatar")
    api_client.force_authenticate(None)
    assert api_client.get(path).status_code == 401
    api_client.force_authenticate(user)
    assert api_client.get(path).status_code == 404
    client = authenticated_client
    first = client.post(path, {"image": photo("white")}, format="multipart")
    assert first.status_code == 200 and first.data["avatar_revision"]
    user.refresh_from_db()
    previous_name = user.avatar.name
    read = client.get(path)
    assert read.status_code == 200 and read["Cache-Control"] == "private, no-store"
    with Image.open(BytesIO(b"".join(read.streaming_content))) as normalized:
        assert normalized.format == "JPEG" and max(normalized.size) == 512
    invalid = SimpleUploadedFile("fake.jpg", b"invalid", content_type="image/jpeg")
    assert client.post(path, {"image": invalid}, format="multipart").status_code == 400
    other = User.objects.create_user("avatar-other@example.test")
    client.force_authenticate(other)
    assert client.get(path).status_code == 404
    client.force_authenticate(user)
    with django_capture_on_commit_callbacks(execute=True):
        second = client.post(path, {"image": photo("orange")}, format="multipart")
    assert second.data["avatar_revision"] != first.data["avatar_revision"]
    assert not storage.exists(previous_name)
    with django_capture_on_commit_callbacks(execute=True):
        removed = client.delete(path)
    assert removed.data["avatar_revision"] is None
    assert client.get(path).status_code == 404
    assert not list(tmp_path.rglob("*.jpg"))
