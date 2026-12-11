import pytest

from catalog.models import Category, Medicine

pytestmark = pytest.mark.django_db


def test_collections_preserve_exact_category_membership_and_prescription_flags(
    api_client, medicine
):
    for number, (slug, rx) in enumerate(
        (
            ("iron-supplement", True),
            ("iron-supplements", False),
            ("dietary-supplement", False),
            ("pain-relief", True),
        )
    ):
        category = Category.objects.create(slug=slug, name=slug)
        Medicine.objects.create(
            sku=f"COLLECTION-{number}",
            brand_name=f"Item {number}",
            category=category,
            prescription_required=rx,
            dosage_form=medicine.dosage_form,
        )
    # A similar product name cannot assign a product to a clinical category.
    medicine.brand_name = "Iron supplement"
    medicine.save(update_fields=["brand_name"])

    def products(collection):
        response = api_client.get(
            "/api/v1/medicines/", {"collection": collection, "family_listing": "true"}
        )
        assert response.status_code == 200
        return {
            sku["sku"]: sku["prescription_required"]
            for row in response.data["results"]
            for sku in row["family_variants"]
        }

    assert products("iron-supplements") == {"COLLECTION-0": True, "COLLECTION-1": False}
    assert products("daily-supplements") == {
        "COLLECTION-0": True,
        "COLLECTION-1": False,
        "COLLECTION-2": False,
    }
    assert products("everyday-care") == {"COLLECTION-2": False}
    assert api_client.get("/api/v1/medicines/", {"collection": "unknown"}).status_code == 400
