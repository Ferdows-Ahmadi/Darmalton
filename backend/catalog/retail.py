"""Compact customer labels derived from the selected exact SKU. Raw fields stay available."""

import json
import re
from copy import copy
from functools import lru_cache

from .customer_identity import DATA, inventory_identities
from .dispensing import demo_purchase_mode, dispensing_status
from .retail_media import retail_image

LOCALES = ("en", "fa", "ps")
CURATED_SKUS = (
    "TEST-DSLD-278513",  # Iron in a capsule
    "TEST-DSLD-179947",  # Magnesium in a softgel
    "TEST-DSLD-305605",  # Ground cardamom
    "TEST-DSLD-328097",  # Liquid multivitamin
    "TEST-DSLD-323200",  # Botanical capsule
    "TEST-DSLD-333192",  # Iron in a tablet
)
WORKBOOK_INGREDIENTS = {
    "Panadol": ("Paracetamol", "پاراستامول"),
    "TotleVit": ("Multivitamin and mineral supplement", "مکمل ویتامین‌ها و منرال‌ها"),
    "Osteo One": ("Calcium, magnesium, vitamin D3 and zinc", "کلسیم، مگنیزیم، ویتامین دی ۳ و زینک"),
    "Oligo Care": ("Combination supplement", "مکمل ترکیبی"),
    "Ova Care": ("Combination supplement", "مکمل ترکیبی"),
    "Agexi-Clav": ("Amoxicillin and clavulanic acid", "اموکسی‌سیلین و کلاوولانیک اسید"),
    "Agipcin": ("Azithromycin", "ازیترومایسین"),
    "Mercip": ("Ciprofloxacin", "سیپروفلوکساسین"),
    "Rubifer": ("Iron(III) hydroxide polymaltose complex", "کمپلکس هایدروکساید آهن و پولی‌مالتوز"),
    "Moxiget": ("Moxifloxacin", "موکسی‌فلوکساسین"),
    "Leflox": ("Levofloxacin", "لیووفلوکساسین"),
    "Mageston B6": (
        "Potassium magnesium citrate with vitamin B6",
        "سیترات پوتاشیم و مگنیزیم با ویتامین ب ۶",
    ),
    "Amclav": ("Amoxicillin and clavulanate", "اموکسی‌سیلین و کلاوولانات"),
    "Amclav-DS": ("Amoxicillin and clavulanate", "اموکسی‌سیلین و کلاوولانات"),
    "Amclav-Plus": ("Amoxicillin and clavulanate", "اموکسی‌سیلین و کلاوولانات"),
    "Flagyl": ("Metronidazole", "مترونیدازول"),
    "Cran Max": ("Cranberry and ginger extracts", "عصارهٔ کرنبری و زنجبیل"),
    "Nexum": ("Esomeprazole", "ازومپرازول"),
    "Nexum IV": ("Esomeprazole sodium", "ازومپرازول سودیم"),
    "Claritek": ("Clarithromycin", "کلاریترومایسین"),
    "Toni-5": ("Combination formulation", "فرمول ترکیبی"),
    "Nero One Plus": ("Combination supplement", "مکمل ترکیبی"),
    "Tres Orix Forte": (
        "Cyproheptadine orotate, carnitine hydrochloride, lysine hydrochloride and "
        "vitamins B1, B6 and B12",
        "سیپروهپتادین اوروتات، کارنیتین هایدروکلوراید، لایسین هایدروکلوراید "
        "و ویتامین‌های ب ۱، ب ۶ و ب ۱۲",
    ),
    "Oxidil": ("Ceftriaxone", "سفتریاکسون"),
    "Risek": ("Omeprazole", "اومپرازول"),
    "Amlo": ("Amlodipine", "املودیپین"),
    "Neurozin": ("Combination supplement with B vitamins", "مکمل ترکیبی با ویتامین‌های گروه ب"),
    "Pedifen": ("Ibuprofen", "ایبوپروفن"),
}
FA_VITAMINS = {
    "ویتامین A": "ویتامین آ",
    "ویتامین B9": "ویتامین ب ۹",
    "ویتامین B2": "ویتامین ب ۲",
    "ویتامین C": "ویتامین سی",
    "ویتامین D": "ویتامین دی",
    "ویتامین E": "ویتامین ای",
    "ویتامین K": "ویتامین کا",
}


@lru_cache
def label_receipts():
    return json.loads((DATA / "customer_pack_labels.json").read_bytes())


def pack_label(obj):
    source = obj.source_inventory or {}
    if source.get("test_fixture") == "phase2" and "TEST-" + source.get("source_id", "") == obj.sku:
        return label_receipts().get(obj.sku, {})
    return {}


def localized_numbers(text, locale):
    if locale == "en":
        return text
    text = re.sub(r"(?<=\d)\.(?=\d)", "٫", text)
    text = re.sub(r"(?<=\d),(?=\d{3})", "٬", text)
    return text.translate(str.maketrans("0123456789", "۰۱۲۳۴۵۶۷۸۹"))


# Tablet/capsule release mechanism describes the presentation even when a source
# embeds it in a regulatory container hierarchy.
WORDS = {
    "tablet": ("tablet", "tablets", "تابلیت", "ګولۍ"),
    "capsule": ("capsule", "capsules", "کپسول", "کپسول"),
    "softgel": ("softgel", "softgels", "کپسول نرم", "نرم کپسول"),
    "vial": ("vial", "vials", "ویال", "ویال"),
    "bottle": ("bottle", "bottles", "بوتل", "بوتل"),
    "ampoule": ("ampoule", "ampoules", "امپول", "امپول"),
    "sachet": ("sachet", "sachets", "ساشه", "پاکټ"),
    "packet": ("packet", "packets", "پاکت", "پاکټ"),
    "gummy": ("gummy", "gummies", "پاستیل", "ژوول کېدونکې دانې"),
    "patch": ("patch", "patches", "چسپ", "پټۍ"),
    "pouch": ("pouch", "pouches", "پاکت", "پاکټ"),
    "bag": ("bag", "bags", "کیسه", "کڅوړه"),
    "cup": ("cup", "cups", "پیاله", "پیاله"),
    "syringe": ("syringe", "syringes", "سرنج", "سرنج"),
    "strip": ("strip", "strips", "ورق", "پټه"),
    "pack": ("pack", "packs", "بسته", "بسته"),
    "suspension": ("suspension", "suspensions", "سوسپانسیون", "سسپنشن"),
    "drops": ("drops", "drops", "قطره", "څاڅکي"),
    "powder": ("powder", "powders", "پودر", "پوډر"),
    "card": ("administration card", "administration cards", "کارت دارو", "د درملو کارت"),
    "teaspoon": ("tsp", "tsp", "قاشق چای‌خوری", "د چای کاشوغه"),
    "fl oz": ("fl oz", "fl oz", "اونس مایع", "مایع اونس"),
    "delayed-release": ("delayed-release", "delayed-release", "رهش تأخیری", "په ځنډ خوشې کېدونکی"),
    "extended-release": (
        "extended-release",
        "extended-release",
        "رهش طولانی",
        "اوږدمهاله خوشې کېدونکی",
    ),
    "chewable": ("chewable", "chewable", "جویدنی", "ژوول کېدونکی"),
    "gastro-resistant": (
        "gastro-resistant",
        "gastro-resistant",
        "مقاوم به اسید معده",
        "د معدې د تېزابو پر وړاندې مقاوم",
    ),
}


def quantity(number, unit, locale, modifier=""):
    forms = WORDS[unit]
    index = (0 if number == "1" else 1) if locale == "en" else (2 if locale == "fa" else 3)
    label = forms[index]
    if modifier:
        extra = WORDS[modifier][index]
        label = f"{extra} {label}" if locale == "en" else f"{label} {extra}"
    return f"{number} {label}"


def release_modifier(form):
    for text in ("delayed-release", "extended-release", "chewable", "gastro-resistant"):
        if text in form or text.replace("-", " ") in form:
            return text
    return ""


def amount_units(value):
    value = re.sub(r"(?<![\d.])\.(\d)", r"0.\1", value)
    value = re.sub(r"(\d)\s*(mg|mcg|meq|ml|kg|g|iu)\b", r"\1 \2", value, flags=re.I)
    value = re.sub(r"\bml\b", "mL", value, flags=re.I)
    value = re.sub(r"\bmeq\b", "mEq", value, flags=re.I)
    return re.sub(r"\s+", " ", value.strip())


def _units(text, locale):
    if locale == "en":
        return text
    unit_words = {
        "mg": ("م‌گ", "م‌ګ"),
        "mcg": ("میکروگرام", "مایکروګرام"),
        "g": ("گرام", "ګرام"),
        "ml": ("م‌ل", "م‌ل"),
        "iu": ("واحد", "واحد"),
        "meq": ("میلی‌اکی‌والان", "ملي اکوېوالنټ"),
    }
    return re.sub(
        r"\b(mg|mcg|g|mL|IU|mEq)\b",
        lambda m: unit_words[m[0].lower()][locale == "ps"],
        text,
        flags=re.I,
    )


def compact_strength(obj, locale):
    raw = obj.strength
    if obj.sku.startswith("TEST-DSLD-"):
        ingredient = obj.generic_name or ""
        translated = {"fa": obj.generic_name_dari, "ps": obj.generic_name_pashto}.get(locale)
        if ingredient and translated and raw.casefold().startswith(ingredient.casefold() + " "):
            raw = translated + raw[len(ingredient) :]
    value = amount_units(raw)
    value = re.sub(r"(?<=\d)\s+Gram\(s\)", " g", value, flags=re.I)
    # FDA per-one-solid entity declarations ('mg/1') carry no volume.
    value = re.sub(r"\s*/\s*1(?=\s*(?:\+|$))", "", value)
    value = re.sub(r"\s*/\s*", " / ", value)
    value = re.sub(r"(mL)\s+drop$", r"\1", value, flags=re.I)
    for pattern, unit in (
        (r"(?:vegetarian |veggie |liquid veggie )?capsule(?:\(s\)|s)?", "capsule"),
        (r"(?:liquid veggie )?softgel(?:\(s\)|s)?", "softgel"),
        (r"(?:vegetarian )?tablet(?:\(s\)|s)?", "tablet"),
        (r"gummy(?:\(ies\))?", "gummy"),
        (r"teaspoon(?:\(s\)|s)?", "teaspoon"),
        (r"fl\.\s*oz\.", "fl oz"),
    ):
        value = re.sub(
            r"(\d+(?:\.\d+)?)\s+" + pattern,
            lambda m, unit=unit: quantity(m[1], unit, locale),
            value,
            flags=re.I,
        )
    if locale != "en":
        value = re.sub(r"\bDrop\(s\)", "قطره" if locale == "fa" else "څاڅکي", value, flags=re.I)
        value = re.sub(
            r"\bper (tablet|capsule)\b",
            lambda m: ("در هر " if locale == "fa" else "په هر ")
            + WORDS[m[1]][2 if locale == "fa" else 3],
            value,
        )
        value = value.replace(" per ", " در " if locale == "fa" else " په ")
        value = value.replace(" of granules", " گرانول" if locale == "fa" else " ګرانول")
        value = value.replace("% w / v", "٪ وزن بر حجم" if locale == "fa" else "٪ وزن پر حجم")
        for word in ("capsule", "tablet"):
            value = re.sub(
                r"(?<=/ )" + word + r"\b",
                WORDS[word][2 if locale == "fa" else 3],
                value,
                flags=re.I,
            )
    else:
        value = re.sub(r"\bDrop\(s\)", "drops", value, flags=re.I)
    return _units(value, locale)


UNIT_NAMES = {
    "tablets": "tablet",
    "capsules": "capsule",
    "softgels": "softgel",
    "gummies": "gummy",
    "bottles": "bottle",
    "vials": "vial",
    "sachets": "sachet",
    "packets": "packet",
    "packs": "pack",
    "powders": "powder",
    "suspensions": "suspension",
    "ampule": "ampoule",
    "ampoules": "ampoule",
    "ampules": "ampoule",
    "strips": "strip",
    "patches": "patch",
    "administration cards": "card",
    "v-cap": "capsule",
    "vegetable cap": "capsule",
}


def _pack_unit(name):
    cleaned = re.sub(r"\(s\)|\(ies\)", "", name.strip().casefold())
    cleaned = re.sub(
        r"^(?:(?:organic|vegan|vegetable|vegetarian|veggie|coated|liquid) )+"
        r"(?=capsule|tablet|softgel)",
        "",
        cleaned,
    )
    return UNIT_NAMES.get(cleaned, cleaned)


def compact_pack(obj, locale):
    form = obj.dosage_form.name.casefold() if obj.dosage_form else ""
    raw = obj.pack_size.strip()
    if not raw:
        return ""
    modifier = release_modifier(form + " " + raw.casefold())
    # Some source rows assert tablets in the pack of a capsule. Preserve the
    # raw discrepancy on detail, withhold conflicting unit from the card.
    if "capsule" in form and re.search(r"\btablets?\b", raw, re.I):
        return ""
    if "/" not in raw and " in " not in raw.lower():
        text = re.sub(r"^1 pack(?: of)?\s+(?=\d)", "", raw, flags=re.I)
        simple = re.fullmatch(r"(\d+(?:\.\d+)?)\s*(.+)", text)
        if simple:
            count, unit = simple.groups()
            name = _pack_unit(unit)
            if name in WORDS:
                # '1 drops' and '1 suspension' are form-only source descriptions.
                if name in {"suspension", "drops"}:
                    return WORDS[name][0 if locale == "en" else (2 if locale == "fa" else 3)]
                return quantity(
                    count, name, locale, modifier if name in {"capsule", "tablet"} else ""
                )
            if name in {"gram", "grams", "ml", "g", "fluid ounce", "fl. oz."}:
                if name in {"fluid ounce", "fl. oz."}:
                    return quantity(count, "fl oz", locale)
                return _units(count + (" mL" if name == "ml" else " g"), locale)
    if " in " in raw.lower():
        segments = re.split(r"\s+/\s+", raw)
        parts = []
        for segment in segments:
            left = re.split(r"\s+in\s+\d+\s+", segment, maxsplit=1, flags=re.I)[0].strip()
            parsed = re.match(r"^(\d+(?:\.\d+)?)\s+([a-z]+)\b", left, re.I)
            if not parsed:
                continue
            number, unit = parsed.groups()
            unit = _pack_unit(unit)
            if unit in {"ml", "g"}:
                parts.append(_units(amount_units(f"{number} {unit}"), locale))
            elif unit in WORDS and (
                len(segments) == 1 or number != "1" or unit in {"vial", "syringe", "bottle"}
            ):
                parts.append(
                    quantity(
                        number, unit, locale, modifier if unit in {"capsule", "tablet"} else ""
                    )
                )
        if len(parts) > 1 and parts[0] == quantity("1", "bottle", locale):
            parts = parts[1:]
        if parts:
            return " × ".join(parts)
    # Less common source patterns remain explicitly available in their original
    # wording. These exact foreign presentations have manually localized summaries.
    exceptions = {
        "50 capsules / blister": quantity("50", "capsule", locale, modifier),
        "50 tablets / bottle": quantity("50", "tablet", locale, modifier),
        "14 administration cards / carton": quantity("14", "card", locale),
        "10 ampoules × 3 ml": quantity("10", "ampoule", locale) + " × " + _units("3 mL", locale),
        "280 g granules with measuring spoon and indicator paper": _units("280 g", locale),
        "100 ml bottle": _units("100 mL", locale) + " · " + quantity("1", "bottle", locale),
    }
    return exceptions.get(raw.lower(), _units(amount_units(raw), locale))


def compact_title(obj, title, locale):
    concise = {
        "TEST-DSLD-328097": (
            "Alive! Liquid Multivitamin",
            "Alive! مولتی‌ویتامین مایع",
            "Alive! مایع ملټي‌ویټامین",
        ),
        "TEST-NDC-57237-001-14": (
            "Rising Triple Therapy Kit",
            "کیت سه‌دارویی Rising",
            "د Rising درې درملیزه بسته",
        ),
        "TEST-NDC-0363-0837-01": (
            "Walgreens Capsaicin",
            "کپسایسین Walgreens",
            "کېپسایسین Walgreens",
        ),
    }
    if obj.sku in concise:
        return concise[obj.sku][LOCALES.index(locale)]
    if obj.sku.startswith("TEST-DSLD-"):
        title = title.partition(" — ")[2] or title
        if title.startswith("Ionic ") and locale in {"fa", "ps"}:
            suffix = title.removeprefix("Ionic ")
            title = suffix + (" یونی" if locale == "fa" else " آیوني")
    elif title.isupper() and obj.generic_name.casefold() == title.casefold():
        # Sentence case generic labels only; keep official brand casing and abbreviations.
        title = re.sub(
            r"[A-Za-z]+",
            lambda m: m[0]
            if m[0] in {"IV", "USP", "HCl", "B", "D", "C", "ER", "XR", "SR"}
            else m[0].lower(),
            title,
        )
        title = title[:1].upper() + title[1:]
    return title


def customer_retail(obj, image_url_for):
    title = obj.brand_name or obj.generic_name
    names = {
        locale: compact_title(obj, value or title, locale)
        for locale, value in (
            ("en", title),
            ("fa", obj.brand_name_dari),
            ("ps", obj.brand_name_pashto),
        )
    }
    kind, url = retail_image(obj, image_url_for)
    known = pack_label(obj)
    names["fa"] = known.get("title_fa", names["fa"])
    if obj.sku == "TEST-NDC-31722-712-90" and known:
        names["en"] = "Pantoprazole sodium"
    generic = {
        "en": known.get("generic_en", obj.generic_name),
        "fa": known.get("generic_fa", obj.generic_name_dari or obj.generic_name),
        "ps": obj.generic_name_pashto or obj.generic_name,
    }
    source = obj.source_inventory or {}
    workbook = inventory_identities()["records"].get(obj.sku, {})
    inherited = (
        (source.get("original_sku") or source.get("Medicine Code / SKU")) == obj.sku
        and (obj.brand_name, obj.generic_name) == (workbook.get("name"), workbook.get("ingredient"))
        and obj.manufacturer_id
        and obj.manufacturer.name == workbook.get("maker")
        and obj.dosage_form_id
        and obj.dosage_form.name == workbook.get("form")
    )
    if inherited and obj.brand_name in WORKBOOK_INGREDIENTS:
        generic["en"], generic["fa"] = WORKBOOK_INGREDIENTS[obj.brand_name]
    if inherited and obj.brand_name == "Bisleri":
        with_folate = "folic acid" in obj.generic_name.casefold()
        generic["fa"] = "کمپلکس آهن و پولی‌مالتوز" + (" با فولیک اسید" if with_folate else "")
    if inherited and obj.brand_name == "Nexum IV":
        names["fa"] = "نکسوم وریدی"
    if known and obj.sku.startswith("TEST-DSLD-"):
        if generic["en"] == "Combination supplement":
            generic["ps"] = "ګډ خوراکي مکمل"
        for latin, dari in FA_VITAMINS.items():
            generic["fa"] = generic["fa"].replace(latin, dari)
    display = copy(obj) if "display_strength" in known else obj
    if display is not obj:
        display.strength = known["display_strength"]
        display.generic_name = known.get("strength_ingredient_en") or display.generic_name
        display.generic_name_dari = known.get("strength_ingredient_fa") or display.generic_name_dari
        if obj.sku == "TEST-DSLD-23720":
            display.generic_name_pashto = "جست"
    strength = {locale: compact_strength(display, locale) for locale in LOCALES}
    if known and obj.sku == "TEST-DSLD-12457":
        strength["fa"] = "کلسیم ۶۰۰ ملی‌گرام و مگنیزیم ۳۰۰ ملی‌گرام در یک قاشق غذاخوری"
        strength["ps"] = "کلسیم ۶۰۰ ملي ګرامه او مګنیزیم ۳۰۰ ملي ګرامه په یوه خوړنیزه کاشوغه کې"
    if known:
        for latin, dari in FA_VITAMINS.items():
            strength["fa"] = strength["fa"].replace(latin, dari)
    pack = {locale: compact_pack(obj, locale) for locale in LOCALES}
    form = obj.dosage_form
    forms = {
        "en": form.name[:1].upper() + form.name[1:].lower() if form else "",
        "fa": form.name_dari if form else "",
        "ps": form.name_pashto if form else "",
    }
    if form:
        forms["en"] = {
            "AEROSOL, SPRAY": "Aerosol spray",
            "CAPSULE, DELAYED RELEASE": "Delayed-release capsule",
            "CAPSULE, DELAYED RELEASE PELLETS": "Capsule with delayed-release pellets",
            "CAPSULE, EXTENDED RELEASE": "Extended-release capsule",
            "CAPSULE, GELATIN COATED": "Gelatin-coated capsule",
            "INJECTION, POWDER, FOR SOLUTION": "Powder for injection",
            "INJECTION, POWDER, LYOPHILIZED, FOR SOLUTION": "Freeze-dried powder for injection",
            "INJECTION, SOLUTION": "Solution for injection",
            "POWDER, FOR SOLUTION": "Powder for solution",
            "POWDER, FOR SUSPENSION": "Powder for suspension",
            "TABLET, COATED": "Coated tablet",
            "TABLET, DELAYED RELEASE": "Delayed-release tablet",
            "TABLET, EXTENDED RELEASE": "Extended-release tablet",
            "TABLET, FILM COATED": "Film-coated tablet",
            "TABLET, FILM COATED, EXTENDED RELEASE": "Film-coated extended-release tablet",
            "TABLET, SUGAR COATED": "Sugar-coated tablet",
            "Tablet or Pill": "Tablet",
            "Softgel Capsule": "Softgel",
        }.get(form.name, forms["en"])
        if form.name == "Other (e.g. tea bag)":
            forms = dict.fromkeys(LOCALES, "")
        else:
            forms["fa"] = forms["fa"].replace("قرص", "تابلیت") or forms["en"]
            forms["ps"] = forms["ps"] or forms["en"]
    # Some source packs give only the dosage form (for example, "1 suspension").
    # When both fields describe the same known unit, use its shared translation.
    if pack["en"].casefold() == forms["en"].casefold() and pack["en"].casefold() in WORDS:
        for locale in ("fa", "ps"):
            forms[locale] = pack[locale]
    variant = {}
    for locale in LOCALES:
        names[locale] = localized_numbers(names[locale], locale)
        strength[locale] = localized_numbers(strength[locale], locale)
        pack[locale] = localized_numbers(pack[locale], locale)
        if locale == "fa":
            strength[locale] = strength[locale].replace("م‌گ", "ملی‌گرام").replace("م‌ل", "میلی‌لیتر")
            pack[locale] = pack[locale].replace("م‌گ", "ملی‌گرام").replace("م‌ل", "میلی‌لیتر")
        form_name = forms[locale]
        size = pack[locale]
        amount = strength[locale]
        if not amount and obj.sku in {"MED-0037", "MED-0038"}:
            amount = {
                "en": "Strength unverified",
                "fa": "مقدار دوا تأیید نشده",
                "ps": "قوت نه دی تایید شوی",
            }[locale]
        # A package unit usually already identifies the form.
        repeated = form_name and form_name.casefold() in size.casefold()
        variant[locale] = " · ".join(
            dict.fromkeys(v for v in (amount, "" if repeated else form_name, size) if v)
        )
        if inherited and obj.sku in {"MED-0041", "MED-0042"}:
            ref = {"en": "Pack ref.", "fa": "کد بسته", "ps": "د بستې کوډ"}[locale]
            variant[locale] += " · " + ref + " " + localized_numbers(obj.sku[-4:], locale)
    descriptions = {"en": obj.description, "fa": obj.description_dari, "ps": obj.description_pashto}
    if (
        source.get("test_fixture")
        or source.get("original_sku")
        or source.get("Medicine Code / SKU")
    ):
        descriptions = dict.fromkeys(LOCALES, "")
    storage = {locale: "" for locale in LOCALES}
    use = {locale: "" for locale in LOCALES}
    if inherited and obj.sku == "MED-0037" and obj.strength.replace(" ", "").lower() == "40mg":
        descriptions.update(
            en="Each pack contains one 40 mg vial and 5 mL of diluent.",
            fa="هر بسته یک ویال ۴۰ ملی‌گرامی و ۵ میلی‌لیتر محلول رقیق‌کننده دارد.",
        )
        storage["en"] = "Keep below 25 °C and protect from sunlight and moisture."
        storage["fa"] = "در دمای کمتر از ۲۵ درجۀ سانتی‌گراد و دور از نور آفتاب و رطوبت نگهداری شود."
    if known and obj.sku == "TEST-DSLD-23720":
        descriptions.update(
            en="Each capsule contains 15 mg of zinc and 100 mg of vitamin C.",
            fa="هر کپسول ۱۵ ملی‌گرام زینک و ۱۰۰ ملی‌گرام ویتامین سی دارد.",
        )
    if known and obj.sku == "TEST-DSLD-305605":
        descriptions.update(
            en="Ground cardamom in a 227 g pack.", fa="هیل میده‌شده در بستهٔ ۲۲۷ گرامی."
        )
    sized = bool(url and "?size=detail" in url)
    return {
        "name": names,
        "generic_name": generic,
        "strength": strength,
        "pack": pack,
        "form": forms,
        "description": descriptions,
        "storage": storage,
        "use": use,
        "variant_label": variant,
        "image_kind": kind,
        "image_url": url,
        "thumbnail_url": url.replace("?size=detail", "?size=thumbnail") if sized else url,
        "detail_image_url": url,
        "curated": bool(
            url
            and obj.sku in CURATED_SKUS
            and (
                demo_purchase_mode(obj) == "standard"
                or dispensing_status(obj) == "non_prescription"
            )
        ),
        "related_skus": [],  # No independently reviewed cross-sell relationships in this source.
    }
