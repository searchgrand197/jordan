import { FontAwesomeIcon } from '@fortawesome/react-fontawesome'
import {
  faAnglesLeft,
  faAnglesRight,
  faArrowDown,
  faArrowUp,
  faAward,
  faBan,
  faBars,
  faBox,
  faChartSimple,
  faCheck,
  faChevronLeft,
  faChevronRight,
  faClipboardList,
  faEnvelope,
  faEye,
  faFilter,
  faFolder,
  faGear,
  faGraduationCap,
  faGripVertical,
  faHouse,
  faLayerGroup,
  faMap,
  faPen,
  faPlus,
  faRightFromBracket,
  faSearch,
  faStar,
  faStore,
  faTag,
  faTicket,
  faTrash,
  faUsers,
  faWandMagicSparkles,
  faXmark,
} from '@fortawesome/free-solid-svg-icons'

const ICONS = {
  home: faHouse,
  orders: faClipboardList,
  products: faBox,
  picks: faLayerGroup,
  categories: faFolder,
  storefront: faStore,
  reviews: faStar,
  coupons: faTicket,
  customers: faUsers,
  looks: faWandMagicSparkles,
  courses: faGraduationCap,
  mail: faEnvelope,
  map: faMap,
  settings: faGear,
  search: faSearch,
  plus: faPlus,
  pen: faPen,
  trash: faTrash,
  check: faCheck,
  xmark: faXmark,
  eye: faEye,
  filter: faFilter,
  store: faStore,
  logout: faRightFromBracket,
  bars: faBars,
  tag: faTag,
  grip: faGripVertical,
  up: faArrowUp,
  down: faArrowDown,
  chevronLeft: faChevronLeft,
  chevronRight: faChevronRight,
  anglesLeft: faAnglesLeft,
  anglesRight: faAnglesRight,
  chart: faChartSimple,
  award: faAward,
  generator: faWandMagicSparkles,
  groups: faLayerGroup,
}

/**
 * Font Awesome icon for the owner portal. Pass a known key from ICONS.
 */
export default function FaIcon({ icon, className = 'h-4 w-4', fixedWidth = true }) {
  const definition = ICONS[icon] || faTag
  return (
    <FontAwesomeIcon
      icon={definition}
      className={className}
      fixedWidth={fixedWidth}
      aria-hidden="true"
    />
  )
}
