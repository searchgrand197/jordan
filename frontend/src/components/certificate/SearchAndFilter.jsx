export default function SearchAndFilter({
  search,
  onSearchChange,
  searchPlaceholder = 'Search…',
  filters = [],
  actions,
}) {
  return (
    <div className="cert-card mb-4 flex flex-col gap-3 p-3 sm:flex-row sm:flex-wrap sm:items-center sm:justify-between">
      <div className="flex min-w-0 flex-1 flex-col gap-2 sm:flex-row sm:items-center">
        <label className="sr-only" htmlFor="cert-search">
          Search
        </label>
        <input
          id="cert-search"
          className="cert-input max-w-md"
          value={search}
          onChange={(e) => onSearchChange(e.target.value)}
          placeholder={searchPlaceholder}
        />
        {filters.map((filter) => (
          <label key={filter.id} className="flex min-w-[9rem] flex-col gap-1 text-xs font-semibold text-[var(--cert-muted)]">
            <span className="sr-only">{filter.label}</span>
            <select
              aria-label={filter.label}
              className="cert-input"
              value={filter.value}
              onChange={(e) => filter.onChange(e.target.value)}
            >
              {filter.options.map((opt) => (
                <option key={opt.value || 'all'} value={opt.value}>
                  {opt.label}
                </option>
              ))}
            </select>
          </label>
        ))}
      </div>
      {actions ? <div className="flex flex-wrap gap-2">{actions}</div> : null}
    </div>
  )
}
