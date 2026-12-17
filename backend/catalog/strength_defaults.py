"""Conservative, price-independent browsing defaults for verified SKU families.

This module does not infer ingredient, route, form, or verification from a product
name. Callers must supply those identities from reviewed catalogue fields. It is
intentionally not connected to public listings until those fields exist.
"""

import re
from dataclasses import dataclass
from decimal import Decimal


@dataclass(frozen=True)
class StrengthCandidate:
    sku_id: str
    strength: str
    ingredient_keys: tuple[str, ...]
    form_key: str
    route_key: str
    verified: bool = False


@dataclass(frozen=True)
class DefaultDecision:
    sku_id: str | None
    reason: str
    normalized_strength: Decimal | None = None
    dimension: str | None = None


@dataclass(frozen=True)
class NormalizedStrength:
    value: Decimal
    dimension: str


_NUMBER = r"(?:[0-9]+(?:\.[0-9]+)?|\.[0-9]+)"
_STRENGTH = re.compile(
    rf"^\s*(?P<amount>{_NUMBER})\s*(?P<unit>mcg|mg|g|iu)"
    rf"\s*(?:/\s*(?P<denominator>{_NUMBER})?\s*(?P<denominator_unit>ml|l|g))?\s*$",
    re.IGNORECASE,
)
_MASS_MG = {"mcg": Decimal("0.001"), "mg": Decimal("1"), "g": Decimal("1000")}
_VOLUME_ML = {"ml": Decimal("1"), "l": Decimal("1000")}


def normalize_strength(value: str) -> NormalizedStrength | None:
    """Normalize explicit single-ingredient mass/IU strengths without guessing.

    Combination strengths, percentages, ranges, bare numbers, pack counts and
    unspecified units remain unresolved. Mass per volume and mass per mass are
    different dimensions. IU are never converted to mass.
    """
    value = value.replace("\u00b5", "u").replace("\u03bc", "u").casefold()
    value = re.sub(r"(?<=[0-9])\s*ug\b", "mcg", value)
    value = re.sub(r"\b(?:micrograms?|ug)\b", "mcg", value)
    value = re.sub(r"\bmilligrams?\b", "mg", value)
    value = re.sub(r"\bgrams?\b", "g", value)
    match = _STRENGTH.fullmatch(value)
    if not match:
        return None
    amount = Decimal(match["amount"])
    if amount <= 0:
        return None
    unit = match["unit"].lower()
    dimension = "activity_iu" if unit == "iu" else "mass_mg"
    amount *= Decimal("1") if unit == "iu" else _MASS_MG[unit]
    denominator_unit = match["denominator_unit"]
    if denominator_unit:
        denominator_unit = denominator_unit.lower()
        denominator = Decimal(match["denominator"] or "1")
        if denominator <= 0:
            return None
        if denominator_unit in _VOLUME_ML:
            denominator *= _VOLUME_ML[denominator_unit]
            dimension += "_per_ml"
        else:
            denominator *= _MASS_MG[denominator_unit]
            dimension += "_per_mg"
        amount /= denominator
    return NormalizedStrength(value=amount, dimension=dimension)


def _key(value: str) -> str:
    return value.strip().casefold()


def choose_browsing_default(
    candidates: tuple[StrengthCandidate, ...], *, preferred_sku_id: str | None = None
) -> DefaultDecision:
    """Choose the unique lowest comparable strength, never the lowest price.

    An explicit administrator-selected SKU may break an equal-strength tie. It
    cannot override a lower strength, missing review, or incompatible identities.
    Every unresolved decision deliberately contains no SKU or price surrogate.
    """
    if not candidates:
        return DefaultDecision(None, "empty_family")
    if len({item.sku_id for item in candidates}) != len(candidates):
        return DefaultDecision(None, "duplicate_sku_identity")
    if any(not item.sku_id.strip() or not item.verified for item in candidates):
        return DefaultDecision(None, "review_required")
    if any(
        len(item.ingredient_keys) != 1
        or not _key(item.ingredient_keys[0])
        or not _key(item.form_key)
        or not _key(item.route_key)
        for item in candidates
    ):
        return DefaultDecision(None, "missing_or_combination_identity")
    identities = {
        (_key(item.ingredient_keys[0]), _key(item.form_key), _key(item.route_key))
        for item in candidates
    }
    if len(identities) != 1:
        return DefaultDecision(None, "incompatible_ingredient_form_or_route")
    strengths = [normalize_strength(item.strength) for item in candidates]
    if any(value is None for value in strengths):
        return DefaultDecision(None, "unresolved_strength")
    # The guard above establishes that every candidate has a parsed strength.
    parsed = [value for value in strengths if value is not None]
    if len({value.dimension for value in parsed}) != 1:
        return DefaultDecision(None, "incompatible_strength_dimensions")
    lowest = min(value.value for value in parsed)
    eligible = [
        item.sku_id for item, value in zip(candidates, parsed, strict=True) if value.value == lowest
    ]
    if preferred_sku_id is not None:
        if preferred_sku_id not in eligible:
            return DefaultDecision(None, "administrative_default_is_not_lowest")
        selected = preferred_sku_id
    elif len(eligible) == 1:
        selected = eligible[0]
    else:
        return DefaultDecision(None, "lowest_strength_multiple_skus")
    return DefaultDecision(selected, "lowest_verified_strength", lowest, parsed[0].dimension)
