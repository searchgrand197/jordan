import { act, render, screen, waitFor } from '@testing-library/react'
import { MemoryRouter } from 'react-router'
import { afterEach, describe, expect, it, vi } from 'vitest'

import { clearStorefrontCache } from '../../hooks/useStorefront'
import { storeService } from '../../services/storeService'
import AnnouncementBar from './AnnouncementBar'

describe('AnnouncementBar', () => {
  afterEach(() => {
    vi.restoreAllMocks()
    clearStorefrontCache(false)
  })

  it('renders storefront announcement text from API and updates after cache clear', async () => {
    const getStorefront = vi
      .spyOn(storeService, 'getStorefront')
      .mockResolvedValueOnce({
        config: {
          announcement_enabled: true,
          announcement_text: 'Updated from Manage Portal',
          announcement_link: '/shop',
        },
        reels: [],
      })
      .mockResolvedValueOnce({
        config: {
          announcement_enabled: true,
          announcement_text: 'Second Live Update',
          announcement_link: '',
        },
        reels: [],
      })

    render(
      <MemoryRouter>
        <AnnouncementBar />
      </MemoryRouter>,
    )

    const link = await screen.findByRole('link', { name: 'Updated from Manage Portal' })
    expect(link).toHaveAttribute('href', '/shop')
    expect(getStorefront).toHaveBeenCalledTimes(1)

    await act(async () => {
      clearStorefrontCache(false)
    })

    expect(await screen.findByText('Second Live Update')).toBeInTheDocument()
    expect(getStorefront).toHaveBeenCalledTimes(2)
  })

  it('hides announcement bar when disabled in storefront config', async () => {
    vi.spyOn(storeService, 'getStorefront').mockResolvedValueOnce({
      config: {
        announcement_enabled: false,
        announcement_text: 'Hidden message',
        announcement_link: '',
      },
      reels: [],
    })

    const { container } = render(
      <MemoryRouter>
        <AnnouncementBar />
      </MemoryRouter>,
    )

    await waitFor(() => {
      expect(container).toBeEmptyDOMElement()
    })
  })
})
