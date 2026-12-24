import { useEffect, useRef, useState } from 'react'
import { Link, Navigate, useLocation, useNavigate } from 'react-router-dom'
import { api } from '../api.js'
import { useApp } from '../app-context.js'
import { AddressBook } from './Addresses.jsx'
import { ROLE } from '../format.js'
import { Avatar, CardTitle, Field, Form } from '../ui.jsx'
import { useFetch } from '../useFetch.js'

const GSI_SRC = 'https://accounts.google.com/gsi/client'

function loadGoogleScript() {
  if (window.google?.accounts?.id) return Promise.resolve()
  const existing = document.querySelector(`script[src="${GSI_SRC}"]`)
  if (existing) {
    return new Promise((resolve, reject) => {
      if (window.google?.accounts?.id) return resolve()
      existing.addEventListener('load', () => resolve(), { once: true })
      existing.addEventListener('error', () => reject(new Error('Không tải được dịch vụ Google Sign-In.')), { once: true })
    })
  }
  return new Promise((resolve, reject) => {
    const s = document.createElement('script')
    s.src = GSI_SRC
    s.async = true
    s.defer = true
    s.onload = () => resolve()
    s.onerror = () => reject(new Error('Không tải được dịch vụ Google Sign-In.'))
    document.head.appendChild(s)
  })
}

function GoogleSignIn({ mode = 'login' }) {
  const { signIn, notify } = useApp()
  const { data } = useFetch('/auth/providers')
  const clientId = data?.googleClientId || ''
  const btnRef = useRef(null)
  const [busy, setBusy] = useState(false)
  const [ready, setReady] = useState(false)
  const signInRef = useRef(signIn)
  const notifyRef = useRef(notify)
  useEffect(() => {
    signInRef.current = signIn
    notifyRef.current = notify
  }, [signIn, notify])

  useEffect(() => {
    if (!clientId) return
    let active = true
    loadGoogleScript()
      .then(() => {
        if (!active || !btnRef.current || !window.google?.accounts?.id) return
        window.google.accounts.id.initialize({
          client_id: clientId,
          callback: async (res) => {
            if (!res?.credential) return
            setBusy(true)
            try {
              const session = await api('/auth/google', { method: 'POST', body: { idToken: res.credential } })
              signInRef.current(session)
              notifyRef.current('Đăng nhập bằng Google thành công!')
            } catch (e) {
              notifyRef.current(e.message, 'danger')
            } finally {
              setBusy(false)
            }
          },
        })
        btnRef.current.innerHTML = ''
        const width = Math.min(400, Math.max(240, Math.floor(btnRef.current.offsetWidth || 340)))
        window.google.accounts.id.renderButton(btnRef.current, {
          type: 'standard',
          theme: 'outline',
          size: 'large',
          shape: 'rectangular',
          text: mode === 'register' ? 'signup_with' : 'continue_with',
          locale: 'vi',
          width,
        })
        setReady(true)
      })
      .catch(() => {})
    return () => { active = false }
  }, [clientId, mode])

  if (!clientId) return null
  return (
    <div className="auth-google">
      <div className="auth-divider"><span>hoặc dùng tài khoản Google</span></div>
      <div className="auth-google-slot" ref={btnRef} aria-busy={busy} />
      {busy && <p className="small text-secondary text-center mt-2 mb-0">Đang xác thực với Google...</p>}
      {!ready && !busy && <p className="small text-secondary text-center mt-2 mb-0">Đang tải nút đăng nhập Google...</p>}
    </div>
  )
}

function useForm(initial) {
  const [form, setForm] = useState(initial)
  return { form, bind: (k) => ({ value: form[k], onChange: (e) => setForm({ ...form, [k]: e.target.value }) }) }
}

const AuthLayout = ({ title, text, children }) => (
  <div className="auth">
    <div className="suggest-side p-5">
      <span className="spark"><i className="bi bi-droplet-half" aria-hidden="true" /></span>
      <h2>Đồ sạch thơm,<br /><span className="grad-text">không cần ra khỏi nhà.</span></h2>
      <ul className="check-list">
        {['Đặt đơn online trong vài phút', 'Hẹn giờ thu gom và giao trả', 'Theo dõi tiến độ từng bước', 'Thanh toán tiền mặt hoặc QR'].map((t) => <li key={t}><i className="bi bi-check-lg" aria-hidden="true" />{t}</li>)}
      </ul>
    </div>
    <div className="auth-form">
      <h1 className="h2">{title}</h1>
      <p className="text-secondary mb-4">{text}</p>
      {children}
    </div>
  </div>
)

const phoneProps = { type: 'tel', icon: 'telephone', required: true, pattern: '0\\d{9}', title: '10 chữ số, bắt đầu bằng 0', autoComplete: 'tel' }
const SUBMIT = 'btn btn-primary btn-lg w-100 mt-1'

/** Đã đăng nhập thì chuyển về trang đang xem dở, hoặc trang mặc định theo vai trò. */
function useAfterAuth() {
  const { user } = useApp()
  const from = useLocation().state?.from
  if (!user) return null
  return <Navigate to={from ?? (user.role === 'Customer' ? '/' : '/don-hang')} replace />
}

export function Login({ initialForgot = false }) {
  const { signIn, notify } = useApp()
  const { form, bind } = useForm({ email: '', password: '' })
  const [forgot, setForgot] = useState(initialForgot)
  const [reset, setReset] = useState({ email: '', code: '', newPassword: '', demoCode: '', step: 1 })
  const redirect = useAfterAuth()
  const location = useLocation()
  if (redirect) return redirect
  const sendOtp = async () => {
    const res = await api('/auth/forgot-password', { method: 'POST', body: { email: reset.email } })
    notify(res.message)
    setReset((r) => ({ ...r, step: 2, demoCode: res.demoCode || '' }))
  }
  const doReset = async () => {
    const res = await api('/auth/reset-password', { method: 'POST', body: { email: reset.email, code: reset.code, newPassword: reset.newPassword } })
    notify(res.message)
    setForgot(false)
    setReset({ email: '', code: '', newPassword: '', demoCode: '', step: 1 })
  }
  if (forgot) {
    return (
      <AuthLayout title="Quên mật khẩu" text="Nhập email đã đăng ký, tiệm sẽ gửi mã OTP 6 chữ số vào email đó.">
        {reset.step === 1 ? (
          <Form submit="Gửi mã OTP" buttonClass={SUBMIT} onSubmit={sendOtp}>
            <Field label="Email tài khoản" icon="envelope" type="email" required placeholder="ban@email.com" value={reset.email} onChange={(e) => setReset({ ...reset, email: e.target.value })} />
          </Form>
        ) : (
          <Form submit="Đặt lại mật khẩu" buttonClass={SUBMIT} onSubmit={doReset}>
            {reset.demoCode && (
              <div className="alert alert-info py-2 small mb-3">
                <i className="bi bi-key me-1" aria-hidden="true" />Mã OTP thử nghiệm (Development): <strong className="fs-6">{reset.demoCode}</strong>
              </div>
            )}
            <p className="small text-secondary">Mã đã gửi tới <strong>{reset.email}</strong> (hiệu lực 15 phút). Không thấy thư? Kiểm tra mục Spam hoặc <button type="button" className="btn btn-link btn-sm p-0 align-baseline" onClick={() => sendOtp().catch((e) => notify(e.message, 'danger'))}>gửi lại mã</button>.</p>
            <Field label="Mã OTP (6 chữ số)" icon="shield-lock" inputMode="numeric" autoComplete="one-time-code" required maxLength={10} placeholder="Nhập mã 6 số" value={reset.code} onChange={(e) => setReset({ ...reset, code: e.target.value })} />
            <Field label="Mật khẩu mới (từ 6 ký tự)" icon="key" type="password" required minLength={6} autoComplete="new-password" value={reset.newPassword} onChange={(e) => setReset({ ...reset, newPassword: e.target.value })} />
          </Form>
        )}
        <p className="mt-4 mb-0 text-center text-secondary">
          <button type="button" className="btn btn-link p-0 fw-semibold" onClick={() => { setForgot(false); setReset({ email: '', code: '', newPassword: '', demoCode: '', step: 1 }) }}>← Quay lại đăng nhập</button>
        </p>
      </AuthLayout>
    )
  }
  return (
    <AuthLayout title="Đăng nhập" text="Chào mừng bạn quay lại.">
      <Form submit="Đăng nhập" buttonClass={SUBMIT} onSubmit={async () => signIn(await api('/auth/login', { method: 'POST', body: form }))}>
        <Field label="Email" icon="envelope" type="email" required autoComplete="username" placeholder="ban@email.com" {...bind('email')} />
        <Field label="Mật khẩu" icon="lock" type="password" required autoComplete="current-password" placeholder="Nhập mật khẩu" {...bind('password')} />
        <div className="text-end mb-3"><button type="button" className="btn btn-link btn-sm p-0" onClick={() => { setForgot(true); setReset((r) => ({ ...r, email: form.email })) }}>Quên mật khẩu?</button></div>
      </Form>
      <GoogleSignIn mode="login" />
      <p className="mt-4 mb-0 text-center text-secondary">Chưa có tài khoản? <Link className="fw-semibold" to="/dang-ky" state={location.state}>Đăng ký</Link></p>
    </AuthLayout>
  )
}

export function Register() {
  const { signIn } = useApp()
  const { form, bind } = useForm({ fullName: '', email: '', phone: '', address: '', password: '', confirm: '' })
  const redirect = useAfterAuth()
  if (redirect) return redirect
  const submit = async () => {
    if (form.password !== form.confirm) throw new Error('Mật khẩu nhập lại không khớp.')
    signIn(await api('/auth/register', { method: 'POST', body: form }))
  }
  return (
    <AuthLayout title="Đăng ký tài khoản" text="Tạo tài khoản để đặt giặt và theo dõi đơn.">
      <Form submit="Đăng ký" buttonClass={SUBMIT} onSubmit={submit}>
        <div className="row g-3 mb-3">
          <Field className="col-12" label="Họ tên" icon="person" required maxLength={100} autoComplete="name" {...bind('fullName')} />
          <Field className="col-md-7" label="Email" icon="envelope" type="email" required autoComplete="email" {...bind('email')} />
          <Field className="col-md-5" label="Số điện thoại" {...phoneProps} {...bind('phone')} />
          <Field className="col-12" label="Địa chỉ" icon="geo-alt" maxLength={250} {...bind('address')} />
          <Field className="col-md-6" label="Mật khẩu (từ 6 ký tự)" icon="lock" type="password" required minLength={6} autoComplete="new-password" {...bind('password')} />
          <Field className="col-md-6" label="Nhập lại mật khẩu" icon="lock" type="password" required autoComplete="new-password" {...bind('confirm')} />
        </div>
      </Form>
      <GoogleSignIn mode="register" />
      <p className="mt-4 mb-0 text-center text-secondary">Đã có tài khoản? <Link className="fw-semibold" to="/dang-nhap">Đăng nhập</Link></p>
    </AuthLayout>
  )
}

function LoyaltyCard() {
  const { data: loyalty } = useFetch('/auth/loyalty')
  if (!loyalty || !loyalty.everyOrders || !loyalty.discountAmount) return null
  const pct = Math.min(100, Math.round((loyalty.progress / loyalty.everyOrders) * 100))
  return (
    <div className="card mb-4"><div className="card-pad">
      <div className="d-flex flex-wrap justify-content-between align-items-center gap-2 mb-2">
        <div className="fw-semibold"><i className="bi bi-award-fill text-warning me-2" aria-hidden="true" />Khách hàng thân thiết</div>
        {loyalty.eligible
          ? <span className="pill pill-success">Đủ điều kiện giảm {loyalty.discountAmount.toLocaleString('vi-VN')}đ cho đơn tiếp theo</span>
          : <span className="small text-secondary">Đã hoàn thành <strong>{loyalty.progress}/{loyalty.everyOrders}</strong> đơn (còn {loyalty.remaining} đơn để giảm {loyalty.discountAmount.toLocaleString('vi-VN')}đ)</span>}
      </div>
      <div className="progress-thin" aria-hidden="true"><span style={{ width: `${pct}%` }} /></div>
    </div></div>
  )
}

export function Profile() {
  const { user, setUser, signIn, notify } = useApp()
  const profile = useForm({ fullName: user.fullName, phone: user.phone, address: user.address })
  const pass = useForm({ currentPassword: '', newPassword: '', confirmPassword: '' })
  const navigate = useNavigate()
  const saveProfile = async () => {
    setUser(await api('/auth/me', { method: 'PUT', body: profile.form }))
    notify('Đã lưu thông tin.')
  }
  const changePassword = async () => {
    if (pass.form.newPassword !== pass.form.confirmPassword) throw new Error('Mật khẩu mới nhập lại không khớp.')
    signIn(await api('/auth/change-password', { method: 'POST', body: { currentPassword: pass.form.currentPassword, newPassword: pass.form.newPassword } }))
    notify('Đã đổi mật khẩu.')
    navigate(user.role === 'Customer' ? '/' : '/don-hang')
  }
  return (
    <>
      <header className="profile-banner">
        <Avatar name={user.fullName} className="lg" />
        <div>
          <h1>{user.fullName}</h1>
          <div>{user.email} · {ROLE[user.role]}</div>
        </div>
      </header>
      {user.role === 'Customer' && <LoyaltyCard />}
      <div className="row g-4">
        <div className="col-lg-7">
          <div className="card h-100"><div className="card-pad">
            <CardTitle icon="person-vcard" title="Thông tin cá nhân" />
            <Form submit="Lưu thay đổi" buttonClass="btn btn-primary" onSubmit={saveProfile}>
              <div className="row g-3 mb-3">
                <Field className="col-md-7" label="Họ tên" icon="person" required maxLength={100} {...profile.bind('fullName')} />
                <Field className="col-md-5" label="Số điện thoại" {...phoneProps} {...profile.bind('phone')} />
                <Field className="col-12" label="Địa chỉ" icon="geo-alt" maxLength={250} {...profile.bind('address')} />
              </div>
            </Form>
          </div></div>
        </div>
        <div className="col-lg-5">
          <div className="card h-100"><div className="card-pad">
            <CardTitle icon="shield-lock" title="Đổi mật khẩu" />
            <Form submit="Đổi mật khẩu" buttonClass="btn btn-outline-primary" onSubmit={changePassword}>
              <Field label="Mật khẩu hiện tại" icon="lock" type="password" required autoComplete="current-password" {...pass.bind('currentPassword')} />
              <Field label="Mật khẩu mới (từ 6 ký tự)" icon="key" type="password" required minLength={6} autoComplete="new-password" {...pass.bind('newPassword')} />
              <Field label="Xác nhận mật khẩu mới" icon="key" type="password" required minLength={6} autoComplete="new-password" {...pass.bind('confirmPassword')} />
            </Form>
          </div></div>
        </div>
      </div>
      {user.role === 'Customer' && <AddressBook />}
    </>
  )
}
