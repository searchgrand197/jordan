import { useEffect, useState } from 'react'
import { Link } from 'react-router'

import EmptyState from '../../components/certificate/EmptyState'
import LoadingState from '../../components/certificate/LoadingState'
import StatCard from '../../components/certificate/StatCard'
import CertificateStatusBadge from '../../components/certificate/CertificateStatusBadge'
import { certificateService } from '../../services/certificateService'

export default function DashboardPage() {
  const [data, setData] = useState(null)
  const [error, setError] = useState('')
  const [loading, setLoading] = useState(true)

  useEffect(() => {
    let alive = true
    setLoading(true)
    certificateService
      .dashboard()
      .then((payload) => {
        if (alive) setData(payload)
      })
      .catch((err) => {
        if (alive) setError(err?.response?.data?.detail || err.message || 'Failed to load dashboard.')
      })
      .finally(() => {
        if (alive) setLoading(false)
      })
    return () => {
      alive = false
    }
  }, [])

  if (loading) return <LoadingState label="Loading dashboard" />
  if (error) return <EmptyState title="Could not load dashboard" message={error} />
  if (!data) return null

  return (
    <div className="space-y-6">
      <div className="flex flex-wrap items-end justify-between gap-3">
        <div>
          <p className="text-sm text-[var(--cert-muted)]">Live academy metrics from your database.</p>
        </div>
        <Link to="/certificate/generator" className="cert-btn-primary">
          Generate certificates
        </Link>
      </div>

      <div className="grid gap-3 sm:grid-cols-2 xl:grid-cols-4">
        <StatCard label="Students" value={data.total_students} />
        <StatCard label="Courses" value={data.total_courses} hint={`${data.active_courses} published`} />
        <StatCard label="Completed enrollments" value={data.completed_students} />
        <StatCard label="Issued certificates" value={data.total_issued_certificates} />
        <StatCard label="Pending certificates" value={data.pending_certificates} />
        <StatCard label="Emails sent" value={data.emails_sent} />
        <StatCard label="Failed emails" value={data.emails_failed} />
        <StatCard label="Active courses" value={data.active_courses} />
      </div>

      <div className="grid gap-4 lg:grid-cols-2">
        <section className="cert-card p-4">
          <h2 className="font-[family-name:var(--font-cert-display)] text-lg font-semibold text-[var(--cert-navy)]">
            Recent certificates
          </h2>
          <ul className="mt-3 divide-y divide-[var(--cert-line)]">
            {(data.recent_certificates || []).length === 0 ? (
              <li className="py-6 text-sm text-[var(--cert-muted)]">No certificates issued yet.</li>
            ) : (
              data.recent_certificates.map((item) => (
                <li key={item.id} className="flex items-center justify-between gap-3 py-3 text-sm">
                  <Link to={`/certificate/issued/${item.id}`} className="min-w-0 hover:text-[var(--cert-navy)]">
                    <p className="truncate font-semibold">{item.student__full_name}</p>
                    <p className="truncate text-[var(--cert-muted)]">
                      {item.public_id} · {item.course__title}
                    </p>
                  </Link>
                  <CertificateStatusBadge status={item.status} />
                </li>
              ))
            )}
          </ul>
        </section>

        <section className="cert-card p-4">
          <h2 className="font-[family-name:var(--font-cert-display)] text-lg font-semibold text-[var(--cert-navy)]">
            Recent enrollments
          </h2>
          <ul className="mt-3 divide-y divide-[var(--cert-line)]">
            {(data.recent_enrollments || []).length === 0 ? (
              <li className="py-6 text-sm text-[var(--cert-muted)]">No academy enrollments yet.</li>
            ) : (
              data.recent_enrollments.map((item) => (
                <li key={item.id} className="py-3 text-sm">
                  <p className="font-semibold">{item.student__full_name}</p>
                  <p className="text-[var(--cert-muted)]">
                    {item.course__title} · {item.status}
                  </p>
                </li>
              ))
            )}
          </ul>
        </section>
      </div>

      <div className="grid gap-4 lg:grid-cols-2">
        <section className="cert-card p-4">
          <h2 className="mb-3 font-[family-name:var(--font-cert-display)] text-lg font-semibold text-[var(--cert-navy)]">
            Course-wise certificates
          </h2>
          <ul className="space-y-2 text-sm">
            {(data.course_stats || []).map((row) => (
              <li key={row.id} className="flex justify-between gap-3 border-b border-[var(--cert-line)] py-2 last:border-0">
                <span className="min-w-0 truncate font-medium">{row.title}</span>
                <span className="shrink-0 text-[var(--cert-muted)]">
                  {row.certificate_count} issued · {row.enrollment_count} enrolled
                </span>
              </li>
            ))}
          </ul>
        </section>
        <section className="cert-card p-4">
          <h2 className="mb-3 font-[family-name:var(--font-cert-display)] text-lg font-semibold text-[var(--cert-navy)]">
            Batch / group stats
          </h2>
          <ul className="space-y-2 text-sm">
            {(data.group_stats || []).length === 0 ? (
              <li className="text-[var(--cert-muted)]">No groups yet.</li>
            ) : (
              data.group_stats.map((row) => (
                <li key={row.id} className="flex justify-between gap-3 border-b border-[var(--cert-line)] py-2 last:border-0">
                  <span className="min-w-0 truncate font-medium">
                    {row.name}
                    <span className="block text-xs text-[var(--cert-muted)]">{row.course__title}</span>
                  </span>
                  <span className="shrink-0 text-[var(--cert-muted)]">
                    {row.student_count} students · {row.completed_count} completed
                  </span>
                </li>
              ))
            )}
          </ul>
        </section>
      </div>
    </div>
  )
}
