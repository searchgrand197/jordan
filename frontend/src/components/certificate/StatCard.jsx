export default function StatCard({ label, value, hint }) {
  return (
    <article className="cert-card p-4 sm:p-5">
      <p className="text-xs font-semibold tracking-[0.14em] text-[var(--cert-muted)] uppercase">{label}</p>
      <p className="mt-2 font-[family-name:var(--font-cert-display)] text-3xl font-bold text-[var(--cert-navy)]">
        {value ?? '—'}
      </p>
      {hint ? <p className="mt-1 text-xs text-[var(--cert-muted)]">{hint}</p> : null}
    </article>
  )
}
