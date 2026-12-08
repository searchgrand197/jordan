from django.db import migrations, models


class Migration(migrations.Migration):

    dependencies = [
        ("billing", "0005_alter_bill_bill_number_alter_bill_created_at_and_more"),
    ]

    operations = [
        migrations.AddField(
            model_name="bill",
            name="taxable_amount",
            field=models.DecimalField(decimal_places=2, default=0, max_digits=12),
        ),
        migrations.AddField(
            model_name="bill",
            name="cgst_amount",
            field=models.DecimalField(decimal_places=2, default=0, max_digits=12),
        ),
        migrations.AddField(
            model_name="bill",
            name="sgst_amount",
            field=models.DecimalField(decimal_places=2, default=0, max_digits=12),
        ),
        migrations.AddField(
            model_name="bill",
            name="igst_amount",
            field=models.DecimalField(decimal_places=2, default=0, max_digits=12),
        ),
        migrations.AddField(
            model_name="bill",
            name="is_interstate",
            field=models.BooleanField(default=False),
        ),
        migrations.AddField(
            model_name="billitem",
            name="hsn_code",
            field=models.CharField(blank=True, max_length=16),
        ),
        migrations.AddField(
            model_name="billitem",
            name="gst_rate",
            field=models.DecimalField(decimal_places=2, default=0, max_digits=5),
        ),
        migrations.AddField(
            model_name="billitem",
            name="taxable_amount",
            field=models.DecimalField(decimal_places=2, default=0, max_digits=12),
        ),
        migrations.AddField(
            model_name="billitem",
            name="gst_amount",
            field=models.DecimalField(decimal_places=2, default=0, max_digits=12),
        ),
    ]
