from pathlib import Path

from cryptography.fernet import InvalidToken
from django.core.exceptions import ImproperlyConfigured
from django.http import FileResponse, Http404

from accounts.security_models import SecurityEvent

from .permissions import is_pharmacy_reviewer
from .scanning import DocumentUnavailable


def audit_document(*, actor, resource, action, purpose):
    SecurityEvent.objects.create(
        actor=actor,
        resource_type=resource._meta.model_name,
        resource_id=resource.pk,
        action=action,
        purpose=purpose,
    )


def private_response(request, resource, *, kind, download=False):
    actor = request.user
    if kind == "prescription":
        owner = resource.customer_id == actor.pk
        assigned = resource.reviewer_id == actor.pk and is_pharmacy_reviewer(actor)
        purpose = "assigned_review"
        mime = resource.content_type
    elif kind == "support":
        thread = resource.conversation
        owner = thread.customer_id == actor.pk
        assigned = (
            not thread.closed
            and is_pharmacy_reviewer(actor)
            and thread.messages.filter(author=actor, from_staff=True).exists()
        )
        purpose = "support_participant"
        mime = resource.mime
    else:
        raise ValueError("Unknown document class.")
    if not owner and not assigned:
        audit_document(actor=actor, resource=resource, action="denied", purpose="unassigned")
        raise Http404
    if owner:
        purpose = "owner"
    field = resource.document
    if not field:
        raise Http404
    try:
        handle = field.storage.open(field.name, "rb")
    except FileNotFoundError:
        audit_document(actor=actor, resource=resource, action="missing", purpose=purpose)
        raise Http404 from None
    except (InvalidToken, ImproperlyConfigured, OSError):
        audit_document(actor=actor, resource=resource, action="unavailable", purpose=purpose)
        raise DocumentUnavailable() from None
    attachment = download or mime not in {"image/jpeg", "image/png"}
    try:
        audit_document(
            actor=actor,
            resource=resource,
            action="download" if attachment else "preview",
            purpose=purpose,
        )
        response = FileResponse(
            handle,
            as_attachment=attachment,
            filename=kind + Path(field.name).suffix.lower(),
            content_type=mime,
        )
    except Exception:
        handle.close()
        raise
    response["Cache-Control"] = "private, no-store"
    response["X-Content-Type-Options"] = "nosniff"
    response["Content-Security-Policy"] = "default-src 'none'; sandbox"
    response["Referrer-Policy"] = "no-referrer"
    response["X-Robots-Tag"] = "noindex, noarchive"
    return response
