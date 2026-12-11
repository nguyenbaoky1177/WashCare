import { useEffect, useRef, useState } from 'react'
import { Link } from 'react-router-dom'
import { api } from './api.js'
import { useApp } from './context.jsx'
import { dateTime } from './format.js'
import { useFetch } from './ui.jsx'

const TITLES = {
  Received: 'Tiệm đã lấy đồ, đang mang về cân và kiểm tra',
  Quoted: 'Tiệm đã gửi báo giá, mời bạn xác nhận',
  Washing: 'Đồ của bạn đang được giặt',
  Done: 'Đồ đã giặt xong',
  Delivering: 'Nhân viên đang đi giao, vui lòng để ý điện thoại',
  Completed: 'Đơn đã hoàn thành',
  Returning: 'Tiệm sẽ trả lại đồ cho bạn',
  Cancelled: 'Đơn đã bị hủy',
}

const NOTE_FIRST = ['Kiểm tra đồ', 'Đã thu', 'Chưa nhận', 'Giao không thành công', 'Chưa lấy được', 'Chưa trả được', 'Hẹn giao', 'Hẹn trả', 'Tiệm không nhận', '[Hoàn tiền]', '[Admin hoàn tác]', 'Tiệm đã xử lý khiếu nại']

const title = ({ status, note, changedBy }) => {
  // Nhân viên: thông báo là việc khách vừa làm.
  if (changedBy) return `${changedBy}: ${note === 'Đặt đơn online' ? 'đặt đơn mới' : note}`
  if (NOTE_FIRST.some((p) => note.startsWith(p)) || note.includes('nhận phụ trách') || note.includes('bỏ nhận phụ trách')) return note
  return TITLES[status] ?? 'Đơn hàng có cập nhật'
}

/** Chuông thông báo (khách: tiệm cập nhật đơn; nhân viên: việc khách vừa làm); mốc đã xem đồng bộ trên DB. */
export default function Bell() {
  const { user, notify } = useApp()
  const key = `seen:${user.id}`
  const { data: raw } = useFetch('/orders/updates', 15000)
  const items = Array.isArray(raw) ? raw : raw?.items ?? null
  const serverSeen = Array.isArray(raw) ? 0 : raw?.lastSeenHistoryId ?? 0
  const [localSeen, setLocalSeen] = useState(() => Number(localStorage.getItem(key)) || 0)
  const seen = Math.max(localSeen, serverSeen)
  const [opened, setOpened] = useState(null) // mốc đã xem lúc mở, để còn tô mục mới
  const last = useRef(null)
  const newest = items?.[0]?.id ?? 0
  const unread = items?.filter((u) => u.id > seen).length ?? 0

  useEffect(() => {
    if (!items) return
    const fresh = last.current === null ? null : items.find((u) => u.id > last.current)
    if (fresh) notify(`${fresh.code}: ${title(fresh)}`)
    last.current = newest
  }, [items, newest, notify])

  const toggle = () => {
    if (opened !== null) return setOpened(null)
    setOpened(seen)
    if (newest > seen) {
      setLocalSeen(newest)
      localStorage.setItem(key, newest)
      api('/orders/updates/seen', { method: 'POST', body: { lastHistoryId: newest } }).catch(() => {})
    }
  }

  return (
    <div className="bell ms-auto ms-lg-2 order-lg-last" onKeyDown={(e) => e.key === 'Escape' && setOpened(null)}>
      <button type="button" className="btn btn-ghost btn-icon" aria-label={`Thông báo${unread ? `, ${unread} mới` : ''}`} aria-expanded={opened !== null} onClick={toggle}>
        <i className="bi bi-bell fs-5" aria-hidden="true" />
        {unread > 0 && <span className="badge-count" aria-hidden="true">{unread}</span>}
      </button>
      {opened !== null && <>
        <button type="button" className="bell-backdrop" aria-label="Đóng thông báo" onClick={() => setOpened(null)} />
        <div className="bell-panel">
          <div className="px-3 py-2 border-bottom d-flex justify-content-between align-items-center">
            <strong className="small">Thông báo</strong>
            {items?.length > 0 && <small className="text-secondary">{items.length} mục gần nhất</small>}
          </div>
          {!items?.length && <p className="small text-secondary text-center my-3">Chưa có thông báo nào.</p>}
          {items?.map((u) => (
            <Link key={u.id} className={`bell-item ${u.id > opened ? 'unread' : ''}`} to={`/don-hang/${u.orderId}`} onClick={() => setOpened(null)}>
              <strong>{title(u)}</strong>
              <small>{u.code} · {dateTime(u.at)}</small>
            </Link>
          ))}
        </div>
      </>}
    </div>
  )
}
