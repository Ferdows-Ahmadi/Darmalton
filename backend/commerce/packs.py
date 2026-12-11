from django.urls import reverse

from catalog.customer_identity import customer_copy
from catalog.retail import customer_retail


def customer_pack(medicine):
    """Freeze customer-facing exact SKU labels and the reviewed public image path."""
    medicine = customer_copy(medicine)
    retail = customer_retail(
        medicine, lambda image: reverse("medicine-image-content", kwargs={"pk": image.pk})
    )
    return {
        "sku": medicine.sku,
        "name_en": retail["name"]["en"],
        "name_fa": retail["name"]["fa"],
        "name_ps": retail["name"]["ps"],
        "strength": retail["strength"]["en"],
        "strength_fa": retail["strength"]["fa"],
        "strength_ps": retail["strength"]["ps"],
        "pack_size": retail["pack"]["en"],
        "pack_size_fa": retail["pack"]["fa"],
        "pack_size_ps": retail["pack"]["ps"],
        "dosage_form": retail["form"]["en"],
        "dosage_form_fa": retail["form"]["fa"],
        "dosage_form_ps": retail["form"]["ps"],
        "thumbnail_url": retail.get("thumbnail_url") or retail["image_url"],
    }
