"""Security messages follow account language or the signed-out request language."""

_MESSAGES = {
    "clinical_pack_changed": (
        "پیش از تأیید، مشخصات دقیق بسته را دوباره بررسی کنید.",
        "له تایید مخکې د بستې کره معلومات بیا وګورئ.",
        "Recheck the exact pack before authorizing it.",
    ),
    "staff_factor_label": (
        "کد برنامهٔ تأیید هویت یا کد بازیابی",
        "د هویت تایید اپلېکېشن کوډ یا د بېرته ترلاسه کولو کوډ",
        "Authenticator or recovery code",
    ),
    "staff_factor_failed": (
        "تأیید هویت کارمند انجام نشد.",
        "د کارکوونکي هویت تایید نه شو.",
        "Staff authentication could not be verified.",
    ),
    "staff_mfa_required": (
        "برای ورود کارمند، کد برنامهٔ تأیید هویت یا کد بازیابی را وارد کنید.",
        "د کارکوونکي ننوتلو لپاره د هویت تایید یا د بېرته ترلاسه کولو کوډ ولیکئ.",
        "Enter an authenticator or recovery code to sign in as staff.",
    ),
    "staff_enrollment_required": (
        "برای فعال‌سازی ورود کارمند با مسئول مجاز تماس بگیرید.",
        "د کارکوونکي ننوتلو د فعالولو لپاره له واکمن مسئول سره اړیکه ونیسئ.",
        "Contact the authorized operator for staff enrollment.",
    ),
    "staff_factor_unavailable": (
        "تأیید هویت کارمند فعلاً ممکن نیست. بعداً کوشش کنید.",
        "اوس د کارکوونکي هویت نشي تاییدېدای. وروسته بیا هڅه وکړئ.",
        "Staff authentication is temporarily unavailable. Try again later.",
    ),
    "private_document_unavailable": (
        "بررسی فایل خصوصی فعلاً ممکن نیست. بعداً کوشش کنید.",
        "اوس د شخصي فایل کتنه نشي کېدای. وروسته بیا هڅه وکړئ.",
        "Private document processing is temporarily unavailable. Try again later.",
    ),
    "unsafe_upload": (
        "این فایل پذیرفته نشد. یک فایل دیگر انتخاب کنید.",
        "دا فایل ونه منل شو. بل فایل وټاکئ.",
        "This file could not be accepted. Choose another file.",
    ),
    "unsupported_dimensions": (
        "یک تصویر ثابت با اندازهٔ کوچک‌تر انتخاب کنید.",
        "یو کوچنی ثابت انځور وټاکئ.",
        "Choose a smaller, still image.",
    ),
    "retention_not_eligible": (
        "این سند شرایط حذف را ندارد.",
        "دا سند د ړنګولو شرایط نه لري.",
        "This document does not meet the removal criteria.",
    ),
}


def security_message(code, request):
    messages = _MESSAGES.get(code)
    if not messages:
        return None
    language = getattr(getattr(request, "user", None), "preferred_language", None)
    if not language:
        header = getattr(request, "headers", {}).get("Accept-Language", "")
        language = header.split(",", 1)[0].split("-", 1)[0].strip().lower()
    return messages[{"ps": 1, "en": 2}.get(language, 0)]
