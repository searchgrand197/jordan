import { screen, waitFor } from '@testing-library/react'
import userEvent from '@testing-library/user-event'

import SearchAndFilter from '../../components/certificate/SearchAndFilter'
import { certificateService } from '../../services/certificateService'
import { renderWithProviders } from '../../test/renderWithProviders'
import GeneratorPage from './GeneratorPage'

vi.mock('../../services/certificateService', () => ({
  certificateService: {
    listCourses: vi.fn(),
    listTemplates: vi.fn(),
    listFields: vi.fn(),
    listGroups: vi.fn(),
    listStudents: vi.fn(),
    listIssued: vi.fn(),
    generate: vi.fn(),
    getJob: vi.fn(),
    downloadPdf: vi.fn(),
    printPdf: vi.fn(),
    printBundle: vi.fn(),
  },
}))

describe('SearchAndFilter and GeneratorPage', () => {
  it('renders the search input with the shared certificate input class', () => {
    renderWithProviders(
      <SearchAndFilter search="" onSearchChange={() => {}} searchPlaceholder="Search courses" />,
    )
    const input = screen.getByPlaceholderText('Search courses')
    expect(input).toHaveClass('cert-input')
  })

  it('sends force_reissue only when the reissue option is ticked', async () => {
    certificateService.listCourses.mockResolvedValue({
      results: [{ id: 2, title: 'Skin Care Essentials' }],
    })
    certificateService.listTemplates.mockResolvedValue({
      results: [{ id: 1, name: 'Main Template', is_default: true }],
    })
    certificateService.listGroups.mockResolvedValue({ results: [] })
    certificateService.listStudents.mockResolvedValue({
      results: [{ id: 2, full_name: 'Naveen' }],
    })
    certificateService.generate.mockResolvedValue({
      id: 10,
      status: 'completed',
      current: 1,
      total: 1,
      result: { created: [], created_items: [], emailed: [], errors: [] },
    })

    renderWithProviders(<GeneratorPage />)

    const courseSelect = await screen.findByLabelText(/course \*/i)
    await userEvent.selectOptions(courseSelect, '2')

    await userEvent.click(await screen.findByRole('checkbox', { name: /naveen/i }))
    await userEvent.click(screen.getByRole('button', { name: /generate \(1\)/i }))

    await waitFor(() => {
      expect(certificateService.generate).toHaveBeenLastCalledWith(
        expect.objectContaining({
          course_id: 2,
          template_id: 1,
          student_ids: [2],
          force_reissue: false,
        }),
      )
    })

    await userEvent.click(screen.getByRole('checkbox', { name: /allow reissue/i }))
    await userEvent.click(screen.getByRole('button', { name: /generate \(1\)/i }))

    await waitFor(() => {
      expect(certificateService.generate).toHaveBeenLastCalledWith(
        expect.objectContaining({ force_reissue: true }),
      )
    })
  })
})
