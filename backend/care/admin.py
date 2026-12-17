from uuid import uuid4

from django import forms
from django.contrib import admin
from django.urls import reverse
from django.utils.html import format_html

from prescriptions.documents import private_response
from prescriptions.permissions import is_pharmacy_reviewer

from .models import Conversation, Message
from .services import record_message, resolve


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
    list_display = ("id", "topic", "assigned_to", "closed", "updated_at")
    search_fields = ("=id", "order__order_number")
    list_filter = ("closed", "topic")
    readonly_fields = (
        "id",
        "topic",
        "order",
        "assigned_to",
        "resolved_at",
        "resolved_by",
        "created_at",
        "updated_at",
    )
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
        from django.http import Http404
        from django.shortcuts import get_object_or_404

        if not self.has_view_permission(request):
            raise Http404
        obj = get_object_or_404(Message, pk=pk)
        return private_response(request, obj, kind="support", download=True)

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
        if "closed" in form.changed_data:
            resolve(conversation=obj, actor=request.user, reopen=not obj.closed)
        # Never overwrite the assigned reviewer with the form's stale initial value.
        obj.refresh_from_db()
