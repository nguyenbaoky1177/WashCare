import { lazy, startTransition, Suspense, useEffect, useState } from 'react'
import { Link, Navigate, NavLink, Route, Routes, useLocation, useNavigate } from 'react-router-dom'
import { api } from './api.js'
import { useApp } from './app-context.js'
import Bell from './Bell.jsx'
import { ROLE } from './format.js'
import Home from './pages/Home.jsx'
import { on } from './realtime.js'
import SupportChatWidget from './SupportChatWidget.jsx'
import { Avatar, Empty, Loading } from './ui.jsx'
import { useFetch } from './useFetch.js'

// Tách mã nguồn theo từng trang (Code Splitting) để trang chủ tải nhanh hơn trên mạng di động.
const Login = lazy(() => import('./pages/Account.jsx').then((m) => ({ default: m.Login })))
const Register = lazy(() => import('./pages/Account.jsx').then((m) => ({ default: m.Register })))
const Profile = lazy(() => import('./pages/Account.jsx').then((m) => ({ default: m.Profile })))
const AuditLog = lazy(() => import('./pages/AuditLog.jsx'))
const Checkout = lazy(() => import('./pages/Checkout.jsx'))
const Dashboard = lazy(() => import('./pages/Dashboard.jsx'))
const Messages = lazy(() => import('./pages/Messages.jsx'))
const OrderDetail = lazy(() => import('./pages/OrderDetail.jsx'))
const Orders = lazy(() => import('./pages/Orders.jsx'))
const Services = lazy(() => import('./pages/Services.jsx'))
const Trips = lazy(() => import('./pages/Trips.jsx'))
const Users = lazy(() => import('./pages/Users.jsx'))
const StaffVouchers = lazy(() => import('./pages/Vouchers.jsx'))
const CustomerVouchers = lazy(() => import('./pages/Vouchers.jsx').then((m) => ({ default: m.CustomerVouchers })))

const YEAR = new Date().getFullYear()

function Guard({ roles, fallback = '/', children }) {
  const { user } = useApp()
  const location = useLocation()
  if (!user) return <Navigate to="/dang-nhap" state={{ from: location.pathname }} replace />
  if (roles && !roles.includes(user.role)) return <Navigate to={fallback} replace />
  return children
}

function useLogout() {
  const { signOut, setCart } = useApp()
  const navigate = useNavigate()
  return () => {
    navigate('/', { replace: true })
    startTransition(() => {
      signOut()
      setCart({})
    })
  }
}

const THEME_KEY = 'washcare_theme'

function useTheme() {
  const [theme, setTheme] = useState(() => {
    try { return localStorage.getItem(THEME_KEY) === 'dark' ? 'dark' : 'light' } catch { return 'light' }
  })
  useEffect(() => {
    document.documentElement.dataset.theme = theme
    document.documentElement.setAttribute('data-bs-theme', theme)
    try { localStorage.setItem(THEME_KEY, theme) } catch {}
  }, [theme])
  return [theme, () => setTheme((t) => (t === 'dark' ? 'light' : 'dark'))]
}

function ThemeToggle({ theme, onToggle }) {
  const dark = theme === 'dark'
  return (
    <button
      type="button"
      className="btn btn-ghost btn-icon theme-toggle"
      aria-label={dark ? 'Chuyển sang giao diện sáng' : 'Chuyển sang giao diện tối'}
      title={dark ? 'Giao diện sáng' : 'Giao diện tối'}
      onClick={onToggle}
    >
      <i className={`bi bi-${dark ? 'sun-fill text-warning' : 'moon-stars'} fs-5`} aria-hidden="true" />
    </button>
  )
}

const Brand = ({ name, onClick }) => (
  <Link className="navbar-brand text-decoration-none" to="/" onClick={onClick}>
    <span className="brand-mark"><i className="bi bi-droplet-fill" aria-hidden="true" /></span>{name}
  </Link>
)

/** Thanh trên cùng cho khách. */
function Topbar({ name, theme, onToggleTheme }) {
  const { user, cart } = useApp()
  const logout = useLogout()
  const [open, setOpen] = useState(false)
  const count = Object.keys(cart).length
  const close = () => setOpen(false)
  const link = (to, text) => <li className="nav-item"><NavLink className="nav-link" to={to} end onClick={close}>{text}</NavLink></li>
  const authControls = user ? (
    <>
      <NavLink className="user-chip" to="/tai-khoan" onClick={close}><Avatar name={user.fullName} /><span>{user.fullName}<small>{ROLE[user.role]}</small></span></NavLink>
      <button type="button" className="btn btn-ghost btn-icon" aria-label="Đăng xuất" title="Đăng xuất" onClick={() => { close(); logout() }}><i className="bi bi-box-arrow-right fs-5" /></button>
    </>
  ) : (
    <>
      <Link className="btn btn-ghost" to="/dang-nhap" onClick={close}>Đăng nhập</Link>
      <Link className="btn btn-primary" to="/dang-ky" onClick={close}>Đăng ký<i className="bi bi-arrow-right" aria-hidden="true" /></Link>
    </>
  )
  return (
    <nav className="navbar navbar-expand-lg sticky-top topbar">
      <div className="container">
        <Brand name={name} onClick={close} />
        <div className="d-flex align-items-center gap-1 ms-auto ms-lg-2 order-lg-3">
          <ThemeToggle theme={theme} onToggle={onToggleTheme} />
          {user?.role === 'Customer' && <Bell key={user.id} />}
          <button className="navbar-toggler btn-icon border-0" type="button" aria-label="Mở menu" aria-expanded={open} onClick={() => setOpen(!open)}><i className={`bi bi-${open ? 'x-lg' : 'list'} fs-3`} aria-hidden="true" /></button>
        </div>
        <div className="d-none d-lg-flex align-items-center gap-2 ms-2 order-lg-4">
          {authControls}
        </div>
        <div className={`collapse navbar-collapse order-lg-2 ${open ? 'show' : ''}`}>
          <ul className="navbar-nav mx-auto gap-lg-1">
            {link('/', 'Dịch vụ')}
            {link('/dat-don', <>Đặt đơn{count > 0 && <span className="badge-count" key={count}>{count}</span>}</>)}
            {user && link('/don-hang', 'Đơn của tôi')}
            {link('/voucher', 'Kho voucher')}
          </ul>
          <div className="d-flex d-lg-none flex-wrap align-items-center gap-2 py-2 border-top mt-2">
            {authControls}
          </div>
        </div>
      </div>
    </nav>
  )
}

/** Khung làm việc có thanh bên cho nhân viên và quản trị. */
function Shell({ name, theme, onToggleTheme, children }) {
  const { user } = useApp()
  const logout = useLogout()
  const [open, setOpen] = useState(false)
  const [waitingChat, setWaitingChat] = useState(0)
  const close = () => setOpen(false)
  useEffect(() => {
    const esc = (e) => e.key === 'Escape' && close()
    window.addEventListener('keydown', esc)
    return () => window.removeEventListener('keydown', esc)
  }, [])
  useEffect(() => {
    const refresh = () => {
      api('/chat/threads')
        .then((list) => setWaitingChat(Array.isArray(list) ? list.filter((t) => t.needsReply).length : 0))
        .catch(() => {})
    }
    refresh()
    const offChat = on('chat', refresh)
    const offResync = on('resync', refresh)
    return () => { offChat(); offResync() }
  }, [])
  const link = (to, icon, text, badge = 0) => (
    <NavLink className="side-link" to={to} end={to === '/'} onClick={close}>
      <i className={`bi bi-${icon}`} aria-hidden="true" />
      <span>{text}</span>
      {badge > 0 && <span className="side-badge">{badge > 99 ? '99+' : badge}</span>}
    </NavLink>
  )
  return (
    <div className="shell">
      <aside className={`sidebar ${open ? 'open' : ''}`}>
        <Brand name={name} onClick={close} />
        <nav aria-label="Vận hành">
          <div className="side-label">Vận hành</div>
          {link('/don-hang', 'inboxes', 'Xử lý đơn')}
          {link('/giao-nhan', 'truck', 'Giao nhận')}
          {link('/tin-nhan', 'chat-dots', 'Tin nhắn', waitingChat)}
          {link('/kho-voucher', 'ticket-perforated', 'Kho voucher')}
          {link('/', 'grid', 'Dịch vụ')}
        </nav>
        {user.role === 'Admin' && (
          <nav aria-label="Quản trị">
            <div className="side-label">Quản trị</div>
            {link('/quan-tri/thong-ke', 'bar-chart-line', 'Thống kê')}
            {link('/quan-tri/dich-vu', 'tags', 'Bảng giá')}
            {link('/quan-tri/tai-khoan', 'people', 'Tài khoản')}
            {link('/quan-tri/nhat-ky', 'journal-text', 'Nhật ký')}
          </nav>
        )}
        <div className="side-user">
          <Avatar name={user.fullName} />
          <Link to="/tai-khoan" onClick={close} className="text-truncate">{user.fullName}<small>{ROLE[user.role]}</small></Link>
          <button type="button" aria-label="Đăng xuất" title="Đăng xuất" onClick={logout}><i className="bi bi-box-arrow-right" /></button>
        </div>
      </aside>
      {open && <button type="button" className="side-backdrop" aria-label="Đóng menu" onClick={close} />}
      <div className="shell-main">
        <div className="shell-bar topbar">
          <span className="d-lg-none"><Brand name={name} /></span>
          <div className="d-flex align-items-center gap-1 ms-auto">
            <ThemeToggle theme={theme} onToggle={onToggleTheme} />
            <Bell key={user.id} />
            <button type="button" className="btn btn-ghost btn-icon d-lg-none" aria-label="Mở menu" aria-expanded={open} onClick={() => setOpen(true)}><i className="bi bi-list fs-3" /></button>
          </div>
        </div>
        <main className="shell-content">{children}</main>
      </div>
    </div>
  )
}

function Footer({ name, shop }) {
  const { user } = useApp()
  return (
    <footer className="site-footer pt-5 pb-4 small">
      <div className="container">
        <div className="row g-4">
          <div className="col-lg-4">
            <Brand name={name} />
            <p className="mt-3 mb-0" style={{ maxWidth: 320 }}>Dịch vụ giặt sấy, giặt hấp, giặt giày và đồ gia dụng, thu gom và giao trả tận nơi.</p>
          </div>
          <nav className="col-sm-4 col-lg-2" aria-label="Liên kết cuối trang">
            <h2>Khám phá</h2>
            <ul className="list-unstyled d-grid gap-2 mb-0">
              <li><Link to="/">Dịch vụ & bảng giá</Link></li>
              <li><Link to="/dat-don">Đặt đơn</Link></li>
              <li>{user ? <Link to="/don-hang">Đơn của tôi</Link> : <Link to="/dang-nhap">Đăng nhập</Link>}</li>
            </ul>
          </nav>
          <div className="col-sm-4 col-lg-4">
            <h2>Liên hệ</h2>
            {shop?.shopAddress && <p className="mb-2"><i className="bi bi-geo-alt me-2" />{shop.shopAddress}</p>}
            {shop?.shopPhone && <p className="mb-0"><i className="bi bi-telephone me-2" /><a href={`tel:${shop.shopPhone}`}>{shop.shopPhone}</a></p>}
          </div>
          <div className="col-sm-4 col-lg-2">
            <h2>Giờ mở cửa</h2>
            <p className="mb-0"><i className="bi bi-clock me-2" />{shop?.openHour ?? 7}:00 – {shop?.closeHour ?? 21}:00<br />Tất cả các ngày</p>
          </div>
        </div>
        <div className="border-top border-secondary border-opacity-25 mt-4 pt-3">© {YEAR} {name}</div>
      </div>
    </footer>
  )
}

export default function App() {
  const { user } = useApp()
  const { pathname } = useLocation()
  const [theme, toggleTheme] = useTheme()
  const { data: shop } = useFetch(`/settings?p=${pathname}`)
  const name = shop?.shopName ?? 'WashCare'
  const staff = user && user.role !== 'Customer'
  const admin = (el) => <Guard roles={['Admin']}>{el}</Guard>
  useEffect(() => {
    window.scrollTo({ top: 0, behavior: 'instant' }) // không return: trình duyệt mới trả về Promise
  }, [pathname])

  const routes = (
    <div className="page" key={`${user?.id ?? 0}${pathname}`}>
      <Suspense fallback={<Loading />}>
        <Routes>
          <Route path="/" element={<Home />} />
          <Route path="/dang-nhap" element={<Login />} />
          <Route path="/quen-mat-khau" element={<Login initialForgot />} />
          <Route path="/dang-ky" element={<Register />} />
          <Route path="/dat-don" element={<Guard roles={['Customer']} fallback="/don-hang"><Checkout /></Guard>} />
          <Route path="/don-hang" element={<Guard><Orders /></Guard>} />
          <Route path="/don-hang/:id" element={<Guard><OrderDetail /></Guard>} />
          <Route path="/voucher" element={<CustomerVouchers />} />
          <Route path="/giao-nhan" element={<Guard roles={['Staff', 'Admin']}><Trips /></Guard>} />
          <Route path="/tin-nhan" element={<Guard roles={['Staff', 'Admin']}><Messages /></Guard>} />
          <Route path="/kho-voucher" element={<Guard roles={['Staff', 'Admin']}><StaffVouchers /></Guard>} />
          <Route path="/tai-khoan" element={<Guard><Profile /></Guard>} />
          <Route path="/quan-tri/thong-ke" element={admin(<Dashboard />)} />
          <Route path="/quan-tri/dich-vu" element={admin(<Services />)} />
          <Route path="/quan-tri/tai-khoan" element={admin(<Users />)} />
          <Route path="/quan-tri/nhat-ky" element={admin(<AuditLog />)} />
          <Route path="*" element={<Empty icon="compass" title="404 · Không tìm thấy trang" text="Đường dẫn bạn mở không tồn tại."><Link className="btn btn-primary" to="/">Về trang chủ</Link></Empty>} />
        </Routes>
      </Suspense>
    </div>
  )

  if (staff) return <Shell name={name} theme={theme} onToggleTheme={toggleTheme}>{routes}</Shell>
  return (
    <>
      <Topbar name={name} theme={theme} onToggleTheme={toggleTheme} />
      <main className="container py-4 flex-grow-1">{routes}</main>
      <Footer name={name} shop={shop} />
      <SupportChatWidget />
    </>
  )
}
