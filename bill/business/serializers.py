from rest_framework import serializers

from core.gst import is_valid_gstin, normalize_gstin

from .models import BusinessSettings


class BusinessSettingsSerializer(serializers.ModelSerializer):
    class Meta:
        model = BusinessSettings
        fields = [
            "id",
            "owner_name",
            "business_name",
            "logo",
            "address",
            "phone",
            "factory_details",
            "email",
            "gst_number",
            "invoice_prefix",
            "invoice_footer",
            "gst_enabled",
            "default_gst_rate",
            "gst_interstate_default",
            "dark_mode",
            "auto_backup",
            "home_title",
            "home_subtitle",
            "wholesale_option_title",
            "wholesale_option_desc",
            "customer_option_title",
            "customer_option_desc",
            "setup_completed",
            "updated_at",
        ]
        read_only_fields = ["setup_completed"]

    def validate_gst_number(self, value):
        gstin = normalize_gstin(value)
        if gstin and not is_valid_gstin(gstin):
            raise serializers.ValidationError(
                "Enter a valid 15-character GSTIN (e.g. 07AAAAA0000A1Z5)."
            )
        return gstin

    def validate_default_gst_rate(self, value):
        if value is None:
            return value
        if value < 0 or value > 40:
            raise serializers.ValidationError("GST rate must be between 0 and 40.")
        return value
