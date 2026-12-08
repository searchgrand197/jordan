from decimal import Decimal

from django.conf import settings
from django.contrib.auth import get_user_model
from django.core.management.base import BaseCommand
from django.utils import timezone

User = get_user_model()

MIN_PRODUCTS = 80

CATEGORIES = [
    "Lips",
    "Face",
    "Eyes",
    "Skincare",
    "Haircare",
    "Body Care",
    "Nail Care",
    "Fragrance",
    "Tools & Accessories",
    "Kits & Combos",
]

# name, category, brand, unit, purchase, sale, stock, hsn, gst_rate
BEAUTY_ITEMS = [
    ("Matte Liquid Lipstick - Ruby Rush", "Lips", "Jordan Beauty", "Pc", 180, 349, 60, "3304", 18),
    ("Matte Liquid Lipstick - Nude Bloom", "Lips", "Jordan Beauty", "Pc", 180, 349, 55, "3304", 18),
    ("Matte Liquid Lipstick - Berry Crush", "Lips", "Jordan Beauty", "Pc", 180, 349, 50, "3304", 18),
    ("Cream Lipstick - Soft Rose", "Lips", "Jordan Beauty", "Pc", 120, 249, 70, "3304", 18),
    ("Cream Lipstick - Coral Kiss", "Lips", "Jordan Beauty", "Pc", 120, 249, 65, "3304", 18),
    ("Lip Gloss - Crystal Shine", "Lips", "Jordan Beauty", "Pc", 90, 199, 80, "3304", 18),
    ("Lip Balm SPF15 - Cherry", "Lips", "Jordan Beauty", "Pc", 45, 99, 120, "3304", 18),
    ("Lip Liner Pencil - Deep Red", "Lips", "Jordan Beauty", "Pc", 55, 129, 90, "3304", 18),
    ("Lip Tint - Peach Crush", "Lips", "Jordan Beauty", "Pc", 70, 159, 75, "3304", 18),
    ("Lip Oil - Honey Glow", "Lips", "Jordan Beauty", "Pc", 95, 199, 60, "3304", 18),
    ("Foundation Stick - Ivory", "Face", "Jordan Beauty", "Pc", 220, 449, 40, "3304", 18),
    ("Foundation Stick - Beige", "Face", "Jordan Beauty", "Pc", 220, 449, 45, "3304", 18),
    ("Foundation Stick - Sand", "Face", "Jordan Beauty", "Pc", 220, 449, 40, "3304", 18),
    ("Compact Powder - Natural", "Face", "Jordan Beauty", "Pc", 140, 299, 55, "3304", 18),
    ("Loose Setting Powder", "Face", "Jordan Beauty", "Pc", 160, 349, 50, "3304", 18),
    ("Blush Compact - Soft Pink", "Face", "Jordan Beauty", "Pc", 110, 249, 60, "3304", 18),
    ("Blush Compact - Warm Peach", "Face", "Jordan Beauty", "Pc", 110, 249, 55, "3304", 18),
    ("Highlighter Palette - Glow", "Face", "Jordan Beauty", "Pc", 180, 399, 40, "3304", 18),
    ("Contour Stick - Soft Sculpt", "Face", "Jordan Beauty", "Pc", 150, 329, 45, "3304", 18),
    ("BB Cream SPF30 - Light", "Face", "Jordan Beauty", "Pc", 130, 279, 50, "3304", 18),
    ("BB Cream SPF30 - Medium", "Face", "Jordan Beauty", "Pc", 130, 279, 50, "3304", 18),
    ("Face Primer - Pore Blur", "Face", "Jordan Beauty", "Pc", 160, 349, 40, "3304", 18),
    ("Setting Spray - Matte Finish", "Face", "Jordan Beauty", "Pc", 140, 299, 45, "3304", 18),
    ("Kajal Pencil - Intense Black", "Eyes", "Jordan Beauty", "Pc", 40, 99, 150, "3304", 18),
    ("Kajal Pencil - Brown Soft", "Eyes", "Jordan Beauty", "Pc", 40, 99, 120, "3304", 18),
    ("Eyeliner Pen - Waterproof", "Eyes", "Jordan Beauty", "Pc", 80, 179, 90, "3304", 18),
    ("Mascara - Volume Curl", "Eyes", "Jordan Beauty", "Pc", 120, 249, 70, "3304", 18),
    ("Eyeshadow Palette - Nude 9", "Eyes", "Jordan Beauty", "Pc", 220, 499, 35, "3304", 18),
    ("Eyeshadow Palette - Smoky 9", "Eyes", "Jordan Beauty", "Pc", 220, 499, 30, "3304", 18),
    ("Eyebrow Pencil - Soft Brown", "Eyes", "Jordan Beauty", "Pc", 60, 149, 80, "3304", 18),
    ("False Lashes - Natural", "Eyes", "Jordan Beauty", "Pair", 50, 129, 60, "3304", 18),
    ("Eye Primer", "Eyes", "Jordan Beauty", "Pc", 90, 199, 40, "3304", 18),
    ("Vitamin C Face Serum 30ml", "Skincare", "Jordan Beauty", "Pc", 180, 399, 50, "3304", 18),
    ("Hyaluronic Acid Serum 30ml", "Skincare", "Jordan Beauty", "Pc", 170, 379, 45, "3304", 18),
    ("Niacinamide 10% Serum 30ml", "Skincare", "Jordan Beauty", "Pc", 160, 349, 50, "3304", 18),
    ("Gentle Foaming Face Wash", "Skincare", "Jordan Beauty", "Pc", 90, 199, 80, "3304", 18),
    ("Rose Water Toner 100ml", "Skincare", "Jordan Beauty", "Pc", 70, 159, 70, "3304", 18),
    ("Aloe Vera Gel 150ml", "Skincare", "Jordan Beauty", "Pc", 60, 149, 90, "3304", 18),
    ("Day Cream SPF25", "Skincare", "Jordan Beauty", "Pc", 140, 299, 55, "3304", 18),
    ("Night Repair Cream", "Skincare", "Jordan Beauty", "Pc", 160, 349, 50, "3304", 18),
    ("Under Eye Cream", "Skincare", "Jordan Beauty", "Pc", 120, 269, 45, "3304", 18),
    ("Sheet Mask - Hydrating (5)", "Skincare", "Jordan Beauty", "Pack", 80, 199, 60, "3304", 18),
    ("Clay Face Mask 50g", "Skincare", "Jordan Beauty", "Pc", 90, 219, 50, "3304", 18),
    ("Sunscreen SPF50 PA+++", "Skincare", "Jordan Beauty", "Pc", 150, 349, 65, "3304", 18),
    ("Argan Hair Oil 100ml", "Haircare", "Jordan Beauty", "Pc", 110, 249, 70, "3304", 18),
    ("Onion Hair Oil 100ml", "Haircare", "Jordan Beauty", "Pc", 90, 199, 75, "3304", 18),
    ("Repair Shampoo 200ml", "Haircare", "Jordan Beauty", "Pc", 100, 229, 60, "3304", 18),
    ("Repair Conditioner 200ml", "Haircare", "Jordan Beauty", "Pc", 100, 229, 55, "3304", 18),
    ("Leave-in Hair Serum", "Haircare", "Jordan Beauty", "Pc", 120, 269, 50, "3304", 18),
    ("Hair Mask - Keratin 200ml", "Haircare", "Jordan Beauty", "Pc", 140, 319, 40, "3304", 18),
    ("Dry Shampoo Spray", "Haircare", "Jordan Beauty", "Pc", 110, 249, 45, "3304", 18),
    ("Hair Serum Mist", "Haircare", "Jordan Beauty", "Pc", 95, 219, 50, "3304", 18),
    ("Body Lotion - Cocoa Butter", "Body Care", "Jordan Beauty", "Pc", 110, 249, 60, "3304", 18),
    ("Body Wash - Fresh Bloom", "Body Care", "Jordan Beauty", "Pc", 90, 199, 70, "3304", 18),
    ("Hand Cream - Shea", "Body Care", "Jordan Beauty", "Pc", 55, 129, 80, "3304", 18),
    ("Body Scrub - Sugar Glow", "Body Care", "Jordan Beauty", "Pc", 100, 229, 45, "3304", 18),
    ("Deodorant Roll-On - Soft", "Body Care", "Jordan Beauty", "Pc", 70, 159, 90, "3304", 18),
    ("Foot Cream - Soft Care", "Body Care", "Jordan Beauty", "Pc", 60, 149, 50, "3304", 18),
    ("Nail Polish - Classic Red", "Nail Care", "Jordan Beauty", "Pc", 45, 99, 100, "3304", 18),
    ("Nail Polish - Nude Pink", "Nail Care", "Jordan Beauty", "Pc", 45, 99, 95, "3304", 18),
    ("Nail Polish Remover 50ml", "Nail Care", "Jordan Beauty", "Pc", 35, 79, 80, "3304", 18),
    ("Cuticle Oil Pen", "Nail Care", "Jordan Beauty", "Pc", 50, 119, 60, "3304", 18),
    ("Body Mist - Floral 100ml", "Fragrance", "Jordan Beauty", "Pc", 120, 279, 50, "3304", 18),
    ("Body Mist - Citrus 100ml", "Fragrance", "Jordan Beauty", "Pc", 120, 279, 45, "3304", 18),
    ("Perfume Roll-On - Velvet", "Fragrance", "Jordan Beauty", "Pc", 90, 199, 55, "3304", 18),
    ("Makeup Brush Set (8 pcs)", "Tools & Accessories", "Jordan Beauty", "Set", 180, 399, 40, "9603", 18),
    ("Beauty Blender Sponge (2)", "Tools & Accessories", "Jordan Beauty", "Pack", 60, 149, 70, "9603", 18),
    ("Eyelash Curler", "Tools & Accessories", "Jordan Beauty", "Pc", 50, 129, 50, "9603", 18),
    ("Tweezers - Precision", "Tools & Accessories", "Jordan Beauty", "Pc", 35, 89, 60, "9603", 18),
    ("Makeup Remover Wipes (30)", "Tools & Accessories", "Jordan Beauty", "Pack", 70, 159, 80, "3304", 18),
    ("Cotton Pads (80)", "Tools & Accessories", "Jordan Beauty", "Pack", 40, 89, 100, "5601", 5),
    ("Everyday Glam Kit", "Kits & Combos", "Jordan Beauty", "Set", 450, 999, 25, "3304", 18),
    ("Bridal Starter Kit", "Kits & Combos", "Jordan Beauty", "Set", 900, 1899, 15, "3304", 18),
    ("Skincare Essentials Kit", "Kits & Combos", "Jordan Beauty", "Set", 520, 1099, 20, "3304", 18),
    ("Lip Trio Gift Set", "Kits & Combos", "Jordan Beauty", "Set", 380, 799, 30, "3304", 18),
]


def _build_product_specs():
    """Build beauty / cosmetics product definitions for Jordan Fashion Hub."""
    specs = []
    idx = 1

    def add(name, category, brand, unit, purchase, sale, stock, hsn="3304", gst_rate=18):
        nonlocal idx
        specs.append(
            {
                "code": f"PRD-{idx:04d}",
                "name": name,
                "category": category,
                "brand": brand,
                "unit": unit,
                "purchase_price": Decimal(str(purchase)),
                "sale_price": Decimal(str(sale)),
                "current_stock": stock,
                "hsn_code": hsn,
                "gst_rate": gst_rate,
            }
        )
        idx += 1

    for item in BEAUTY_ITEMS:
        add(*item)

    # Pad with shade / size variants until MIN_PRODUCTS
    shades = ["Rose", "Nude", "Berry", "Coral", "Plum", "Mauve", "Wine", "Peach"]
    pad_num = 1
    while len(specs) < MIN_PRODUCTS:
        shade = shades[(pad_num - 1) % len(shades)]
        add(
            f"Matte Lipstick Mini - {shade} {pad_num:02d}",
            "Lips",
            "Jordan Beauty",
            "Pc",
            90 + (pad_num % 40),
            179 + (pad_num % 80),
            40 + (pad_num % 40),
            "3304",
            18,
        )
        pad_num += 1

    return specs


class Command(BaseCommand):
    help = "Seed owner account and sample shop data (100+ products)"

    def add_arguments(self, parser):
        parser.add_argument(
            "--reset",
            action="store_true",
            help="Clear existing business data and re-seed (keeps user account)",
        )
        parser.add_argument(
            "--min-products",
            type=int,
            default=MIN_PRODUCTS,
            help=f"Minimum number of products to ensure (default {MIN_PRODUCTS})",
        )

    def _ensure_categories(self, ProductCategory):
        categories = {}
        for name in CATEGORIES:
            categories[name], _ = ProductCategory.objects.get_or_create(name=name)
        return categories

    def _seed_products(self, Product, ProductCategory, min_count, org, reset=False):
        if reset:
            Product.objects.all().delete()
            ProductCategory.objects.all().delete()

        existing = Product.objects.count()
        if existing >= min_count and not reset:
            self.stdout.write(f"Products OK ({existing} items).")
            return {p.name: p for p in Product.objects.all()}

        categories = self._ensure_categories(ProductCategory)
        specs = _build_product_specs()
        if not reset:
            specs = [s for s in specs if not Product.objects.filter(code=s["code"]).exists()]
            needed = min_count - existing
            specs = specs[: max(needed, 0)]

        products = {}
        for spec in specs:
            cat = categories[spec["category"]]
            p = Product.objects.create(
                organization=org,
                code=spec["code"],
                name=spec["name"],
                category=cat,
                brand=spec["brand"],
                unit=spec["unit"],
                purchase_price=spec["purchase_price"],
                sale_price=spec["sale_price"],
                retail_price=spec["sale_price"],
                current_stock=spec["current_stock"],
                hsn_code=spec.get("hsn_code") or "6109",
                gst_rate=Decimal(str(spec.get("gst_rate", 5))),
            )
            products[p.name] = p

        total = Product.objects.count()
        self.stdout.write(self.style.SUCCESS(f"Products ready: {total} items."))
        return products

    def handle(self, *args, **options):
        from billing.models import Bill, BillItem
        from business.models import BusinessSettings
        from customers.models import Customer
        from payments.models import Payment
        from products.models import Product, ProductCategory
        from purchases.models import Purchase, PurchaseItem, SupplierPayment
        from suppliers.models import Supplier

        min_products = options["min_products"]

        from accounts.models import Organization, UserProfile
        from core.tenant import set_current_organization

        user, created = User.objects.get_or_create(
            username=settings.OWNER_USERNAME,
            defaults={"email": settings.OWNER_EMAIL, "is_staff": True, "is_superuser": True},
        )
        if created or not user.check_password(settings.OWNER_PASSWORD):
            user.set_password(settings.OWNER_PASSWORD)
            user.save()
            self.stdout.write(self.style.SUCCESS("Owner account ready."))

        org, _ = Organization.objects.get_or_create(
            slug="default",
            defaults={"name": "Jordan Fashion Hub"},
        )
        UserProfile.objects.get_or_create(
            user=user,
            defaults={"organization": org, "role": UserProfile.ROLE_OWNER},
        )
        set_current_organization(org)

        settings_obj = BusinessSettings.load(org)
        settings_obj.owner_name = "Jordan Fashion Hub"
        settings_obj.business_name = "Jordan Fashion Hub"
        settings_obj.address = "Jordan Fashion Hub"
        settings_obj.phone = "9876500100"
        settings_obj.factory_details = "Bank: SBI A/C 12345678901, IFSC SBIN0001234"
        settings_obj.gst_enabled = True
        settings_obj.default_gst_rate = Decimal("5")
        settings_obj.gst_interstate_default = False
        settings_obj.invoice_prefix = "INV"
        # Placeholder GSTIN shape for demos — replace with the real GSTIN in Settings.
        if not settings_obj.gst_number:
            settings_obj.gst_number = ""
        settings_obj.invoice_footer = (
            "Thank you for shopping at Jordan Fashion Hub.\n"
            "All prices are inclusive of GST.\n"
            "Goods once sold will not be taken back.\n"
            "Subject to local jurisdiction only."
        )
        settings_obj.home_title = "Jordan Fashion Hub"
        settings_obj.home_subtitle = "Billing & ledger for fashion retail"
        settings_obj.wholesale_option_title = "Wholesale / Parties"
        settings_obj.wholesale_option_desc = "Full shop — sale, parties, inventory & settings"
        settings_obj.customer_option_title = "Customer"
        settings_obj.customer_option_desc = "Login with customer code and phone to view billing history"
        settings_obj.save()

        from billing.walkin import get_walkin_customer

        get_walkin_customer(org)

        if Customer.objects.exists() and not options["reset"]:
            self._seed_products(Product, ProductCategory, min_products, org, reset=False)
            self.stdout.write("Business data already seeded. Use --reset to reload all sample data.")
            return

        if options["reset"]:
            from returns.models import SalesReturn, SalesReturnItem, StoreCreditTransaction

            # Returns PROTECT bill items / products / bills — clear them first.
            StoreCreditTransaction.objects.all().delete()
            SalesReturnItem.objects.all().delete()
            SalesReturn.objects.all().delete()
            BillItem.objects.all().delete()
            Payment.objects.all().delete()
            Bill.objects.all().delete()
            PurchaseItem.objects.all().delete()
            SupplierPayment.objects.all().delete()
            Purchase.objects.all().delete()
            Product.objects.all().delete()
            ProductCategory.objects.all().delete()
            Customer.objects.all().delete()
            Supplier.objects.all().delete()
            self.stdout.write("Cleared existing sample data.")

        products = self._seed_products(Product, ProductCategory, min_products, org, reset=False)
        all_products = list(Product.objects.all())

        suppliers = []
        for i, (name, phone) in enumerate(
            [
                ("Glow Cosmetics Distributors", "9876500001"),
                ("Beauty Mart Wholesale", "9876500002"),
            ],
            1,
        ):
            s = Supplier.objects.create(
                organization=org,
                code=f"SUP-{i:04d}",
                name=name,
                phone=phone,
                address=f"Beauty Market, Block {i}",
                gst="",
            )
            suppliers.append(s)

        for s in suppliers:
            purchase = Purchase.objects.create(
                organization=org,
                supplier=s,
                invoice_number=f"PINV-{s.code}",
                notes="Opening beauty stock",
            )
            for p in all_products[:30]:
                PurchaseItem.objects.create(
                    purchase=purchase,
                    product=p,
                    quantity=50,
                    unit_price=p.purchase_price,
                )

        customers_data = [
            ("Sejal Beauty Studio", "Sejal", "8395110043", "MG Road", 0),
            ("Glam Parlour", "Ravi Sharma", "9123400001", "Civil Lines", 0),
            ("Urban Makeup Hub", "Amit Verma", "9123400002", "Market Road", 1500),
            ("Style & Glow Salon", "Suresh Patel", "9123400003", "Station Road", -500),
        ]
        customers = []
        for i, (shop, owner, phone, area, opening) in enumerate(customers_data, 1):
            c = Customer.objects.create(
                organization=org,
                code=f"CUS-{i:04d}",
                shop_name=shop,
                owner_name=owner,
                phone=phone,
                area=area,
                address=f"{area}, City",
                opening_balance=Decimal(str(opening)),
                credit_limit=Decimal("100000"),
            )
            customers.append(c)

        lipstick = Product.objects.filter(name__icontains="Matte Liquid Lipstick - Ruby").first()
        kajal = Product.objects.filter(name__icontains="Kajal Pencil - Intense Black").first()
        if not lipstick:
            lipstick = all_products[0]
        if not kajal:
            kajal = all_products[1] if len(all_products) > 1 else all_products[0]

        today = timezone.now()
        sample_subtotal = (lipstick.sale_price * 2 + kajal.sale_price * 3).quantize(Decimal("0.01"))
        bill = Bill.objects.create(
            organization=org,
            bill_number="INV-0001",
            customer=customers[0],
            subtotal=sample_subtotal,
            discount_amount=Decimal("0"),
            gst_amount=Decimal("0"),
            round_off=Decimal("0"),
            total=sample_subtotal,
            paid_amount=(sample_subtotal * Decimal("0.6")).quantize(Decimal("0.01")),
            payment_mode="partial",
            notes="Sample opening beauty bill",
        )
        BillItem.objects.create(
            bill=bill,
            product=lipstick,
            quantity=2,
            rate=lipstick.sale_price,
            amount=lipstick.sale_price * 2,
        )
        BillItem.objects.create(
            bill=bill,
            product=kajal,
            quantity=3,
            rate=kajal.sale_price,
            amount=kajal.sale_price * 3,
        )
        bill.created_at = today - timezone.timedelta(days=2)
        bill.save(update_fields=["created_at"])

        Payment.objects.create(
            organization=org,
            customer=customers[0],
            bill=bill,
            amount=bill.paid_amount,
            mode="cash",
            notes=f"Partial payment on {bill.bill_number}",
        )

        from django.contrib.auth import get_user_model
        from returns.services import create_sales_return

        admin_user = get_user_model().objects.filter(is_superuser=True).first()
        first_item = bill.items.first()
        if admin_user and first_item:
            create_sales_return(
                bill=bill,
                return_type="credit_note",
                refund_mode="ledger_credit",
                items=[{"bill_item_id": first_item.id, "quantity": 2, "reason": "Sample damaged goods"}],
                notes="Sample sales return for demo",
                user=admin_user,
            )

        self.stdout.write(self.style.SUCCESS("Sample shop seed data created successfully."))
