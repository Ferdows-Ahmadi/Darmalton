"""Customer inbox wording for known order and prescription events."""

PRESCRIPTIONS = {
    "PRESCRIPTION_SUBMITTED": ("نسخه ترلاسه شوه", "ستاسو نسخه د کتنې لپاره ترلاسه شوه."),
    "REVIEW_STARTED": ("د نسخې کتنه پیل شوه", "فارمسست ستاسو د نسخې کتنه پیل کړې ده."),
    "CLARIFICATION_REQUESTED": (
        "نورو معلوماتو ته اړتیا ده",
        "د فارمسست پوښتنه په خپله نسخه کې وګورئ.",
    ),
    "CLARIFICATION_RECEIVED": ("ستاسو ځواب ترلاسه شو", "فارمسست به ستاسو ځواب وګوري."),
    "PRESCRIPTION_APPROVED": ("نسخه تایید شوه", "تایید شوي درمل په خپله نسخه کې وګورئ."),
    "PRESCRIPTION_REJECTED": ("نسخه تایید نه شوه", "د فارمسست یادښت په خپله نسخه کې وګورئ."),
    "PRESCRIPTION_EXPIRED": ("د نسخې اعتبار پای ته ورسېد", "د دې نسخې د کارولو موده تېره شوې ده."),
    "PRESCRIPTION_CANCELLED": ("نسخه لغوه شوه", "ستاسو د نسخې غوښتنه لغوه شوه."),
}

ORDERS = {
    "PENDING": ("فرمایش ثبت شو", "ستاسو فرمایش د درملتون تایید ته په تمه دی."),
    "CONFIRMED": ("فرمایش تایید شو", "درملتون ستاسو فرمایش تایید کړ."),
    "PREPARING": ("فرمایش چمتو کېږي", "درملتون ستاسو فرمایش چمتو کوي."),
    "READY_FOR_DELIVERY": ("فرمایش سپارلو ته چمتو دی", "ستاسو فرمایش د سپارلو لپاره چمتو دی."),
    "OUT_FOR_DELIVERY": ("فرمایش در روان دی", "ستاسو فرمایش د سپارلو لپاره ولېږل شو."),
    "DELIVERED": ("فرمایش وسپارل شو", "ستاسو فرمایش سپارل شوی دی."),
    "CANCELLED": ("فرمایش لغوه شو", "ستاسو فرمایش لغوه شوی دی."),
    "REJECTED": ("فرمایش تایید نه شو", "د خپل فرمایش جزئیات وګورئ."),
}


def inbox_copy(notification):
    if notification.kind == "ORDER_PLACED":
        return ORDERS["PENDING"]
    if notification.kind == "ORDER_STATUS_CHANGED":
        return ORDERS.get(
            notification.event_status, ("د فرمایش حالت بدل شو", "د خپل فرمایش جزئیات وګورئ.")
        )
    return PRESCRIPTIONS.get(
        notification.kind, ("نوې خبرتیا", "د خبرتیا جزئیات په خپل حساب کې وګورئ.")
    )
