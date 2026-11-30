import { useState } from 'react'

import LoadingState from '../../components/certificate/LoadingState'
import { useApi } from '../../hooks/useApi'
import { useToast } from '../../hooks/useToast'
import { certificateService } from '../../services/certificateService'
import { formatDate } from '../../utils/format'

export default function JobsPage() {
  const { showToast } = useToast()
  const { data, isLoading, error, reload } = useApi(() => certificateService.listJobs({ page_size: 30 }), [])
  const [processing, setProcessing] = useState(false)
  const jobs = data?.results || []

  const processQueue = async () => {
    setProcessing(true)
    try {
      const result = await certificateService.processQueue(50)
      const sent = result.sent ?? result.processed ?? 0
      const failed = result.failed ?? 0
      showToast(
        `Queue processed: ${sent} sent${failed ? `, ${failed} failed` : ''}.`,
        failed ? 'error' : 'success',
      )
      reload()
    } catch (err) {
      showToast(err?.response?.data?.detail || 'Could not process queue.', 'error')
    } finally {
      setProcessing(false)
    }
  }

  if (isLoading) return <LoadingState />

  return (
    <div className="space-y-4">
      <div className="cert-card flex flex-wrap items-center justify-between gap-3 p-5">
        <div>
          <h2 className="font-[family-name:var(--font-cert-display)] text-xl font-semibold text-[var(--cert-navy)]">
            Certificate jobs
          </h2>
          <p className="mt-1 text-sm text-[var(--cert-muted)]">
            Generation and scheduled email jobs. Use process queue to send due certificate emails now.
          </p>
        </div>
        <button type="button" className="cert-btn-primary" disabled={processing} onClick={processQueue}>
          {processing ? 'Processing…' : 'Process email queue'}
        </button>
      </div>

      {error ? (
        <div className="cert-card p-4 text-sm text-red-700">
          Could not load jobs.{' '}
          <button type="button" className="btn-text text-xs" onClick={reload}>
            Retry
          </button>
        </div>
      ) : null}

      {!error && jobs.length === 0 ? (
        <div className="cert-card p-8 text-center text-sm text-[var(--cert-muted)]">No jobs yet.</div>
      ) : null}

      {jobs.length > 0 ? (
        <div className="cert-card overflow-x-auto">
          <table className="min-w-full text-left text-sm">
            <thead className="border-b border-[var(--cert-line)] text-xs uppercase tracking-wide text-[var(--cert-muted)]">
              <tr>
                <th className="px-4 py-3 font-semibold">ID</th>
                <th className="px-4 py-3 font-semibold">Type</th>
                <th className="px-4 py-3 font-semibold">Status</th>
                <th className="px-4 py-3 font-semibold">Created</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-[var(--cert-line)]">
              {jobs.map((job) => (
                <tr key={job.id}>
                  <td className="px-4 py-3 font-medium">{job.id}</td>
                  <td className="px-4 py-3 capitalize">{job.job_type || job.type || '—'}</td>
                  <td className="px-4 py-3 capitalize">{job.status || '—'}</td>
                  <td className="px-4 py-3 text-[var(--cert-muted)]">
                    {job.created_at ? formatDate(job.created_at) : '—'}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      ) : null}
    </div>
  )
}
