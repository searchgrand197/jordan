from django.db import migrations, models


class Migration(migrations.Migration):

    dependencies = [
        ("products", "0011_alter_product_code_alter_product_created_at_and_more"),
    ]

    operations = [
        migrations.AddField(
            model_name="product",
            name="hsn_code",
            field=models.CharField(blank=True, help_text="HSN / SAC code printed on tax invoices", max_length=16),
        ),
        migrations.AddField(
            model_name="product",
            name="gst_rate",
            field=models.DecimalField(
                decimal_places=2,
                default=0,
                help_text="GST % for this item. 0 = use shop default GST rate.",
                max_digits=5,
            ),
        ),
    ]
