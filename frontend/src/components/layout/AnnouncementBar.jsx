import { Link } from 'react-router'

import { ANNOUNCEMENT } from '../../constants/navigation'
import { useStorefront } from '../../hooks/useStorefront'

export default function AnnouncementBar() {
  const { config } = useStorefront()

  if (config && config.announcement_enabled === false) return null

  const text = (config?.announcement_text ?? '').trim() || ANNOUNCEMENT
  const link = (config?.announcement_link ?? '').trim()
  const isExternal = /^https?:\/\//i.test(link)

  return (
    <div
      className="bg-ink px-4 py-2 text-center text-xs font-medium tracking-wide text-white"
      data-manage-edit="/manage/storefront?focus=announcement"
      data-manage-label="Announcement bar"
    >
      {link ? (
        isExternal ? (
          <a href={link} target="_blank" rel="noreferrer" className="underline-offset-2 hover:underline">
            {text}
          </a>
        ) : (
          <Link to={link} className="underline-offset-2 hover:underline">
            {text}
          </Link>
        )
      ) : (
        text
      )}
    </div>
  )
}
