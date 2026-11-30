import { useState } from 'react'

import Button from '../common/Button'
import FaIcon from './FaIcon'

const LINK_GROUPS = [
  { key: 'footer_shop_links', titleKey: 'footer_shop_title', defaultTitle: 'Shop' },
  { key: 'footer_account_links', titleKey: 'footer_account_title', defaultTitle: 'My account' },
  { key: 'footer_help_links', titleKey: 'footer_help_title', defaultTitle: 'Help' },
]

function LinkListEditor({ label, links, onChange }) {
  const rows = Array.isArray(links) ? links : []
  const updateRow = (index, field, value) => {
    const next = [...rows]
    next[index] = { ...next[index], [field]: value }
    onChange(next)
  }
  const addRow = () => onChange([...rows, { label: '', to: '/' }])
  const removeRow = (index) => onChange(rows.filter((_, idx) => idx !== index))

  return (
    <div className="space-y-2 rounded-card border border-line bg-canvas p-3">
      <div className="flex items-center justify-between gap-2">
        <span className="text-xs font-semibold tracking-wider text-ink uppercase">{label}</span>
        <Button type="button" variant="outline" size="sm" onClick={addRow}>
          <FaIcon icon="plus" className="mr-1 h-3 w-3" />
          Add link
        </Button>
      </div>
      {rows.length === 0 ? (
        <p className="text-xs text-muted">Using default links while empty.</p>
      ) : (
        <div className="space-y-2">
          {rows.map((link, idx) => (
            <div key={idx} className="grid gap-2 sm:grid-cols-[minmax(0,1fr)_minmax(0,1fr)_auto] sm:items-center">
              <input
                type="text"
                value={link.label || ''}
                onChange={(e) => updateRow(idx, 'label', e.target.value)}
                placeholder="Link label"
                className="w-full rounded-control border border-line bg-surface px-2.5 py-1.5 text-xs text-ink focus:border-accent focus:outline-none"
              />
              <input
                type="text"
                value={link.to || ''}
                onChange={(e) => updateRow(idx, 'to', e.target.value)}
                placeholder="/shop"
                className="w-full rounded-control border border-line bg-surface px-2.5 py-1.5 text-xs text-ink focus:border-accent focus:outline-none"
              />
              <button
                type="button"
                onClick={() => removeRow(idx)}
                className="manage-icon-btn manage-icon-btn--danger justify-self-end"
                title="Remove link"
                aria-label="Remove link"
              >
                <FaIcon icon="xmark" className="h-3.5 w-3.5" />
              </button>
            </div>
          ))}
        </div>
      )}
    </div>
  )
}

export function StorefrontFooterSection({ configForm, setConfigForm }) {
  return (
    <div
      data-manage-section="footer"
      className="rounded-card border border-line bg-surface p-5 sm:p-6 space-y-4 shadow-card"
    >
      <div className="flex flex-wrap items-center justify-between gap-2">
        <div>
          <h2 className="text-base font-bold text-ink">Footer Copy &amp; Links</h2>
          <p className="text-xs text-muted">Tagline and navigation columns shown in the footer on every page.</p>
        </div>
        <label className="flex items-center gap-2 cursor-pointer">
          <input
            type="checkbox"
            checked={configForm.footer_include_categories !== false}
            onChange={(e) =>
              setConfigForm({ ...configForm, footer_include_categories: e.target.checked })
            }
            className="h-4 w-4 rounded text-accent focus:ring-accent"
          />
          <span className="text-xs font-semibold text-ink">Include top categories in Shop column</span>
        </label>
      </div>

      <div>
        <label className="block text-xs font-semibold tracking-wider text-ink uppercase">
          Footer Tagline
        </label>
        <textarea
          rows={2}
          value={configForm.footer_tagline || ''}
          onChange={(e) => setConfigForm({ ...configForm, footer_tagline: e.target.value })}
          className="mt-1 w-full rounded-control border border-line bg-canvas px-3 py-2 text-sm text-ink focus:border-accent focus:outline-none"
        />
      </div>

      <div className="grid gap-4 sm:grid-cols-3">
        {LINK_GROUPS.map((group) => (
          <div key={group.titleKey}>
            <label className="block text-xs font-semibold tracking-wider text-ink uppercase">
              {group.defaultTitle} Column Title
            </label>
            <input
              type="text"
              value={configForm[group.titleKey] || ''}
              onChange={(e) => setConfigForm({ ...configForm, [group.titleKey]: e.target.value })}
              className="mt-1 w-full rounded-control border border-line bg-canvas px-3 py-2 text-sm text-ink focus:border-accent focus:outline-none"
            />
          </div>
        ))}
      </div>

      <div className="space-y-3">
        {LINK_GROUPS.map((group) => (
          <LinkListEditor
            key={group.key}
            label={`${configForm[group.titleKey] || group.defaultTitle} Links`}
            links={configForm[group.key]}
            onChange={(nextLinks) => setConfigForm({ ...configForm, [group.key]: nextLinks })}
          />
        ))}
      </div>
    </div>
  )
}

export function StorefrontPoliciesTab({
  configForm,
  setConfigForm,
  storeLogoFile,
  onSelectLogoFile,
  isSavingConfig,
  onSubmit,
}) {
  const policies = configForm.policies && typeof configForm.policies === 'object' ? configForm.policies : {}
  const slugs = Object.keys(policies)
  const [selectedSlug, setSelectedSlug] = useState('')
  const activeSlug = slugs.includes(selectedSlug) ? selectedSlug : slugs[0] || ''
  const activePolicy = activeSlug ? policies[activeSlug] : null

  const updatePolicy = (patch) => {
    if (!activeSlug || !activePolicy) return
    setConfigForm({
      ...configForm,
      policies: {
        ...policies,
        [activeSlug]: { ...activePolicy, ...patch },
      },
    })
  }

  const updateSection = (idx, field, value) => {
    const sections = [...(activePolicy?.sections || [])]
    sections[idx] = { ...sections[idx], [field]: value }
    updatePolicy({ sections })
  }

  const addSection = () => {
    const sections = [...(activePolicy?.sections || []), { heading: 'New section', paragraphs: [''] }]
    updatePolicy({ sections })
  }

  const removeSection = (idx) => {
    const sections = (activePolicy?.sections || []).filter((_, i) => i !== idx)
    updatePolicy({ sections })
  }

  return (
    <form onSubmit={onSubmit} className="space-y-6">
      <div
        data-manage-section="logo"
        className="rounded-card border border-line bg-surface p-5 sm:p-6 space-y-4 shadow-card"
      >
        <div>
          <h2 className="text-base font-bold text-ink">Brand Logo</h2>
          <p className="text-xs text-muted">Shown in the storefront header and footer across the site.</p>
        </div>
        <div className="flex flex-wrap items-center gap-4">
          {configForm.store_logo_url && !storeLogoFile ? (
            <img
              src={configForm.store_logo_url}
              alt="Store logo"
              className="h-14 w-14 rounded-control border border-line bg-canvas object-contain p-1"
            />
          ) : null}
          <div className="space-y-1">
            <input
              type="file"
              accept="image/*"
              onChange={(e) => onSelectLogoFile(e.target.files[0] || null)}
              className="block text-xs text-ink file:mr-2 file:rounded-control file:border-0 file:bg-ink file:px-3 file:py-1.5 file:text-xs file:font-semibold file:text-white hover:file:bg-ink-soft"
            />
            {storeLogoFile ? (
              <p className="text-xs text-muted">Selected: {storeLogoFile.name}</p>
            ) : null}
          </div>
        </div>
      </div>

      <div
        data-manage-section="policies"
        className="rounded-card border border-line bg-surface p-5 sm:p-6 space-y-4 shadow-card"
      >
        <div className="flex flex-wrap items-center justify-between gap-2">
          <div>
            <h2 className="text-base font-bold text-ink">Store Policies</h2>
            <p className="text-xs text-muted">Content shown under /policies/:slug links in the footer.</p>
          </div>
          {slugs.length > 0 ? (
            <div className="flex flex-wrap gap-1.5">
              {slugs.map((slug) => (
                <button
                  key={slug}
                  type="button"
                  onClick={() => setSelectedSlug(slug)}
                  className={`rounded-control px-3 py-1.5 text-xs font-semibold uppercase transition-colors ${
                    slug === activeSlug
                      ? 'bg-ink text-white'
                      : 'border border-line bg-canvas text-ink hover:bg-subtle'
                  }`}
                >
                  {policies[slug]?.title || slug}
                </button>
              ))}
            </div>
          ) : null}
        </div>

        {activePolicy ? (
          <div className="space-y-4 border-t border-line pt-4">
            <div className="grid gap-4 sm:grid-cols-2">
              <div>
                <label className="block text-xs font-semibold tracking-wider text-ink uppercase">
                  Page Title
                </label>
                <input
                  type="text"
                  value={activePolicy.title || ''}
                  onChange={(e) => updatePolicy({ title: e.target.value })}
                  className="mt-1 w-full rounded-control border border-line bg-canvas px-3 py-2 text-sm text-ink focus:border-accent focus:outline-none"
                />
              </div>
              <div className="sm:col-span-2">
                <label className="block text-xs font-semibold tracking-wider text-ink uppercase">
                  Intro Paragraph
                </label>
                <textarea
                  rows={2}
                  value={activePolicy.intro || ''}
                  onChange={(e) => updatePolicy({ intro: e.target.value })}
                  className="mt-1 w-full rounded-control border border-line bg-canvas px-3 py-2 text-sm text-ink focus:border-accent focus:outline-none"
                />
              </div>
            </div>

            <div className="space-y-3">
              <div className="flex items-center justify-between">
                <span className="text-xs font-semibold tracking-wider text-ink uppercase">Sections</span>
                <Button type="button" variant="outline" size="sm" onClick={addSection}>
                  <FaIcon icon="plus" className="mr-1 h-3 w-3" />
                  Add section
                </Button>
              </div>
              {(activePolicy.sections || []).map((section, idx) => (
                <div key={idx} className="space-y-2 rounded-card border border-line bg-canvas p-3">
                  <div className="flex items-center justify-between gap-2">
                    <input
                      type="text"
                      value={section.heading || ''}
                      onChange={(e) => updateSection(idx, 'heading', e.target.value)}
                      placeholder="Section heading"
                      className="flex-1 rounded-control border border-line bg-surface px-2.5 py-1.5 text-sm font-semibold text-ink focus:border-accent focus:outline-none"
                    />
                    <button
                      type="button"
                      onClick={() => removeSection(idx)}
                      className="manage-icon-btn manage-icon-btn--danger"
                      title="Remove section"
                      aria-label="Remove section"
                    >
                      <FaIcon icon="xmark" className="h-3.5 w-3.5" />
                    </button>
                  </div>
                  <textarea
                    rows={3}
                    value={(section.paragraphs || []).join('\n\n')}
                    onChange={(e) =>
                      updateSection(
                        idx,
                        'paragraphs',
                        e.target.value.split(/\n{2,}/).map((p) => p.trim()).filter(Boolean),
                      )
                    }
                    placeholder="Paragraphs separated by a blank line..."
                    className="w-full rounded-control border border-line bg-surface px-2.5 py-1.5 text-xs text-ink focus:border-accent focus:outline-none"
                  />
                </div>
              ))}
            </div>
          </div>
        ) : (
          <p className="text-sm text-muted">No editable policies found.</p>
        )}
      </div>

      <div className="flex justify-end">
        <Button type="submit" disabled={isSavingConfig}>
          {isSavingConfig ? 'Saving...' : 'Save policies & logo'}
        </Button>
      </div>
    </form>
  )
}
