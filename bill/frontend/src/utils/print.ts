/**
 * Legacy print helpers — prefer printInvoiceReliable() from @/utils/invoicePrint for save-and-print.
 */
import { appAbsoluteUrl } from "@/config/paths";

export {
  openInvoicePrintPreview as openInvoicePrintWindow,
  prepareInvoicePrintWindow,
} from "@/utils/invoicePrint";

export function openReturnPrintWindow(returnId: number, options?: { autoprint?: boolean; portal?: boolean }): Window | null {
  const autoprint = options?.autoprint === true;
  const base = options?.portal ? `/customer/print/return/${returnId}` : `/print/return/${returnId}`;
  let url = appAbsoluteUrl(base);
  if (autoprint) url += (url.includes("?") ? "&" : "?") + "autoprint=1";
  try {
    return window.open(url, "_blank");
  } catch {
    return null;
  }
}

export function openPaymentPrintWindow(paymentId: number, options?: { autoprint?: boolean }): Window | null {
  const autoprint = options?.autoprint === true;
  let url = appAbsoluteUrl(`/print/payment/${paymentId}`);
  if (autoprint) url += (url.includes("?") ? "&" : "?") + "autoprint=1";
  try {
    return window.open(url, "_blank");
  } catch {
    return null;
  }
}
