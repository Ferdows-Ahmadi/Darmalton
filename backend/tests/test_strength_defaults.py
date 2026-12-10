from dataclasses import replace
from decimal import Decimal

import pytest

from catalog.strength_defaults import (
    StrengthCandidate,
    choose_browsing_default,
    normalize_strength,
)


def candidate(sku_id, strength, **kwargs):
    return StrengthCandidate(
        sku_id,
        strength,
        kwargs.pop("ingredient_keys", ("ingredient-reviewed-id",)),
        kwargs.pop("form_key", "tablet"),
        kwargs.pop("route_key", "oral"),
        **{"verified": True, **kwargs},
    )


@pytest.mark.parametrize(
    ("text", "value", "dimension"),
    [
        ("0.5 g", "500", "mass_mg"),
        ("500 micrograms", "0.500", "mass_mg"),
        ("500 µg", "0.500", "mass_mg"),
        ("500 μg", "0.500", "mass_mg"),
        ("500µg", "0.500", "mass_mg"),
        ("250 mg/5 mL", "50", "mass_mg_per_ml"),
        ("0.25 g / 0.005 L", "50", "mass_mg_per_ml"),
        ("10mg/g", "0.01", "mass_mg_per_mg"),
        ("1000 IU", "1000", "activity_iu"),
    ],
)
def test_explicit_strength_units_normalize_without_float_rounding(text, value, dimension):
    result = normalize_strength(text)
    assert result.value == Decimal(value)
    assert result.dimension == dimension


@pytest.mark.parametrize(
    "text",
    [
        "",
        "unknown",
        "500",
        "5%",
        "5-10 mg",
        "500/125 mg",
        "500 mg + 125 mg",
        "0 mg",
        "10 mg/0 ml",
        "1,000 mg",
        "20 tablets",
        "1 mg/tablet",
        "NaN mg",
        "-5 mg",
    ],
)
def test_ambiguous_or_nonpositive_strengths_are_unresolved(text):
    assert normalize_strength(text) is None


def test_lowest_numeric_strength_not_lexical_order_or_cheapest():
    # Prices intentionally cannot be passed to this service.
    decision = choose_browsing_default((candidate("100", "100 mg"), candidate("20", "20mg")))
    assert decision.sku_id == "20"
    assert decision.normalized_strength == Decimal("20")


def test_compatible_liquid_concentrations_compare_across_denominator_sizes():
    decision = choose_browsing_default(
        (candidate("high", "250mg/5ml"), candidate("low", "20mg/ml"))
    )
    assert decision.sku_id == "low"


@pytest.mark.parametrize(
    "other",
    [
        candidate("other", "10mg", ingredient_keys=("other-ingredient",)),
        candidate("other", "10mg", form_key="capsule"),
        candidate("other", "10mg", route_key="intravenous"),
    ],
)
def test_incompatible_ingredients_forms_and_routes_never_choose(other):
    decision = choose_browsing_default((candidate("base", "20mg"), other))
    assert decision.sku_id is None
    assert decision.reason == "incompatible_ingredient_form_or_route"


@pytest.mark.parametrize("strength", ["20mg/ml", "20mg/g", "20IU"])
def test_incompatible_denominators_or_activity_never_compare_with_mass(strength):
    result = choose_browsing_default((candidate("base", "20mg"), candidate("other", strength)))
    assert result.sku_id is None
    assert result.reason == "incompatible_strength_dimensions"


@pytest.mark.parametrize(
    "other",
    [
        candidate("other", "5mg", verified=False),
        candidate("other", "5mg", ingredient_keys=()),
        candidate("other", "5mg", ingredient_keys=("a", "b")),
        candidate("other", "5mg", route_key=""),
        candidate("other", "Not recorded"),
    ],
)
def test_missing_review_identity_and_unknown_strength_require_admin(other):
    assert choose_browsing_default((candidate("base", "20mg"), other)).sku_id is None


def test_equal_strength_different_packs_require_explicit_admin_selection():
    items = (candidate("pack30", "0.5g"), candidate("pack60", "500mg"))
    assert choose_browsing_default(items).reason == "lowest_strength_multiple_skus"
    assert choose_browsing_default(items, preferred_sku_id="pack60").sku_id == "pack60"


def test_admin_cannot_silently_choose_higher_strength_or_nonmember():
    items = (candidate("low", "20mg"), candidate("high", "100mg"))
    for preferred in ("high", "missing"):
        result = choose_browsing_default(items, preferred_sku_id=preferred)
        assert result.sku_id is None
        assert result.reason == "administrative_default_is_not_lowest"


def test_empty_and_duplicate_families_are_not_arbitrarily_resolved():
    assert choose_browsing_default(()).reason == "empty_family"
    item = candidate("same", "20mg")
    assert choose_browsing_default((item, replace(item, strength="50mg"))).sku_id is None
