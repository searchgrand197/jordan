import { useState } from 'react'
import { Link } from 'react-router'

import ConfirmationModal from '../../components/certificate/ConfirmationModal'
import DataTable from '../../components/certificate/DataTable'
import EmptyState from '../../components/certificate/EmptyState'
import LoadingState from '../../components/certificate/LoadingState'
import Pagination from '../../components/certificate/Pagination'
import SearchAndFilter from '../../components/certificate/SearchAndFilter'
import FaIcon from '../../components/manage/FaIcon'
import { useCertList } from '../../hooks/useCertList'
import { useToast } from '../../hooks/useToast'
import { certificateService } from '../../services/certificateService'

const iconBtn = 'cert-btn-outline inline-flex h-9 w-9 items-center justify-center p-0'

export default function TemplatesPage() {
  const { showToast } = useToast()
  const list = useCertList((params) => certificateService.listTemplates(params))
  const [deleteId, setDeleteId] = useState(null)

  const createDefault = async () => {
    try {
      const tpl = await certificateService.createTemplate({
        name: `Template ${new Date().toLocaleDateString()}`,
        source_type: 'editor',
        orientation: 'landscape',
        page_size: 'A4',
        is_active: true,
      })
      showToast('Template created.', 'success')
      window.location.assign(`/certificate/templates/${tpl.id}/edit`)
    } catch (err) {
      showToast(err?.response?.data?.detail || 'Could not create template.', 'error')
    }
  }

  return (
    <div>
      <SearchAndFilter
        search={list.search}
        onSearchChange={list.setSearch}
        searchPlaceholder="Search templates"
        actions={
          <>
            <Link to="/certificate/templates/create" className="cert-btn-outline">
              Create / upload
            </Link>
            <button type="button" className="cert-btn-primary" onClick={createDefault}>
              Quick editor template
            </button>
          </>
        }
      />
      {list.loading ? <LoadingState /> : null}
      {list.error ? <EmptyState title="Error" message={list.error} /> : null}
      {!list.loading && !list.error ? (
        <>
          <DataTable
            rows={list.data.results}
            columns={[
              { key: 'name', header: 'Template', render: (r) => <span className="font-semibold">{r.name}</span> },
              { key: 'source_type', header: 'Type' },
              { key: 'orientation', header: 'Orientation' },
              { key: 'is_default', header: 'Default', render: (r) => (r.is_default ? 'Yes' : '—') },
              {
                key: 'actions',
                header: '',
                render: (r) => (
                  <div className="flex gap-2">
                    <Link className="cert-btn-outline min-h-9 px-2 text-xs" to={`/certificate/templates/${r.id}/edit`}>
                      Edit
                    </Link>
                    <button
                      type="button"
                      className="cert-btn-outline min-h-9 px-2 text-xs"
                      onClick={async () => {
                        try {
                          await certificateService.duplicateTemplate(r.id)
                          showToast('Template duplicated.', 'success')
                          list.reload()
                        } catch {
                          showToast('Duplicate failed.', 'error')
                        }
                      }}
                    >
                      Duplicate
                    </button>
                  </div>
                ),
              },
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
