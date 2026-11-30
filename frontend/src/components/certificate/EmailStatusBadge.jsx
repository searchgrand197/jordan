export default function EmailStatusBadge({ status }) {
  const key = String(status || 'none').toLowerCase()
  return <span className={`cert-badge cert-badge--${key}`}>{key}</span>
}
