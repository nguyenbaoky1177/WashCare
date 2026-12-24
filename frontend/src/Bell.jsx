import { useCallback, useEffect, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { api } from './api.js'
import { useApp } from './app-context.js'
import { dateTime } from './format.js'
import { on } from './realtime.js'

const ICON = { Action: ['exclamation-circle-fill', 'text-warning'], Important: ['info-circle-fill', 'text-primary'], Info: ['bell', 'text-secondary'] }
const sameDay = (a, b) => a.toDateString() === b.toDateString()
const group = (at) => {
  const d = new Date(at)
  const today = new Date()
  if (sameDay(d, today)) return 'Hôm nay'
  if (sameDay(d, new Date(today.getTime() - 86400000))) return 'Hôm qua'
  return 'Trước đó'
}

/**
 * Trung tâm thông báo: lịch sử lưu trên máy chủ (vẫn xem được khi push không tới), số chưa đọc đồng bộ
 * giữa các thiết bị, thông báo mới đến qua realtime. Tab đang ẩn thì hiện thông báo của trình duyệt (nếu cho phép).
 */
export default function Bell({ className = '' }) {
  const { notify } = useApp()
  const navigate = useNavigate()
  const [items, setItems] = useState(null)
  const [unread, setUnread] = useState(0)
  const [hasMore, setHasMore] = useState(false)
  const [open, setOpen] = useState(false)
  const [perm, setPerm] = useState(() => (typeof Notification === 'undefined' ? 'unsupported' : Notification.permission))

  const load = useCallback(() => {
    api('/notifications?limit=20').then((r) => { setItems(r.items); setUnread(r.unread); setHasMore(r.hasMore) }).catch(() => {})
  }, [])
  useEffect(load, [load])

  useEffect(() => {
    const offs = [
      on('notification', (n) => {
        setItems((list) => (list?.some((x) => x.id === n.id) ? list : [n, ...(list ?? [])]))
        setUnread((u) => u + 1)
        if (document.visibilityState === 'visible') notify(n.title, n.priority === 'Action' ? 'warning' : 'success')
        else if (perm === 'granted') {
          const sys = new Notification(n.title, { body: n.body, tag: `n${n.id}` })
          sys.onclick = () => { window.focus(); if (n.orderId) navigate(`/don-hang/${n.orderId}`) }
        }
      }),
      on('notifications-read', ({ id, unread: u }) => {
        setUnread(u)
        setItems((list) => list?.map((x) => (id == null || x.id === id ? { ...x, read: true } : x)))
      }),
      on('resync', load),
    ]
    return () => offs.forEach((f) => f())
  }, [notify, navigate, perm, load])

  const more = () => api(`/notifications?limit=20&before=${items.at(-1).id}`).then((r) => { setItems([...items, ...r.items]); setHasMore(r.hasMore) }).catch((e) => notify(e.message, 'danger'))
  const markAll = () => api('/notifications/read-all', { method: 'POST' }).then((r) => { setUnread(r.unread); setItems(items.map((x) => ({ ...x, read: true }))) }).catch((e) => notify(e.message, 'danger'))
  const openItem = (n) => {
    setOpen(false)
    if (!n.read) {
      setItems(items.map((x) => (x.id === n.id ? { ...x, read: true } : x)))
      api(`/notifications/${n.id}/read`, { method: 'POST' }).then((r) => setUnread(r.unread)).catch(() => {})
    }
    if (n.orderId) navigate(`/don-hang/${n.orderId}`)
  }
  const askPermission = () => Notification.requestPermission().then(setPerm)

  return (
    <div className={`bell ${className}`.trim()} onKeyDown={(e) => e.key === 'Escape' && setOpen(false)}>
      <button type="button" className="btn btn-ghost btn-icon" aria-label={`Thông báo${unread ? `, ${unread} chưa đọc` : ''}`} aria-expanded={open} onClick={() => setOpen(!open)}>
        <i className="bi bi-bell fs-5" aria-hidden="true" />
        {unread > 0 && <span className="badge-count" aria-hidden="true">{unread > 99 ? '99+' : unread}</span>}
      </button>
      {open && <>
        <button type="button" className="bell-backdrop" aria-label="Đóng thông báo" onClick={() => setOpen(false)} />
        <div className="bell-panel">
          <div className="px-2 py-2 border-bottom d-flex justify-content-between align-items-center gap-2">
            <strong className="small">Thông báo{unread > 0 && ` · ${unread} chưa đọc`}</strong>
            {unread > 0 && <button type="button" className="btn btn-link btn-sm p-0" onClick={markAll}>Đánh dấu đã đọc hết</button>}
          </div>
          {perm === 'default' && (
            <button type="button" className="bell-item w-100 text-start border-0 small" onClick={askPermission}>
              <i className="bi bi-bell-fill me-2 text-primary" />Bật thông báo trên trình duyệt để không bỏ lỡ khi đang mở tab khác
            </button>
          )}
          {items === null && <p className="small text-secondary text-center my-3">Đang tải...</p>}
          {items?.length === 0 && <p className="small text-secondary text-center my-3">Chưa có thông báo nào.</p>}
          {items?.map((n, i) => {
            const g = group(n.createdAt)
            const head = i === 0 || group(items[i - 1].createdAt) !== g
            const [icon, color] = ICON[n.priority] ?? ICON.Info
            return (
              <div key={n.id}>
                {head && <div className="bell-group">{g}</div>}
                <button type="button" className={`bell-item w-100 text-start border-0 d-flex gap-2 ${n.read ? '' : 'unread'}`} onClick={() => openItem(n)}>
                  <i className={`bi bi-${icon} ${color} mt-1`} aria-hidden="true" />
                  <span className="flex-grow-1">
                    <strong>{n.title}</strong>
                    {n.body && <span className="d-block text-secondary">{n.body}</span>}
                    <small>{dateTime(n.createdAt)}</small>
                  </span>
                  {!n.read && <span className="unread-dot" aria-label="Chưa đọc" />}
                </button>
              </div>
            )
          })}
          {hasMore && <button type="button" className="btn btn-ghost btn-sm w-100 mt-1" onClick={more}>Xem thêm</button>}
        </div>
      </>}
    </div>
  )
}
