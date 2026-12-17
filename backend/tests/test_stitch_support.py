from io import BytesIO
from uuid import uuid4

import pytest
from django.core.files.uploadedfile import SimpleUploadedFile
from pypdf import PdfWriter
from rest_framework.exceptions import PermissionDenied, ValidationError

from accounts.models import User
from care.models import Conversation, Message
from care.services import record_message, start_conversation
from prescriptions.models import Notification


def test_thread_owner_attachment_and_reply(
    authenticated_client, user, other_user, settings, tmp_path
):
    settings.PRIVATE_MEDIA_ROOT = tmp_path
    client = authenticated_client
    root = "/api/v1/support/conversations/"
    writer = PdfWriter()
    writer.add_blank_page(width=100, height=100)
    data = BytesIO()
    writer.write(data)
    doc = SimpleUploadedFile("rx.pdf", data.getvalue(), content_type="application/pdf")
    key = str(uuid4())
    result = client.post(
        root, {"topic": "order", "document": doc, "client_id": key}, format="multipart"
    )
    assert result.status_code == 201, result.data
    thread = result.data["id"]
    assert (
        client.post(
            root, {"topic": "order", "body": "retry", "client_id": key}, format="json"
        ).data["id"]
        == thread
    )
    message = Message.objects.get()
    download = f"{root}{thread}/attachments/{message.pk}/"
    response = client.get(download)
    assert response.status_code == 200 and "no-store" in response["Cache-Control"]
    assert b"".join(response.streaming_content).startswith(b"%PDF-")
    client.force_authenticate(other_user)
    for url in (download, f"{root}{thread}/", f"{root}{thread}/messages/"):
        assert client.get(url).status_code == 404
    staffurl = f"/api/v1/staff/support/conversations/{thread}/"
    assert client.get(staffurl).status_code == 403
    other_user.role = User.Role.PHARMACIST
    other_user.save()
    file_url = f"{staffurl}attachments/{message.pk}/"
    assert client.get(file_url).status_code == 404
    assert not client.get(staffurl).data["can_download_attachments"]
    reply = {"client_id": str(uuid4()), "body": "We have received the request."}
    for _ in range(2):
        assert client.post(staffurl + "messages/", reply, format="json").status_code == 201
    assert client.get(staffurl).data["can_download_attachments"]
    assert Message.objects.count() == 2
    assert Notification.objects.get(user=user).support_id == message.conversation_id
    confirmed = client.get(file_url)
    assert confirmed.status_code == 200
    assert b"".join(confirmed.streaming_content).startswith(b"%PDF-")
    assert client.post(staffurl + "close/").status_code == 200
    assert not client.get(staffurl).data["can_download_attachments"]
    assert client.get(file_url).status_code == 404
    client.force_authenticate(user)
    assert (
        client.post(
            f"{root}{thread}/messages/", {"client_id": str(uuid4()), "body": "new"}, format="json"
        ).status_code
        == 400
    )


@pytest.mark.django_db
def test_service_rules(user, other_user):
    with pytest.raises(ValidationError):
        start_conversation(customer=user, topic="payment", client_id=uuid4(), body=" ")
    assert not Conversation.objects.exists()
    thread = start_conversation(customer=user, topic="payment", client_id=uuid4(), body="question")
    for actor, staff in [(other_user, False), (other_user, True), (user, True)]:
        with pytest.raises(PermissionDenied):
            record_message(
                conversation=thread, actor=actor, client_id=uuid4(), body="message", staff=staff
            )


def test_upload_and_auth_policy(authenticated_client):
    root = "/api/v1/support/conversations/"
    forged = SimpleUploadedFile("rx.pdf", b"not a pdf", content_type="application/pdf")
    assert (
        authenticated_client.post(
            root, {"topic": "order", "client_id": uuid4(), "document": forged}, format="multipart"
        ).status_code
        == 400
    )
    authenticated_client.force_authenticate(None)
    assert authenticated_client.get(root).status_code == 401
    assert authenticated_client.get("/api/v1/support/channels/").status_code == 200
