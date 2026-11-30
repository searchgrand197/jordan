import { render, screen } from '@testing-library/react'
import { MemoryRouter } from 'react-router'
import { describe, expect, it } from 'vitest'

import { ANNOUNCEMENT } from '../../constants/navigation'
import AnnouncementBar from './AnnouncementBar'

describe('AnnouncementBar', () => {
  it('renders the shared announcement text with a Manage Portal edit hint', () => {
    const { container } = render(
      <MemoryRouter>
        <AnnouncementBar />
      </MemoryRouter>,
    )

    expect(screen.getByText(ANNOUNCEMENT)).toBeInTheDocument()
    const bar = container.firstElementChild
    expect(bar).toHaveAttribute('data-manage-edit', '/manage/storefront?focus=announcement')
    expect(bar).toHaveAttribute('data-manage-label', 'Announcement bar')
  })
})
