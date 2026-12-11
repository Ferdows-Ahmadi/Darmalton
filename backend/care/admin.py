from uuid import uuid4

from django import forms
from django.contrib import admin
from django.urls import reverse
from django.utils.html import format_html

from prescriptions.permissions import is_pharmacy_reviewer

from .models import Conversation, Message
from .services import record_message


class ReplyForm(forms.ModelForm):
    reply = forms.CharField(
        max_length=3000, widget=forms.Textarea, required=False, label="Reply to customer"
    )

    def clean_reply(self):
        reply = self.cleaned_data["reply"].strip()
        if reply and self.instance.closed:
            raise forms.ValidationError("Reopen the conversation before adding a reply.")
        return reply

    class Meta:
        model = Conversation
        fields = ("closed",)


class Transcript(admin.TabularInline):
    model = Message
    fields = ("created_at", "from_staff", "body", "private_document")
    readonly_fields = fields
    extra = 0
    can_delete = False

    def has_add_permission(self, request, obj=None):
        return False

    def private_document(self, obj):
        if not obj.document:
            return "—"
        return format_html(
            '<a href="{}">Open attachment</a>', reverse("admin:care_support_file", args=[obj.pk])
        )


@admin.register(Conversation)
class ConversationAdmin(admin.ModelAdmin):
    list_display = ("id", "topic", "closed", "updated_at")
    list_filter = ("closed", "topic")
    readonly_fields = ("id", "topic", "created_at", "updated_at")
    fields = (*readonly_fields, "reply", "closed")
    form = ReplyForm
    inlines = (Transcript,)

    def get_urls(self):
        from django.urls import path

        return [
            path(
                "attachment/<uuid:pk>/",
                self.admin_site.admin_view(self.attachment),
                name="care_support_file",
            ),
            *super().get_urls(),
        ]

    def attachment(self, request, pk):
        from django.http import FileResponse, Http404
        from django.shortcuts import get_object_or_404

        if not self.has_view_permission(request):
            raise Http404
        obj = get_object_or_404(Message, pk=pk)
        if not obj.document:
            raise Http404
        try:
            response = FileResponse(
                obj.document.open("rb"),
                content_type=obj.mime,
                as_attachment=True,
                filename="attachment." + obj.document.name.split(".")[-1],
            )
        except FileNotFoundError as exc:
            raise Http404 from exc
        response["Cache-Control"] = "private, no-store"
        return response

    def has_add_permission(self, request):
        return False

    def has_delete_permission(self, request, obj=None):
        return False

    def has_view_permission(self, request, obj=None):
        return is_pharmacy_reviewer(request.user) and super().has_view_permission(request, obj)

    def has_change_permission(self, request, obj=None):
        return is_pharmacy_reviewer(request.user) and super().has_change_permission(request, obj)

    def save_model(self, request, obj, form, change):
        text = form.cleaned_data["reply"].strip()
        if text:
            record_message(
                conversation=obj, actor=request.user, client_id=uuid4(), body=text, staff=True
            )
        super().save_model(request, obj, form, change)
