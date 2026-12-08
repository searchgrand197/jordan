from decimal import Decimal

from django.db import models
from django.utils import timezone

from accounts.models import Organization
from core.gst import money, resolve_line_gst_rate, split_cgst_sgst, split_inclusive
from core.managers import TenantManager
from core.utils import update_product_stock
from customers.models import Customer
from products.models import Product


class Bill(models.Model):
    organization = models.ForeignKey(
        Organization, on_delete=models.CASCADE, related_name="bills", null=True, blank=True
    )
    PAYMENT_MODES = [
        ("cash", "Cash"),
        ("upi", "UPI"),
        ("credit", "Credit"),
        ("partial", "Partial"),
        ("mixed", "Mixed"),
    ]

    bill_number = models.CharField(max_length=30, editable=True)
    customer = models.ForeignKey(Customer, on_delete=models.PROTECT, related_name="bills")
    subtotal = models.DecimalField(max_digits=12, decimal_places=2, default=0)
    discount_amount = models.DecimalField(max_digits=12, decimal_places=2, default=0)
    discount_percent = models.DecimalField(max_digits=5, decimal_places=2, default=0)
    taxable_amount = models.DecimalField(max_digits=12, decimal_places=2, default=0)
    gst_amount = models.DecimalField(max_digits=12, decimal_places=2, default=0)
    gst_rate = models.DecimalField(max_digits=5, decimal_places=2, default=0)
    cgst_amount = models.DecimalField(max_digits=12, decimal_places=2, default=0)
    sgst_amount = models.DecimalField(max_digits=12, decimal_places=2, default=0)
    igst_amount = models.DecimalField(max_digits=12, decimal_places=2, default=0)
    is_interstate = models.BooleanField(default=False)
    round_off = models.DecimalField(max_digits=8, decimal_places=2, default=0)
    total = models.DecimalField(max_digits=12, decimal_places=2, default=0)
    paid_amount = models.DecimalField(max_digits=12, decimal_places=2, default=0)
    payment_mode = models.CharField(max_length=20, choices=PAYMENT_MODES, default="cash")
    total_cost = models.DecimalField(max_digits=12, decimal_places=2, default=0)
    total_profit = models.DecimalField(max_digits=12, decimal_places=2, default=0)
    notes = models.TextField(blank=True)
    bill_type = models.CharField(
        max_length=10,
        choices=[("party", "Party / Ledger"), ("simple", "Simple Customer")],
        default="party",
    )
    is_cancelled = models.BooleanField(default=False)
    created_at = models.DateTimeField(default=timezone.now)
    updated_at = models.DateTimeField(default=timezone.now)

    objects = TenantManager()
    all_objects = models.Manager()

    class Meta:
        ordering = ["-created_at"]
        unique_together = [["organization", "bill_number"]]
        verbose_name = "Customer Bill"
        verbose_name_plural = "Customer Bills"

    def save(self, *args, **kwargs):
        if not self.bill_number:
            from business.models import BusinessSettings

            prefix = BusinessSettings.load(self.organization).invoice_prefix or "BILL"
            last = (
                Bill.all_objects.filter(organization=self.organization, bill_number__startswith=prefix)
                .order_by("-id")
                .first()
            )
            if last:
                try:
                    num = int(last.bill_number.split("-")[-1])
                except ValueError:
                    num = 0
            else:
                num = 0
            self.bill_number = f"{prefix}-{num + 1:04d}"
        super().save(*args, **kwargs)

    def recalculate(self):
        from business.models import BusinessSettings

        items = list(BillItem.objects.filter(bill=self).select_related("product"))
        settings = BusinessSettings.load(self.organization)
        gst_on = bool(settings.gst_enabled)

        self.subtotal = money(sum((i.amount for i in items), Decimal("0")))
        self.total_cost = money(sum((i.cost_amount for i in items), Decimal("0")))
        if self.discount_percent and self.discount_percent > 0:
            after_discount = money(
                self.subtotal * (Decimal("1") - Decimal(str(self.discount_percent)) / Decimal("100"))
            )
        else:
            after_discount = money(self.subtotal - self.discount_amount)
        if after_discount < 0:
            after_discount = money(0)

        # Discount reduces the inclusive total first; GST is reverse-extracted from the result.
        if gst_on and items:
            ratio = (after_discount / self.subtotal) if self.subtotal > 0 else Decimal("0")
            taxable_total = money(0)
            gst_total = money(0)
            rate_samples = []
            for item in items:
                line_after = money(item.amount * ratio)
                line_taxable, line_gst = split_inclusive(line_after, item.gst_rate)
                taxable_total += line_taxable
                gst_total += line_gst
                if item.gst_rate:
                    rate_samples.append(Decimal(str(item.gst_rate)))
            self.taxable_amount = taxable_total
            self.gst_amount = gst_total
            self.gst_rate = money(sum(rate_samples) / len(rate_samples)) if rate_samples else money(
                settings.default_gst_rate or 0
            )
            cgst, sgst, igst = split_cgst_sgst(gst_total, interstate=self.is_interstate)
            self.cgst_amount = cgst
            self.sgst_amount = sgst
            self.igst_amount = igst
        else:
            self.taxable_amount = after_discount
            self.gst_amount = money(0)
            self.gst_rate = money(0)
            self.cgst_amount = money(0)
            self.sgst_amount = money(0)
            self.igst_amount = money(0)

        # Inclusive pricing: grand total stays the discounted inclusive amount (+ round off).
        self.total = money(after_discount + self.round_off)
        self.total_profit = money(self.total - self.total_cost)
        self.updated_at = timezone.now()
        self.save(
            update_fields=[
                "subtotal",
                "total_cost",
                "total_profit",
                "taxable_amount",
                "gst_amount",
                "gst_rate",
                "cgst_amount",
                "sgst_amount",
                "igst_amount",
                "total",
                "updated_at",
            ]
        )


class BillItem(models.Model):
    bill = models.ForeignKey(Bill, on_delete=models.CASCADE, related_name="items")
    product = models.ForeignKey(Product, on_delete=models.PROTECT)
    quantity = models.PositiveIntegerField()
    rate = models.DecimalField(max_digits=10, decimal_places=2)
    purchase_rate = models.DecimalField(max_digits=10, decimal_places=2, default=0)
    amount = models.DecimalField(max_digits=12, decimal_places=2)
    cost_amount = models.DecimalField(max_digits=12, decimal_places=2, default=0)
    profit = models.DecimalField(max_digits=12, decimal_places=2, default=0)
    hsn_code = models.CharField(max_length=16, blank=True)
    gst_rate = models.DecimalField(max_digits=5, decimal_places=2, default=0)
    taxable_amount = models.DecimalField(max_digits=12, decimal_places=2, default=0)
    gst_amount = models.DecimalField(max_digits=12, decimal_places=2, default=0)

    class Meta:
        verbose_name = "Bill Item"
        verbose_name_plural = "Bill Items"

    def save(self, *args, **kwargs):
        from business.models import BusinessSettings

        self.amount = money(Decimal(self.quantity) * self.rate)
        self.purchase_rate = self.product.purchase_price
        self.cost_amount = money(Decimal(self.quantity) * self.purchase_rate)
        self.profit = money(self.amount - self.cost_amount)
        settings = BusinessSettings.load(self.bill.organization)
        self.hsn_code = (getattr(self.product, "hsn_code", "") or "").strip() or (
            getattr(self.product, "code", "") or ""
        )
        self.gst_rate = resolve_line_gst_rate(self.product, settings) if settings.gst_enabled else money(0)
        taxable, gst_amt = split_inclusive(self.amount, self.gst_rate) if settings.gst_enabled else (self.amount, money(0))
        self.taxable_amount = taxable
        self.gst_amount = gst_amt
        is_new = self.pk is None
        super().save(*args, **kwargs)
        if is_new:
            update_product_stock(
                self.product,
                -self.quantity,
                movement_type="sale",
                reference_id=self.bill_id,
                reference_label=self.bill.bill_number,
                notes=f"Sale — {self.bill.bill_number}",
            )
        self.bill.recalculate()
