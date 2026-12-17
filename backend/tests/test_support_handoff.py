"""Routing is internal. Escalation requires an actual pharmacist to respond."""

from uuid import uuid4

import pytest
from django.contrib.auth.models import Permission
from rest_framework.exceptions import PermissionDenied, ValidationError

from accounts.models import User
from care.models import ConversationEvent
from care.services import handoff, record_message, resolve, start_conversation

pytestmark = pytest.mark.django_db


@pytest.fixture
def team(user):
    operator = User.objects.create_user("reviewer@example.test", role=User.Role.STAFF)
    operator.user_permissions.add(
        Permission.objects.get(codename="exercise_pharmaceutical_authority")
    )
    pharmacist = User.objects.create_user(
        "pharmacist@example.test", first_name="Reviewer", role=User.Role.PHARMACIST
    )
    thread = start_conversation(customer=user, topic="order", body="Question", client_id=uuid4())
    thread.refresh_from_db()
    return thread, operator, pharmacist


def test_authorized_assignment_is_private_and_revision_checked(team, api_client, user):
    thread, actor, pharmacist = team
    staff = f"/api/v1/staff/support/conversations/{thread.pk}/"
    customer = f"/api/v1/support/conversations/{thread.pk}/"
    api_client.force_authenticate(user)
    assert api_client.get(staff).status_code == 403
    assert api_client.post(staff + "assign/", {}, format="json").status_code == 403
    api_client.force_authenticate(actor)
    private = api_client.get(staff).json()
    assert {r["id"] for r in private["reviewers"]} == {str(actor.pk), str(pharmacist.pk)}
    data = {"assignee": str(actor.pk), "updated_at": private["updated_at"]}
    assert api_client.post(staff + "assign/", data, format="json").status_code == 200
    assert api_client.get("/api/v1/staff/support/conversations/?queue=mine").data["count"] == 1
    data.update(assignee=str(pharmacist.pk), escalate=True)
    assert api_client.post(staff + "assign/", data, format="json").status_code == 400
    data["updated_at"] = api_client.get(staff).json()["updated_at"]
    assert api_client.post(staff + "assign/", data, format="json").status_code == 200
    escalated = api_client.get(staff).json()
    assert not escalated["can_download_attachments"] and not escalated["can_respond"]
    assert escalated["assigned_name"] == "Reviewer"
    assert api_client.get("/api/v1/staff/support/conversations/?queue=mine").data["count"] == 0
    assert api_client.post(staff + "close/").status_code == 403
    api_client.force_authenticate(pharmacist)
    assert api_client.get("/api/v1/staff/support/conversations/?queue=escalated").data["count"] == 1
    assert api_client.get(staff).json()["can_respond"]
    assert api_client.post(staff + "close/").status_code == 200
    assert api_client.post(staff + "close/").status_code == 200
    closed = api_client.get(staff).json()
    assert not closed["reviewers"] and closed["resolved_name"] == "Reviewer"
    assert [item["action"] for item in closed["history"]] == ["closed", "escalated", "assigned"]
    api_client.force_authenticate(user)
    public = api_client.get(customer).json()
    assert public["closed"] and public["resolved_at"]
    forbidden = {"history", "reviewers", "assigned_to", "assigned_name", "resolved_name"}
    assert not forbidden.intersection(public)


def test_escalation_never_silently_returns_to_non_pharmacists(team, user):
    thread, actor, pharmacist = team
    params = {"conversation": thread, "actor": actor, "updated_at": thread.updated_at}
    with pytest.raises(PermissionDenied):
        handoff(**{**params, "actor": user}, assignee=actor.pk)
    with pytest.raises(ValidationError):
        handoff(**params, assignee=user.pk)
    with pytest.raises(ValidationError):
        handoff(**params, assignee=actor.pk, escalate=True)
    assigned = handoff(**params, assignee=pharmacist.pk, escalate=True)
    with pytest.raises(ValidationError):
        handoff(**{**params, "updated_at": assigned.updated_at}, assignee=actor.pk)
    with pytest.raises(PermissionDenied):
        record_message(
            conversation=thread, actor=actor, client_id=uuid4(), staff=True, body="Not authorized"
        )
    record_message(
        conversation=thread, actor=pharmacist, client_id=uuid4(), staff=True, body="Answered"
    )
    resolve(conversation=thread, actor=pharmacist)
    resolve(conversation=thread, actor=pharmacist, reopen=True)
    assert ConversationEvent.objects.filter(action="reopened").exists()
    User.objects.filter(pk=pharmacist.pk).update(is_active=False)
    with pytest.raises(PermissionDenied):
        resolve(conversation=thread, actor=pharmacist)
