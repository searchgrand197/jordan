from decimal import Decimal

from django.db import migrations, models


def enable_gst_for_existing_shops(apps, schema_editor):
    BusinessSettings = apps.get_model("business", "BusinessSettings")
    for row in BusinessSettings.objects.all():
        changed = False
        if not row.gst_enabled:
            row.gst_enabled = True
            changed = True
        if row.default_gst_rate in (None, 0, Decimal("0"), Decimal("0.00")):
            row.default_gst_rate = Decimal("5.00")
            changed = True
        if not row.invoice_prefix or row.invoice_prefix == "BILL":
            row.invoice_prefix = "INV"
            changed = True
        if changed:
            row.save()


class Migration(migrations.Migration):

    dependencies = [
        ("business", "0010_merge_20260919_1202"),
    ]

    operations = [
        migrations.AddField(
            model_name="businesssettings",
            name="gst_interstate_default",
            field=models.BooleanField(
                default=False,
                help_text="If on, new bills use IGST instead of CGST+SGST (inter-state supply).",
            ),
        ),
        migrations.AlterField(
            model_name="businesssettings",
            name="gst_enabled",
            field=models.BooleanField(
                default=True,
                help_text="When on, bills become Tax Invoices with taxable value and CGST/SGST (or IGST).",
            ),
        ),
        migrations.AlterField(
            model_name="businesssettings",
            name="default_gst_rate",
            field=models.DecimalField(
                decimal_places=2,
                default=5,
                help_text="Default GST % used when a product has no GST rate (common apparel slab: 5%).",
                max_digits=5,
            ),
        ),
        migrations.AlterField(
            model_name="businesssettings",
            name="invoice_prefix",
            field=models.CharField(default="INV", max_length=10),
        ),
        migrations.AlterField(
            model_name="businesssettings",
            name="gst_number",
            field=models.CharField(blank=True, help_text="Shop GSTIN (15 characters)", max_length=20),
        ),
        migrations.AlterField(
            model_name="businesssettings",
            name="invoice_footer",
            field=models.TextField(
                blank=True,
                default="Thank you for shopping at Jordan Fashion Hub.\nAll prices are inclusive of GST unless stated otherwise.",
            ),
        ),
        migrations.RunPython(enable_gst_for_existing_shops, migrations.RunPython.noop),
    ]
