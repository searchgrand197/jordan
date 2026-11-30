import { useEffect, useState } from 'react'

import FaIcon from '../../components/manage/FaIcon'
import LoadingState from '../../components/certificate/LoadingState'
import StatCard from '../../components/certificate/StatCard'
import { useToast } from '../../hooks/useToast'
import { certificateService } from '../../services/certificateService'

async function downloadBlob(blob, filename) {
  const url = URL.createObjectURL(blob)
  const a = document.createElement('a')
  a.href = url
  a.download = filename
  a.click()
  URL.revokeObjectURL(url)
}

export default function ReportsPage() {
  const { showToast } = useToast()
  const [data, setData] = useState(null)
  const [error, setError] = useState('')
  const [busy, setBusy] = useState('')

  useEffect(() => {
    certificateService
      .reports()
      .then(setData)
      .catch((err) => setError(err?.response?.data?.detail || 'Failed to load reports.'))
  }, [])

  const exportReport = async (type, fileFormat) => {
    const key = `${type}-${fileFormat}`
    setBusy(key)
    try {
      const blob = await certificateService.exportReport({ type, file_format: fileFormat })
      await downloadBlob(blob, `${type}-report.${fileFormat}`)
      showToast('Download started.', 'success')
    } catch {
      showToast('Export failed.', 'error')
    } finally {
      setBusy('')
    }
  }

  if (!data && !error) return <LoadingState />
  if (error) return <p className="text-[var(--cert-danger)]">{error}</p>

  return (
    <div className="space-y-6">
      <div className="cert-card flex flex-wrap gap-2 p-4">
        <p className="mr-auto self-center text-sm font-semibold text-[var(--cert-navy)]">Reports</p>
        {[
          ['issued', 'Issued certificates'],
          ['emails', 'Email log'],
          ['courses', 'Course stats'],
        ].map(([type, label]) => (
          <div key={type} className="flex gap-2">
            <button
              type="button"
              className="cert-btn-outline inline-flex items-center gap-2"
              disabled={Boolean(busy)}
              onClick={() => exportReport(type, 'csv')}
            >
              <FaIcon icon="download" className="h-3.5 w-3.5" />
              {busy === `${type}-csv` ? '…' : `${label} CSV`}
            </button>
            <button
              type="button"
              className="cert-btn-outline inline-flex items-center gap-2"
              disabled={Boolean(busy)}
              onClick={() => exportReport(type, 'xlsx')}
            >
              <FaIcon icon="download" className="h-3.5 w-3.5" />
              {busy === `${type}-xlsx` ? '…' : `${label} Excel`}
            </button>
          </div>
        ))}
      </div>

      <div className="grid gap-3 sm:grid-cols-2 xl:grid-cols-4">
        <StatCard label="Issued" value={data.total_issued_certificates} />
        <StatCard label="Pending" value={data.pending_certificates} />
        <StatCard label="Emails sent" value={data.emails_sent} />
        <StatCard label="Emails failed" value={data.emails_failed} />
      </div>

      <div className="grid gap-4 lg:grid-cols-2">
        <section className="cert-card p-4">
          <h2 className="font-semibold text-[var(--cert-navy)]">Certificates by status</h2>
          <ul className="mt-3 space-y-2 text-sm">
            {Object.entries(data.certificates_by_status || {}).map(([status, count]) => (
              <li key={status} className="flex justify-between border-b border-[var(--cert-line)] py-2">
                <span className="capitalize">{status}</span>
                <span>{count}</span>
              </li>
            ))}
          </ul>
        </section>
        <section className="cert-card p-4">
          <h2 className="font-semibold text-[var(--cert-navy)]">Emails by status</h2>
          <ul className="mt-3 space-y-2 text-sm">
            {Object.entries(data.emails_by_status || {}).map(([status, count]) => (
              <li key={status} className="flex justify-between border-b border-[var(--cert-line)] py-2">
                <span className="capitalize">{status}</span>
                <span>{count}</span>
              </li>
            ))}
          </ul>
        </section>
      </div>

      <section className="cert-card p-4">
        <h2 className="font-semibold text-[var(--cert-navy)]">Course-wise issued</h2>
        <ul className="mt-3 space-y-2 text-sm">
          {(data.course_stats || []).map((row) => (
            <li key={row.id} className="flex justify-between gap-3 border-b border-[var(--cert-line)] py-2">
              <span>{row.title}</span>
              <span>{row.certificate_count}</span>
            </li>
          ))}
        </ul>
      </section>
    </div>
  )
}
