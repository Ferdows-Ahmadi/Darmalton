from django.db import migrations, models


class Migration(migrations.Migration):
    dependencies = [
        ("commerce", "0003_address_location_and_instructions"),
    ]

    operations = [
        migrations.AddField(
            model_name="cartitem",
            name="pricing_baseline",
            field=models.JSONField(blank=True, default=dict),
        ),
        migrations.AddField(
            model_name="orderitem",
            name="pricing_snapshot",
            field=models.JSONField(blank=True, null=True),
        ),
    ]
