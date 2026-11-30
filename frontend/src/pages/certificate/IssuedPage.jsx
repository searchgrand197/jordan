import { Link } from 'react-router'

import CertificateStatusBadge from '../../components/certificate/CertificateStatusBadge'
import DataTable from '../../components/certificate/DataTable'
import EmailStatusBadge from '../../components/certificate/EmailStatusBadge'
import EmptyState from '../../components/certificate/EmptyState'
import LoadingState from '../../components/certificate/LoadingState'
import Pagination from '../../components/certificate/Pagination'
import SearchAndFilter from '../../components/certificate/SearchAndFilter'
import { useCertList } from '../../hooks/useCertList'
import { certificateService } from '../../services/certificateService'

export default function IssuedPage() {
  const list = useCertList((params) => certificateService.listIssued(params))

  return (
    <div>
      <SearchAndFilter
        search={list.search}
        onSearchChange={list.setSearch}
        searchPlaceholder="Search certificate ID or student"
        filters={[
          {
            id: 'status',
            label: 'Status',
            value: list.filters.status || '',
            onChange: (value) => list.setFilters((f) => ({ ...f, status: value || undefined })),
            options: [
              { value: '', label: 'All statuses' },
              { value: 'issued', label: 'Issued' },
              { value: 'revoked', label: 'Revoked' },
              { value: 'reissued', label: 'Reissued' },
              { value: 'draft', label: 'Draft' },
            ],
          },
        ]}
      />
      {list.loading ? <LoadingState /> : null}
      {list.error ? <EmptyState title="Error" message={list.error} /> : null}
      {!list.loading && !list.error ? (
        <>
          <DataTable
            rows={list.data.results}
            columns={[
              {
                key: 'public_id',
                header: 'Certificate ID',
                render: (r) => (
                  <Link className="font-semibold text-[var(--cert-navy)] underline-offset-2 hover:underline" to={`/certificate/issued/${r.id}`}>
                    {r.public_id}
                  </Link>
                ),
              },
              { key: 'student_name', header: 'Student' },
              { key: 'course_title', header: 'Course' },
              { key: 'group_name', header: 'Group' },
              { key: 'issue_date', header: 'Issued' },
              { key: 'status', header: 'Status', render: (r) => <CertificateStatusBadge status={r.status} /> },
              { key: 'email_status', header: 'Email', render: (r) => <EmailStatusBadge status={r.email_status} /> },
            ]}
          />
          <Pagination
            page={list.page}
            pageSize={list.pageSize}
            totalCount={list.data.count}
            onPageChange={list.setPage}
            onPageSizeChange={list.setPageSize}
          />
        </>
      ) : null}
    </div>
  )
}
