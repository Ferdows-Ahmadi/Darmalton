from datetime import timedelta
from uuid import uuid4

import pytest
from django.contrib.auth.models import Permission
from django.core.management import call_command
from django.urls import reverse
from django.utils import timezone
from rest_framework.exceptions import PermissionDenied, ValidationError

from accounts.models import User
from accounts.retention import review_document
from accounts.security_models import RetentionReview, SecurityEvent
from care.models import Conversation
from care.services import start_conversation
from prescriptions.models import Prescription
from tests.test_prescriptions import image_upload, submit


@pytest.fixture
def reviewers(db):
    grant = Permission.objects.get(content_type__app_label="accounts", codename="review_retention")
    staff = [
        User.objects.create_user(email=f"reviewer{i}@example.test", is_staff=True, role="STAFF")
        for i in range(2)
    ]
    for reviewer in staff:
        reviewer.user_permissions.add(grant)
    return staff


def test_retention_holds_two_person_decision_and_retriable_removal(
    authenticated_client,
    settings,
    tmp_path,
    reviewers,
    django_capture_on_commit_callbacks,
    monkeypatch,
):
    settings.PRIVATE_MEDIA_ROOT = tmp_path / "documents"
    settings.PRIVATE_RETENTION_DAYS = 0
    assert submit(authenticated_client).status_code == 201
    item = Prescription.objects.get()
    filename = item.document.name
    storage = item.document.storage
    url = reverse("retention-review")

    def action(decision):
        return authenticated_client.post(
            url,
            {"kind": "prescription", "action": decision, "resource_id": str(item.pk)},
            format="json",
        )

    assert action("hold").status_code == 403
    first, second = reviewers
    authenticated_client.force_authenticate(first)
    assert action("approve").status_code == 400
    settings.PRIVATE_RETENTION_DAYS = 7  # synthetic, never a policy recommendation
    assert action("approve").status_code == 400
    Prescription.objects.filter(pk=item.pk).update(
        status=Prescription.Status.CANCELLED, updated_at=timezone.now() - timedelta(days=9)
    )
    assert action("approve").status_code == 200
    assert action("remove").status_code == 403
    assert action("hold").status_code == 200
    authenticated_client.force_authenticate(second)
    assert action("remove").status_code == 403
    assert action("approve").status_code == 400
    assert action("release").status_code == 200
    assert action("remove").status_code == 403
    assert action("approve").status_code == 200
    authenticated_client.force_authenticate(first)
    assert storage.exists(filename)
    with monkeypatch.context() as m:

        def unavailable(name):
            raise OSError

        m.setattr(storage, "delete", unavailable)
        with django_capture_on_commit_callbacks(execute=True):
            assert action("remove").status_code == 200
    item.refresh_from_db()
    assert not item.document and not item.original_filename and item.history.exists()
    assert storage.exists(filename) and RetentionReview.objects.get().pending_file
    call_command("retry_reviewed_removals")
    call_command("retry_reviewed_removals")
    assert not storage.exists(filename)
    assert not RetentionReview.objects.get().pending_file
    assert action("remove").status_code == 404
    assert (
        SecurityEvent.objects.filter(resource_id=item.pk, action="remove", actor=first).count() == 1
    )


def test_support_retention_requires_closed_thread_and_current_authority(
    user, settings, tmp_path, reviewers, django_capture_on_commit_callbacks
):
    settings.PRIVATE_MEDIA_ROOT = tmp_path / "documents"
    settings.PRIVATE_RETENTION_DAYS = 1
    thread = start_conversation(
        customer=user, topic="order", client_id=uuid4(), document=image_upload()
    )
    message = thread.messages.get()
    first, second = reviewers
    detail = {"resource_id": message.pk, "kind": "message"}
    with pytest.raises(ValidationError):
        review_document(actor=first, action="approve", **detail)
    Conversation.objects.filter(pk=thread.pk).update(
        closed=True, updated_at=timezone.now() - timedelta(days=3)
    )
    review_document(actor=first, action="approve", **detail)
    first.user_permissions.clear()
    with pytest.raises(PermissionDenied):
        review_document(actor=second, action="remove", **detail)
    assert message.document.storage.exists(message.document.name)


def test_private_events_read_only_even_for_privileged_admin(user, rf):
    from django.contrib import admin

    user.is_superuser = user.is_staff = True
    user.save()
    request = rf.get("/admin/")
    request.user = user
    view = admin.site._registry[SecurityEvent]
    assert not view.has_view_permission(request)
    user.user_permissions.add(
        Permission.objects.get(content_type__app_label="accounts", codename="view_securityevent")
    )
    assert view.has_view_permission(request)
    assert not view.has_add_permission(request)
    assert not view.has_change_permission(request)
    assert not view.has_delete_permission(request)
    event = SecurityEvent.objects.create(
        actor=user,
        resource_id=uuid4(),
        resource_type="message",
        action="preview",
        purpose="owner",
    )
    for identifier in (event.resource_id, user.pk):
        results, _ = view.get_search_results(request, SecurityEvent.objects.all(), str(identifier))
        assert results.get() == event
