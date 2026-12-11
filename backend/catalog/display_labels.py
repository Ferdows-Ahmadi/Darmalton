"""Customer display names for legacy imports with blank localized labels."""

# Keys are exact imported names, normalized only for case and whitespace.
# These labels never determine a product's category or prescription status.
CATEGORY_LABELS = {
    "anaerobic bacteria": ("باکتری‌های بی‌هوازی", "بې‌هوا باکتریاوې"),
    "antibacterial": ("دواهای ضدباکتری", "د باکتریا ضد درمل"),
    "antibiotic": ("آنتی‌بیوتیک‌ها", "انټي‌بیوټیکونه"),
    "appiteite": ("اشتها", "اشتها"),
    "brain improve": ("صحت مغز", "د مغزو روغتیا"),
    "calcium channel blockers (ccbs)": ("مسدودکننده‌های کانال کلسیم", "د کلسیم کانال بندوونکي"),
    "dietary supplement": ("مکمل‌های غذایی", "غذایي مکملونه"),
    "herbal and nutracatical dietary suppelments": (
        "مکمل‌های گیاهی و غذایی",
        "بوټنیز او غذایي مکملونه",
    ),
    "iron supplement": ("مکمل آهن", "د اوسپنې مکمل"),
    "iron supplements": ("مکمل‌های آهن", "د اوسپنې مکملونه"),
    "kidney stones": ("سنگ گرده", "د پښتورګو تیږې"),
    "netritional and mineral suppelment tonics": (
        "تونیک‌های غذایی و معدنی",
        "غذایي او منرالي ټانیکونه",
    ),
    "nutrition and dietary supplements": ("تغذیه و مکمل‌های غذایی", "تغذیه او غذایي مکملونه"),
    "pain relief": ("تسکین درد", "د درد کمول"),
    "proton pump inhabitor (ppi)": ("مهارکننده‌های پمپ پروتون", "د پروټون پمپ مخنیوونکي"),
}

# Transliterations of the names on the pack. Staff-supplied spellings take precedence.
MANUFACTURERS = {
    "agp pharma": "ای‌جی‌پی فارما",
    "atabaypharma": "آتابای فارما",
    "abbot pharma": "ابوت فارما",
    "gsk": "جی‌اس‌کی",
    "getz pharma": "گیتز فارما",
    "highnoon pharma": "های‌نون فارما",
    "hilton pharma": "هیلتون فارما",
    "hoechst pharma": "هوخست فارما",
    "meyer pharma": "مایر فارما",
    "martin dow": "مارتین داو",
    "pinewood health care": "پاین‌وود هلت‌کِر",
    "sami pharma": "سامی فارما",
    "total pharma": "توتال فارما",
}

FORM_LABELS = {
    "capsule": ("کپسول", "کپسول"),
    "chewable tablet": ("تابلیت جویدنی", "ژوول کېدونکې ګولۍ"),
    "cream": ("کریم", "کریم"),
    "drops": ("قطره", "څاڅکي"),
    "gel": ("ژل", "جېل"),
    "inhaler": ("دستگاه استنشاق", "تنفسي اله"),
    "injection": ("زرق", "ستنه"),
    "powder": ("پودر", "پوډر"),
    "sachet": ("پاکت", "پاکټ"),
    "suspension": ("سوسپانسیون", "سسپنشن"),
    "syrup": ("شربت", "شربت"),
    "tablet": ("تابلیت", "ګولۍ"),
    "infusion": ("انفیوژن", "انفیوژن"),
}
