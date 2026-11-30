import { useEffect, useState } from 'react'
import { Link, useParams } from 'react-router'

import CertificateStatusBadge from '../../components/certificate/CertificateStatusBadge'
import ConfirmationModal from '../../components/certificate/ConfirmationModal'
import LoadingState from '../../components/certificate/LoadingState'
import { useToast } from '../../hooks/useToast'
import FaIcon from '../../components/manage/FaIcon'
import { certificateService } from '../../services/certificateService'

export default function IssuedDetailPage() {
  const { id } = useParams()
  const { showToast } = useToast()
  const [cert, setCert] = useState(null)
  const [audit, setAudit] = useState([])
  const [loading, setLoading] = useState(true)
  const [revokeOpen, setRevokeOpen] = useState(false)
  const [scheduleAt, setScheduleAt] = useState('')

  const load = async () => {
    setLoading(true)
    try {
      const [c, a] = await Promise.all([
        certificateService.getIssued(id),
        certificateService.audit(id),
      ])
      setCert(c)
      setAudit(a)
    } catch {
      showToast('Could not load certificate.', 'error')
    } finally {
      setLoading(false)
    }
  }

  useEffect(() => {
    load()
  }, [id])

  if (loading || !cert) return <LoadingState />

  return (
    <div className="mx-auto max-w-3xl space-y-4">
      <Link to="/certificate/issued" className="text-sm text-[var(--cert-muted)] hover:text-[var(--cert-navy)]">
        ← Issued certificates
      </Link>
      <div className="cert-card p-5">
        <div className="flex flex-wrap items-start justify-between gap-3">
          <div>
            <p className="text-xs font-semibold tracking-wide text-[var(--cert-gold)] uppercase">Certificate</p>
            <h2 className="font-[family-name:var(--font-cert-display)] text-2xl font-semibold text-[var(--cert-navy)]">
              {cert.public_id}
            </h2>
            <p className="mt-1 text-sm text-[var(--cert-muted)]">
              {cert.student_name} · {cert.course_title}
            </p>
          </div>
          <CertificateStatusBadge status={cert.status} />
        </div>
        <dl className="mt-5 grid gap-3 text-sm sm:grid-cols-2">
          <div><dt className="text-[var(--cert-muted)]">Issue date</dt><dd className="font-medium">{cert.issue_date || '—'}</dd></div>
          <div><dt className="text-[var(--cert-muted)]">Completion</dt><dd className="font-medium">{cert.completion_date || '—'}</dd></div>
          <div><dt className="text-[var(--cert-muted)]">Grade</dt><dd className="font-medium">{cert.grade || '—'}</dd></div>
          <div><dt className="text-[var(--cert-muted)]">Template</dt><dd className="font-medium">{cert.template_name || '—'}</dd></div>
          <div><dt className="text-[var(--cert-muted)]">Verify URL</dt><dd className="font-medium break-all">/certificate/verify/{cert.public_id}</dd></div>
        </dl>
        <div className="mt-5 flex flex-wrap items-end gap-2">
          <button
            type="button"
            className="cert-btn-primary inline-flex h-9 w-9 items-center justify-center p-0"
            title="Download PDF"
            aria-label="Download PDF"
            onClick={async () => {
              try {
                const blob = await certificateService.downloadPdf(cert.id)
                const url = URL.createObjectURL(blob)
                const a = document.createElement('a')
                a.href = url
                a.download = `${cert.public_id}.pdf`
                a.click()
                URL.revokeObjectURL(url)
              } catch {
                showToast('Download failed.', 'error')
              }
            }}
          >
            <FaIcon icon="download" className="h-3.5 w-3.5" />
          </button>
          <button
            type="button"
            className="cert-btn-outline inline-flex h-9 w-9 items-center justify-center p-0"
            title="Print"
            aria-label="Print"
            onClick={async () => {
              try {
                const blob = await certificateService.downloadPdf(cert.id)
                const url = URL.createObjectURL(blob)
                const iframe = document.createElement('iframe')
                iframe.setAttribute('title', `Print ${cert.public_id}`)
                iframe.style.cssText =
                  'position:fixed;right:0;bottom:0;width:0;height:0;border:0;opacity:0;pointer-events:none'
                document.body.appendChild(iframe)
                iframe.onload = () => {
                  try {
                    iframe.contentWindow.focus()
                    iframe.contentWindow.print()
                  } catch {
                    window.open(url, '_blank', 'noopener,noreferrer')
                  }
                  window.setTimeout(() => {
                    iframe.remove()
                    URL.revokeObjectURL(url)
                  }, 60_000)
                }
                iframe.src = url
              } catch {
                showToast('Could not open print dialog.', 'error')
              }
            }}
          >
            <FaIcon icon="print" className="h-3.5 w-3.5" />
          </button>
          <label className="cert-field min-w-[12rem] flex-1 sm:max-w-xs">
            <span className="cert-field__label">Schedule (optional)</span>
            <input
              type="datetime-local"
              className="cert-input"
              value={scheduleAt}
              onChange={(e) => setScheduleAt(e.target.value)}
            />
          </label>
          <button
            type="button"
            className="cert-btn-outline inline-flex h-9 w-9 items-center justify-center p-0"
            title={scheduleAt ? 'Schedule email' : 'Send email'}
            aria-label={scheduleAt ? 'Schedule email' : 'Send email'}
            onClick={async () => {
              try {
                const payload = scheduleAt
                  ? { scheduled_for: new Date(scheduleAt).toISOString(), force: true }
                  : {}
                const log = await certificateService.emailCertificate(cert.id, payload)
                showToast(
                  log.status === 'pending' ? 'Email scheduled.' : 'Email sent.',
                  'success',
                )
                setScheduleAt('')
                load()
              } catch (err) {
                showToast(err?.response?.data?.detail || 'Email failed.', 'error')
              }
            }}
          >
            <FaIcon icon="mail" className="h-3.5 w-3.5" />
          </button>
          {cert.status === 'issued' ? (
            <button
              type="button"
              className="cert-btn-outline inline-flex h-9 w-9 items-center justify-center p-0 text-[var(--cert-danger)]"
              title="Revoke"
              aria-label="Revoke"
              onClick={() => setRevokeOpen(true)}
            >
              <FaIcon icon="ban" className="h-3.5 w-3.5" />
            </button>
          ) : null}
          {cert.status === 'issued' || cert.status === 'revoked' ? (
            <button
              type="button"
              className="cert-btn-outline inline-flex h-9 w-9 items-center justify-center p-0"
              title="Reissue"
              aria-label="Reissue"
              onClick={async () => {
                try {
                  const next = await certificateService.reissue(cert.id, {})
                  showToast(`Reissued as ${next.public_id}`, 'success')
                  window.location.assign(`/certificate/issued/${next.id}`)
                } catch (err) {
                  showToast(err?.response?.data?.detail || 'Reissue failed.', 'error')
                }
              }}
            >
              <FaIcon icon="copy" className="h-3.5 w-3.5" />
            </button>
          ) : null}
        </div>
      </div>

      <section className="cert-card p-5">
        <h3 className="font-semibold text-[var(--cert-navy)]">Audit history</h3>
        <ul className="mt-3 space-y-2 text-sm">
          {audit.length === 0 ? <li className="text-[var(--cert-muted)]">No audit entries.</li> : null}
          {audit.map((entry) => (
            <li key={entry.id} className="border-b border-[var(--cert-line)] py-2 last:border-0">
              <p className="font-medium">{entry.action}</p>
              <p className="text-[var(--cert-muted)]">{entry.detail}</p>
              <p className="text-xs text-[var(--cert-muted)]">{new Date(entry.created_at).toLocaleString()}</p>
            </li>
          ))}
        </ul>
      </section>

      <ConfirmationModal
        open={revokeOpen}
        title="Revoke certificate?"
        message="Public verification will show this certificate as revoked."
        danger
        confirmLabel="Revoke"
        onClose={() => setRevokeOpen(false)}
        onConfirm={async () => {
          try {
            await certificateService.revoke(cert.id, 'Revoked by administrator')
            showToast('Certificate revoked.', 'success')
            setRevokeOpen(false)
            load()
          } catch (err) {
            showToast(err?.response?.data?.detail || 'Revoke failed.', 'error')
          }
        }}
      />
    </div>
  )
}
