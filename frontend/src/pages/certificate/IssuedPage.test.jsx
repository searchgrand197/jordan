import { screen } from '@testing-library/react'

import { certificateService } from '../../services/certificateService'
import { renderWithProviders } from '../../test/renderWithProviders'
import IssuedPage from './IssuedPage'

vi.mock('../../services/certificateService', () => ({
  certificateService: {
    listIssued: vi.fn(),
    revoke: vi.fn(),
    deleteIssued: vi.fn(),
    downloadPdf: vi.fn(),
    printPdf: vi.fn(),
    printBundle: vi.fn(),
  },
}))

describe('IssuedPage', () => {
  const sampleRow = {
    id: 3,
    public_id: 'JBH-2026-000005',
    student_name: 'Naveen',
    course_title: 'Hair Styling Studio',
    group_name: '',
    issue_date: '2026-11-26',
    status: 'issued',
    email_status: 'sent',
  }

  it('lists issued certificates and links each ID to its detail page', async () => {
    certificateService.listIssued.mockResolvedValue({ results: [sampleRow], count: 1 })

    renderWithProviders(<IssuedPage />)

    const link = await screen.findByRole('link', { name: 'JBH-2026-000005' })
    expect(link).toHaveAttribute('href', '/certificate/issued/3')
    expect(screen.getByText('Naveen')).toBeInTheDocument()
    expect(screen.getByText('Hair Styling Studio')).toBeInTheDocument()
  })
})
