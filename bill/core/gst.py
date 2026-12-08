"""GST helpers for tax-inclusive fashion retail billing."""

from __future__ import annotations

from decimal import Decimal, ROUND_HALF_UP
import re

MONEY = Decimal("0.01")
ZERO = Decimal("0")


def money(value) -> Decimal:
    return Decimal(str(value or 0)).quantize(MONEY, rounding=ROUND_HALF_UP)


def normalize_gstin(value: str) -> str:
    return re.sub(r"\s+", "", (value or "")).upper()


def is_valid_gstin(value: str) -> bool:
    """Basic GSTIN shape check (15 chars). Full checksum optional."""
    gstin = normalize_gstin(value)
    if not gstin:
        return True
    return bool(re.fullmatch(r"[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][1-9A-Z]Z[0-9A-Z]", gstin))


def split_inclusive(amount, gst_rate) -> tuple[Decimal, Decimal]:
    """Split an all-inclusive amount into taxable + GST."""
    inclusive = money(amount)
    rate = money(gst_rate)
    if inclusive <= 0 or rate <= 0:
        return inclusive, ZERO
    taxable = money(inclusive * Decimal("100") / (Decimal("100") + rate))
    gst_amt = money(inclusive - taxable)
    return taxable, gst_amt


def split_cgst_sgst(gst_amt, interstate: bool = False) -> tuple[Decimal, Decimal, Decimal]:
    """Return (cgst, sgst, igst)."""
    total = money(gst_amt)
    if total <= 0:
        return ZERO, ZERO, ZERO
    if interstate:
        return ZERO, ZERO, total
    half = money(total / 2)
    # Keep pennies on SGST so CGST+SGST == total
    return half, money(total - half), ZERO


def resolve_line_gst_rate(product, settings) -> Decimal:
    product_rate = money(getattr(product, "gst_rate", 0) or 0)
    if product_rate > 0:
        return product_rate
    if settings and getattr(settings, "gst_enabled", False):
        return money(getattr(settings, "default_gst_rate", 0) or 0)
    return ZERO
