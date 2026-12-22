import { useCallback, useEffect, useId, useState } from 'react'
import { api, getToken } from './api.js'
import { on } from './realtime.js'
import { ENDED, PAYMENT, STATUS } from './format.js'
import { createPortal } from 'react-dom'

/**
 * Tải dữ liệu GET. `every` (ms): trang cần dữ liệu sống — tải lại khi có sự kiện realtime về đơn,
 * khi kết nối lại, khi quay lại tab, và định kỳ làm dự phòng nếu realtime không hoạt động.
 */
export function useFetch(path, every) {
  const [state, setState] = useState({ data: null, error: null })
  const [tick, setTick] = useState(0)
  const reload = useCallback(() => setTick((t) => t + 1), [])
  const setData = useCallback((data) => setState({ data, error: null, path }), [path])
  useEffect(() => {
    let alive = true
    api(path)
      .then((data) => alive && setState({ data, error: null, path }))
      // Giữ dữ liệu cũ nếu lần làm mới bị lỗi.
      .catch((e) => alive && setState((s) => ({ data: s.data, error: e.message, path })))
    return () => { alive = false }
  }, [path, tick])
  useEffect(() => {
    if (!every) return
    const t = setInterval(() => document.visibilityState === 'visible' && reload(), every)
    const visible = () => document.visibilityState === 'visible' && reload()
    document.addEventListener('visibilitychange', visible)
    const offs = [on('order', reload), on('resync', reload)]
    return () => { clearInterval(t); document.removeEventListener('visibilitychange', visible); offs.forEach((f) => f()) }
  }, [every, reload])
  return { ...state, reload, setData }
}

export function Loading({ error }) {
  if (error) return <div className="alert alert-danger" role="alert"><i className="bi bi-exclamation-triangle me-2" />{error}</div>
  return (
    <div role="status">
      <span className="visually-hidden">Đang tải</span>
      <div className="skeleton mb-3" style={{ height: 38, width: '40%' }} />
      <div className="row g-3 mb-3">{[0, 1, 2].map((i) => <div className="col-md-4" key={i}><div className="skeleton" style={{ height: 120 }} /></div>)}</div>
      <div className="skeleton" style={{ height: 240 }} />
    </div>
  )
}

export const StatusBadge = ({ value }) => <span className={`pill pill-${STATUS[value][1]}`}>{STATUS[value][0]}</span>
// Đơn hủy / trả lại đồ chưa thu tiền: 'Không thu tiền' thay cho 'Chưa thanh toán' để không ai đi đòi tiền.
export const PaymentBadge = ({ value, status }) => (ENDED.includes(status) && value !== 'Paid'
  ? <span className="pill">Không thu tiền</span>
  : <span className={`pill pill-${PAYMENT[value][1]}`}>{PAYMENT[value][0]}</span>)

export function PageHead({ eyebrow, title, text, children }) {
  return (
    <header className="page-head">
      <div>
        {eyebrow && <span className="eyebrow">{eyebrow}</span>}
        <h1>{title}</h1>
        {text && <p>{text}</p>}
      </div>
      {children && <div className="toolbar">{children}</div>}
    </header>
  )
}

export function CardTitle({ icon, step, title, children }) {
  return (
    <div className="card-title-row">
      {step ? <span className="step-no">{step}</span> : <span className="icon-tile"><i className={`bi bi-${icon}`} aria-hidden="true" /></span>}
      <h2>{title}</h2>
      {children && <div className="ms-auto">{children}</div>}
    </div>
  )
}

export function Empty({ icon, title, text, children }) {
  return (
    <div className="empty">
      <span className="icon-tile"><i className={`bi bi-${icon}`} aria-hidden="true" /></span>
      <h2 className="h5">{title}</h2>
      {text && <p className="text-secondary">{text}</p>}
      {children}
    </div>
  )
}

/** Hai chữ cái cuối của họ tên, VD "Trần Thu Hà" -> "TH". */
export const Avatar = ({ name = '', className = '' }) => (
  <span className={`avatar ${className}`} aria-hidden="true">{name.trim().split(/\s+/).slice(-2).map((w) => w[0]).join('').toUpperCase()}</span>
)

export const ServiceImage = ({ src, className = 'svc-thumb' }) => <img className={className} src={src || '/images/services/default.svg'} alt="" loading="lazy" />

/** Ảnh riêng tư qua API có Bearer token (nếu là URL công khai cũ thì hiển thị trực tiếp). */
export function AuthImage({ src, alt, className = 'scale-photo' }) {
  const isPrivate = src?.startsWith('/api/')
  const [blobUrl, setBlobUrl] = useState(null)

  useEffect(() => {
    if (!isPrivate) return
    let alive = true
    let objectUrl = null
    const token = getToken()
    fetch(src, { headers: token ? { Authorization: `Bearer ${token}` } : {} })
      .then((res) => (res.ok ? res.blob() : null))
      .then((blob) => {
        if (!alive || !blob) return
        objectUrl = URL.createObjectURL(blob)
        setBlobUrl(objectUrl)
      })
      .catch(() => {})
    return () => {
      alive = false
      if (objectUrl) URL.revokeObjectURL(objectUrl)
    }
  }, [src, isPrivate])

  const href = isPrivate ? blobUrl : src
  if (!href) return null
  return <a href={href} target="_blank" rel="noreferrer"><img src={href} alt={alt} className={className} /></a>
}

export function Field({ label, icon, className = 'mb-3', as: Tag = 'input', children, type, ...props }) {
  const id = useId()
  const [shown, setShown] = useState(false)
  const password = type === 'password'
  return (
    <div className={className}>
      <label className="form-label d-block mb-1" htmlFor={id}>{label}</label>
      <div className="field-wrap">
        {icon && <i className={`bi bi-${icon}`} aria-hidden="true" />}
        <Tag id={id} className={`${Tag === 'select' ? 'form-select' : 'form-control'} ${password ? 'has-toggle' : ''}`} type={password && shown ? 'text' : type} {...props}>{children}</Tag>
        {password && <button type="button" aria-label={shown ? 'Ẩn mật khẩu' : 'Hiện mật khẩu'} aria-pressed={shown} onClick={() => setShown(!shown)}><i className={`bi bi-eye${shown ? '-slash' : ''}`} /></button>}
      </div>
    </div>
  )
}

export function Modal({ title, onClose, children }) {
  useEffect(() => {
    const esc = (e) => e.key === 'Escape' && onClose()
    window.addEventListener('keydown', esc)
    document.body.style.overflow = 'hidden'
    return () => {
      window.removeEventListener('keydown', esc)
      document.body.style.overflow = ''
    }
  }, [onClose])
  // Portal ra body: modal nằm trong thẻ sticky (tạo stacking context riêng) sẽ bị phần tử khác đè lên.
  return createPortal(
    <div className="modal-back">
      <div className="card mx-auto" style={{ maxWidth: 640, maxHeight: 'calc(100vh - 2.5rem)', overflowY: 'auto' }} role="dialog" aria-modal="true" aria-label={title}>
        <div className="card-pad">
          <div className="d-flex justify-content-between align-items-center mb-3">
            <h2 className="h5 mb-0">{title}</h2>
            <button type="button" className="btn-close" aria-label="Đóng" onClick={onClose} />
          </div>
          {children}
        </div>
      </div>
    </div>,
    document.body,
  )
}

/** Form có trạng thái đang gửi và hiển thị lỗi, chặn bấm gửi hai lần. */
export function Form({ id, onSubmit, onCancel, submit, children, buttonClass = 'btn btn-primary w-100' }) {
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState(null)
  const handle = async (e) => {
    e.preventDefault()
    setBusy(true)
    setError(null)
    try {
      await onSubmit()
    } catch (err) {
      setError(err.message)
    } finally {
      setBusy(false)
    }
  }
  return (
    <form id={id} onSubmit={handle}>
      {children}
      {error && <div className="alert alert-danger py-2" role="alert"><i className="bi bi-exclamation-circle me-2" />{error}</div>}
      {onCancel ? (
        <div className="d-flex gap-2">
          <button type="button" className="btn btn-ghost" disabled={busy} onClick={onCancel}>Hủy</button>
          <button className={`${buttonClass} flex-fill`} disabled={busy}>{busy ? <><span className="spinner-border spinner-border-sm" aria-hidden="true" />Đang xử lý...</> : submit}</button>
        </div>
      ) : (
        <button className={buttonClass} disabled={busy}>{busy ? <><span className="spinner-border spinner-border-sm" aria-hidden="true" />Đang xử lý...</> : submit}</button>
      )}
    </form>
  )
}
