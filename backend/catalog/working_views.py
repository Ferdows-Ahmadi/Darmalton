from django.core.exceptions import ValidationError as InvalidModel
from django.db import IntegrityError, transaction
from django.http import HttpResponse
from drf_spectacular.utils import extend_schema, extend_schema_view
from rest_framework import permissions
from rest_framework.exceptions import NotFound, ValidationError
from rest_framework.response import Response
from rest_framework.views import APIView

from accounts.models import User
from operations.models import StoreControls

from .models import (
    CatalogueEvidence,
    CataloguePicture,
    CatalogueProposal,
    Category,
    DosageForm,
    Manufacturer,
)
from .supplier import norm
from .working_catalogue import (
    access,
    add_photo,
    change,
    checked,
    collection,
    missing,
    new,
    save,
    sync,
)
from .working_workbook import export_book, import_book, original_book


def describe(row):
    source = row.source
    pack = row.medicine
    return {
        "id": row.pk,
        "sku": row.sku,
        "revision": row.revision,
        "fields": row.fields,
        "photos": row.photos,
        "missing": missing(row),
        "pending": row.pending,
        "rejected": row.last_action == "REJECT",
        "archived": row.archived,
        "linked": bool(pack),
        "status": pack.status if pack else "",
        "approved_price": str(pack.list_price) if pack and pack.list_price is not None else "",
        "source": None
        if not source
        else {
            "scope": source.scope,
            "flags": source.flags,
            "linked_at_import": source.created_draft,
            "row": source.source_row,
            "question": source.question,
            "label": source.disposition,
            "origin": source.evidence.get("source") or {},
            "sale": source.evidence.get("source_price_afn"),
            "batch_sale": source.evidence.get("batch_sale_afn"),
            "confirmed": source.evidence.get("photo_id"),
            "comparison": source.evidence.get("candidate_photo_ids") or [],
        },
    }


def overview(branches):
    records = []
    identities = {}
    require_photo = StoreControls.objects.filter(pk=1, require_photo=True).exists()
    for proposal in collection():
        row = describe(proposal)
        if require_photo and not row["photos"]:
            row["missing"].append("photos")
        fields = proposal.fields
        for identity in (
            ("barcode", norm(fields.get("barcode"))),
            (
                "pack",
                *(
                    norm(fields.get(k))
                    for k in ("brand_name", "strength", "pack_size", "dosage_form", "manufacturer")
                ),
            ),
        ):
            if all(identity) and not row["archived"]:
                identities.setdefault(identity, []).append(row["sku"])
        records.append(row)
    duplicates = {}
    for group in identities.values():
        if len(group) > 1:
            for sku in group:
                duplicates.setdefault(sku, set()).update(set(group) - {sku})
    for row in records:
        row["duplicates"] = sorted(duplicates.get(row["sku"], []))
    return {
        "records": records,
        "clinical": bool(branches),
        "photos": list(
            CataloguePicture.objects.values(
                "reference", "title", "observations", "related", "proposal_id"
            ).order_by("reference")
        ),
        "choices": {
            "manufacturer": list(
                Manufacturer.objects.filter(status="ACTIVE").values_list("name", flat=True)
            ),
            "category": list(
                Category.objects.filter(status="ACTIVE").values_list("name", flat=True)
            ),
            "dosage_form": list(DosageForm.objects.values_list("name", flat=True)),
        },
    }


@extend_schema(tags=["Private catalogue"], request=dict, responses=dict)
class WorkingCatalogue(APIView):
    permission_classes = (permissions.IsAuthenticated,)

    def finalize_response(self, *args, **kwargs):
        resp = super().finalize_response(*args, **kwargs)
        resp["Cache-Control"] = "private, no-store"
        resp["X-Content-Type-Options"] = "nosniff"
        return resp

    def get(self, request, key=None):
        branches = access(request.user)
        if key:
            row = CatalogueProposal.objects.filter(pk=key).first()
            if not row:
                raise NotFound()
            return Response(
                {
                    "history": [
                        {
                            "action": d.action,
                            "date": d.created_at,
                            "notes": d.notes,
                            "reviewer": d.actor.get_full_name() or d.actor.email,
                        }
                        for d in row.decisions.select_related("actor").order_by("-created_at")[:30]
                    ]
                }
            )
        if ref := request.query_params.get("photo"):
            picture = CataloguePicture.objects.filter(reference=ref).first()
            if not picture:
                raise NotFound()
            return HttpResponse(picture.photo, content_type=picture.mime_type)
        if request.query_params.get("export") == "xlsx":
            return export_book(branches)
        if request.query_params.get("export") == "original":
            return original_book(request.user)
        data = overview(branches)
        data["historical"] = (
            request.user.role == User.Role.ADMIN and CatalogueEvidence.objects.exists()
        )
        return Response(data)

    def post(self, request, key=None):
        actor = request.user
        branches = access(actor)
        data = request.data
        if not isinstance(data, dict):
            raise ValidationError("Use the catalogue form.")
        action = data.get("action")
        files = []
        try:
            with transaction.atomic():
                if not key:
                    if action == "excel":
                        return Response(
                            import_book(actor, request.FILES.get("file"), data.get("confirm"))
                        )
                    if action == "open":
                        item = sync(actor, data.get("sku"))
                    elif action == "create":
                        item = new(actor, data.get("sku"), data.get("fields", {}))
                    else:
                        raise ValidationError("Select a record first.")
                else:
                    revision = data.get("revision")
                    if isinstance(revision, str) and revision.isdecimal() and len(revision) < 10:
                        revision = int(revision)
                    item = checked(key, revision)
                    if action == "save":
                        save(item, actor, data.get("fields", {}), data.get("photos"))
                    elif action == "upload":
                        add_photo(item, actor, request.FILES.get("photo"))
                    else:
                        change(item, actor, branches, action, data, files)
                return Response({"id": item.pk, "sku": item.sku, "revision": item.revision})
        except Exception as exc:
            for field in files:
                field.storage.delete(field.name)
            if isinstance(exc, IntegrityError):
                raise ValidationError("Another record already uses these details.") from exc
            if isinstance(exc, InvalidModel):
                raise ValidationError(getattr(exc, "message_dict", exc.messages)) from exc
            raise


@extend_schema_view(
    get=extend_schema(operation_id="staff_catalogue_read_entry"),
    post=extend_schema(operation_id="staff_catalogue_update_entry"),
)
class CatalogueEntry(WorkingCatalogue):
    """One proposed or approved product, addressed by stable identity."""
