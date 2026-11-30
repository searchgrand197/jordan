import { useEffect, useState } from 'react'
import { Link } from 'react-router'

import { useToast } from '../../hooks/useToast'
import { certificateService } from '../../services/certificateService'

export default function GeneratorPage() {
  const { showToast } = useToast()
  const [courses, setCourses] = useState([])
  const [groups, setGroups] = useState([])
  const [templates, setTemplates] = useState([])
  const [students, setStudents] = useState([])
  const [courseId, setCourseId] = useState('')
  const [groupId, setGroupId] = useState('')
  const [templateId, setTemplateId] = useState('')
  const [selected, setSelected] = useState([])
  const [completionDate, setCompletionDate] = useState('')
  const [issueDate, setIssueDate] = useState('')
  const [grade, setGrade] = useState('')
  const [forceReissue, setForceReissue] = useState(false)
  const [sendEmail, setSendEmail] = useState(true)
  const [job, setJob] = useState(null)
  const [busy, setBusy] = useState(false)

  useEffect(() => {
    Promise.all([
      certificateService.listCourses({ page_size: 100 }),
      certificateService.listTemplates({ page_size: 100 }),
    ]).then(([c, t]) => {
      setCourses(c.results || [])
      setTemplates(t.results || [])
      const def = (t.results || []).find((x) => x.is_default)
      if (def) setTemplateId(String(def.id))
    })
  }, [])

  useEffect(() => {
    if (!courseId) {
      setGroups([])
      setStudents([])
      return undefined
    }
    let alive = true
    certificateService.listGroups({ course: courseId, page_size: 200 }).then((d) => {
      if (alive) setGroups(d.results || [])
    })
    const params = { page_size: 200, active: '1' }
    if (groupId) params.group = groupId
    certificateService.listStudents(params).then((d) => {
      if (!alive) return
      setStudents(
        (d.results || []).map((s) => ({
          id: s.id,
          name: s.full_name,
          status: 'active',
          group: groupId || null,
        })),
      )
    })
    return () => {
      alive = false
    }
  }, [courseId, groupId])

  useEffect(() => {
    if (!job?.id || job.status === 'completed' || job.status === 'failed') return undefined
    const timer = setInterval(async () => {
      try {
        const next = await certificateService.getJob(job.id)
        setJob(next)
      } catch {
        /* ignore transient */
      }
    }, 1000)
    return () => clearInterval(timer)
  }, [job])

  const filteredStudents = students

  const generate = async () => {
    if (!courseId || !templateId || !selected.length) {
      showToast('Select course, template and at least one student.', 'error')
      return
    }
    setBusy(true)
    try {
      const created = await certificateService.generate({
        course_id: Number(courseId),
        template_id: Number(templateId),
        student_ids: selected.map(Number),
        group_id: groupId ? Number(groupId) : undefined,
        completion_date: completionDate || undefined,
        issue_date: issueDate || undefined,
        grade,
        force_reissue: forceReissue,
      })
      setJob(created)
      showToast('Generation started.', 'success')
    } catch (err) {
      showToast(err?.response?.data?.detail || 'Could not start generation.', 'error')
    } finally {
      setBusy(false)
    }
  }

  return (
    <div className="mx-auto max-w-4xl space-y-4">
      <div className="cert-card space-y-4 p-5">
        <h2 className="font-[family-name:var(--font-cert-display)] text-xl font-semibold text-[var(--cert-navy)]">
          Certificate generator
        </h2>
        <div className="grid gap-3 sm:grid-cols-2">
          <label className="text-sm font-medium">
            Course *
            <select
              className="cert-input mt-1"
              value={courseId}
              onChange={(e) => {
                setCourseId(e.target.value)
                setGroupId('')
                setSelected([])
              }}
            >
              <option value="">Select course</option>
              {courses.map((c) => (
                <option key={c.id} value={c.id}>{c.title}</option>
              ))}
            </select>
          </label>
          <label className="text-sm font-medium">
            Group / batch
            <select
              className="cert-input mt-1"
              value={groupId}
              onChange={(e) => {
                setGroupId(e.target.value)
                setSelected([])
              }}
            >
              <option value="">All active students</option>
              {groups.map((g) => (
                <option key={g.id} value={g.id}>{g.name}</option>
              ))}
            </select>
          </label>
          <label className="text-sm font-medium">
            Template *
            <select className="cert-input mt-1" value={templateId} onChange={(e) => setTemplateId(e.target.value)}>
              <option value="">Select template</option>
              {templates.map((t) => (
                <option key={t.id} value={t.id}>{t.name}</option>
              ))}
            </select>
          </label>
          <label className="text-sm font-medium">
            Grade
            <input className="cert-input mt-1" value={grade} onChange={(e) => setGrade(e.target.value)} />
          </label>
          <label className="text-sm font-medium">
            Completion date
            <input className="cert-input mt-1" type="date" value={completionDate} onChange={(e) => setCompletionDate(e.target.value)} />
          </label>
          <label className="text-sm font-medium">
            Issue date
            <input className="cert-input mt-1" type="date" value={issueDate} onChange={(e) => setIssueDate(e.target.value)} />
          </label>
        </div>

        <div>
          <div className="mb-2 flex items-center justify-between gap-2">
            <h3 className="text-sm font-semibold">Students</h3>
            <button
              type="button"
              className="cert-btn-outline min-h-8 px-2 text-xs"
              onClick={() => setSelected(filteredStudents.map((s) => String(s.id)))}
            >
              Select all shown
            </button>
          </div>
          <ul className="max-h-64 space-y-2 overflow-y-auto rounded-[var(--cert-radius)] border border-[var(--cert-line)] p-3">
            {filteredStudents.length === 0 ? (
              <li className="text-sm text-[var(--cert-muted)]">
                No students found. Add students first — generation will enroll them in this course automatically.
              </li>
            ) : (
              filteredStudents.map((s) => (
                <li key={s.id}>
                  <label className="flex items-center gap-2 text-sm">
                    <input
                      type="checkbox"
                      checked={selected.includes(String(s.id))}
                      onChange={(e) =>
                        setSelected((ids) =>
                          e.target.checked ? [...ids, String(s.id)] : ids.filter((id) => id !== String(s.id)),
                        )
                      }
                    />
                    {s.name} · {s.status}
                  </label>
                </li>
              ))
            )}
          </ul>
        </div>

        <div className="space-y-2">
          <label className="flex items-center gap-2 text-sm">
            <input type="checkbox" checked={forceReissue} onChange={(e) => setForceReissue(e.target.checked)} />
            Allow reissue if an issued certificate already exists
          </label>
          <label className="flex items-center gap-2 text-sm">
            <input type="checkbox" checked={sendEmail} onChange={(e) => setSendEmail(e.target.checked)} />
            Email PDF to each student after issue
          </label>
        </div>

        <button type="button" className="cert-btn-primary" disabled={busy} onClick={generate}>
          {busy ? 'Starting…' : `Generate (${selected.length})`}
        </button>
      </div>

      {job ? (
        <div className="cert-card p-5">
          <h3 className="font-semibold text-[var(--cert-navy)]">Job progress</h3>
          <p className="mt-2 text-sm">
            Status: <strong>{job.status}</strong> · {job.current} / {job.total}
          </p>
          <div className="mt-3 h-2 overflow-hidden rounded-full bg-[var(--cert-line)]">
            <div
              className="h-full bg-[var(--cert-gold)] transition-all"
              style={{ width: `${job.total ? Math.round((job.current / job.total) * 100) : 0}%` }}
            />
          </div>
          {job.result?.created?.length ? (
            <p className="mt-3 text-sm text-[var(--cert-success)]">Created: {job.result.created.join(', ')}</p>
          ) : null}
          {job.result?.emailed?.length ? (
            <p className="mt-1 text-sm text-[var(--cert-success)]">Emailed: {job.result.emailed.join(', ')}</p>
          ) : null}
          {job.error_message ? (
            <p className="mt-2 text-sm text-[var(--cert-danger)]">{job.error_message}</p>
          ) : null}
          {job.result?.errors?.length ? (
            <ul className="mt-2 text-sm text-[var(--cert-danger)]">
              {job.result.errors.map((err, i) => (
                <li key={i}>{err.error}</li>
              ))}
            </ul>
          ) : null}
          {job.status === 'completed' ? (
            <Link to="/certificate/issued" className="cert-btn-outline mt-4 inline-flex">
              View issued certificates
            </Link>
          ) : null}
        </div>
      ) : null}
    </div>
  )
}
