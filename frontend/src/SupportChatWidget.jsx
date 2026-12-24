import { useCallback, useEffect, useRef, useState } from 'react'
import { Link } from 'react-router-dom'
import { api, uploadImage } from './api.js'
import { useApp } from './app-context.js'
import { dateTime } from './format.js'
import { on } from './realtime.js'
import { AuthImage } from './ui.jsx'

export default function SupportChatWidget() {
  const { user, notify } = useApp()
  const [open, setOpen] = useState(false)
  const [orders, setOrders] = useState([])
  const [selectedOrderId, setSelectedOrderId] = useState(null) // null = hỗ trợ chung
  const [messages, setMessages] = useState([])
  const [text, setText] = useState('')
  const [sending, setSending] = useState(false)
  const [unread, setUnread] = useState(0)
  const listRef = useRef(null)

  const isCustomer = user?.role === 'Customer'

  const loadThreads = useCallback(() => {
    if (!isCustomer) return
    api('/chat/threads')
      .then((data) => setOrders(Array.isArray(data?.orders) ? data.orders : []))
      .catch(() => {})
  }, [isCustomer])

  const loadMessages = useCallback((orderId) => {
    if (!isCustomer) return
    const path = orderId ? `/orders/${orderId}/messages` : '/chat/support'
    api(path)
      .then((data) => setMessages(Array.isArray(data) ? data : []))
      .catch(() => setMessages([]))
  }, [isCustomer])

  useEffect(() => {
    if (!open || !isCustomer) return
    loadThreads()
    loadMessages(selectedOrderId)
  }, [open, isCustomer, selectedOrderId, loadThreads, loadMessages])

  useEffect(() => {
    if (!isCustomer) return
    const offChat = on('chat', (msg) => {
      if (!msg) return
      const sameThread = (msg.orderId ?? null) === selectedOrderId
      if (open && sameThread) {
        setMessages((prev) => (prev.some((m) => m.id === msg.id) ? prev : [...prev, msg]))
      } else if (msg.senderRole !== 'Customer') {
        setUnread((n) => n + 1)
      }
    })
    const offResync = on('resync', () => {
      if (open) {
        loadThreads()
        loadMessages(selectedOrderId)
      }
    })
    return () => { offChat(); offResync() }
  }, [isCustomer, open, selectedOrderId, loadThreads, loadMessages])

  useEffect(() => {
    const el = listRef.current
    if (open && el) el.scrollTop = el.scrollHeight
  }, [open, messages.length, selectedOrderId])

  const toggle = () => {
    setOpen((v) => {
      const next = !v
      if (next) setUnread(0)
      return next
    })
  }

  const send = async (e) => {
    e.preventDefault()
    const content = text.trim()
    if (!content || sending || !isCustomer) return
    setSending(true)
    try {
      const path = selectedOrderId ? `/orders/${selectedOrderId}/messages` : '/chat/support'
      const saved = await api(path, { method: 'POST', body: { content } })
      setMessages((prev) => (prev.some((m) => m.id === saved.id) ? prev : [...prev, saved]))
      setText('')
    } catch (err) {
      notify(err.message, 'danger')
    } finally {
      setSending(false)
    }
  }

  const sendPhoto = async (e) => {
    const file = e.target.files?.[0]
    e.target.value = ''
    if (!file || sending || !isCustomer) return
    setSending(true)
    try {
      const { imageRef } = await uploadImage('/chat/upload', file)
      const path = selectedOrderId ? `/orders/${selectedOrderId}/messages` : '/chat/support'
      const saved = await api(path, { method: 'POST', body: { content: text.trim(), imageRef } })
      setMessages((prev) => (prev.some((m) => m.id === saved.id) ? prev : [...prev, saved]))
      setText('')
    } catch (err) {
      notify(err.message, 'danger')
    } finally {
      setSending(false)
    }
  }

  return (
    <div className="chat-float d-print-none">
      {open && (
        <section className="chat-widget" aria-label="Hộp nhắn tin với WashCare">
          <header className="chat-widget-head">
            <div className="d-flex align-items-center gap-2 min-w-0">
              <span className="chat-widget-logo"><i className="bi bi-droplet-fill" aria-hidden="true" /></span>
              <div className="min-w-0">
                <strong className="d-block text-truncate">Nhắn tin với WashCare</strong>
                <small className="d-block">Tư vấn dịch vụ &amp; hỗ trợ đơn hàng</small>
              </div>
            </div>
            <button type="button" className="chat-widget-close" aria-label="Đóng hộp chat" onClick={() => setOpen(false)}>
              <i className="bi bi-x-lg" aria-hidden="true" />
            </button>
          </header>

          {!user ? (
            <div className="chat-widget-guest">
              <span className="icon-tile lg mb-2"><i className="bi bi-chat-heart-fill" aria-hidden="true" /></span>
              <strong className="d-block mb-1">Cần tư vấn giặt ủi?</strong>
              <p className="small text-secondary mb-3">Đăng nhập (có thể đăng nhập nhanh bằng Google) để nhắn tin trực tiếp với nhân viên WashCare.</p>
              <Link className="btn btn-primary btn-sm" to="/dang-nhap" onClick={() => setOpen(false)}>
                <i className="bi bi-box-arrow-in-right" aria-hidden="true" />Đăng nhập ngay
              </Link>
            </div>
          ) : (
            <>
              {orders.length > 0 && (
                <div className="chat-widget-tabs">
                  <button
                    type="button"
                    className={`chat-wtab ${selectedOrderId === null ? 'is-active' : ''}`}
                    onClick={() => setSelectedOrderId(null)}
                  >
                    Hỗ trợ chung
                  </button>
                  {orders.slice(0, 5).map((o) => (
                    <button
                      type="button"
                      key={o.id}
                      className={`chat-wtab ${selectedOrderId === o.id ? 'is-active' : ''}`}
                      onClick={() => setSelectedOrderId(o.id)}
                    >
                      {o.code}
                    </button>
                  ))}
                </div>
              )}

              <div className="chat-widget-body" ref={listRef}>
                {messages.length === 0 ? (
                  <div className="chat-widget-welcome">
                    <i className="bi bi-chat-dots-fill" aria-hidden="true" />
                    <div>
                      <strong>Xin chào {user.fullName}!</strong>
                      <p className="mb-0 mt-1">
                        {selectedOrderId
                          ? `Bạn muốn hỏi gì về đơn GU${String(selectedOrderId).padStart(5, '0')}? Nhắn ngay bên dưới nhé.`
                          : 'Bạn cần tư vấn chọn gói giặt, giá cước hay hẹn lịch lấy đồ? Nhắn trực tiếp tại đây, nhân viên sẽ phản hồi ngay!'}
                      </p>
                    </div>
                  </div>
                ) : (
                  messages.map((m) => {
                    const mine = m.senderId === user.id
                    return (
                      <div key={m.id} className={`chat-msg ${mine ? 'is-mine' : ''}`}>
                        <div className="chat-meta">
                          <strong>{mine ? 'Bạn' : m.senderName}</strong>
                          <span>{dateTime(m.createdAt)}</span>
                        </div>
                        <div className="chat-bubble">
                          {m.imageUrl && <AuthImage src={m.imageUrl} alt="Ảnh đính kèm" className="chat-photo" />}
                          {m.content && <div>{m.content}</div>}
                        </div>
                      </div>
                    )
                  })
                )}
              </div>

              <form className="chat-widget-form" onSubmit={send}>
                <label className="btn btn-outline-secondary btn-sm px-2" title="Gửi ảnh quần áo / vết bẩn" aria-label="Gửi ảnh đính kèm">
                  <i className="bi bi-image" aria-hidden="true" />
                  <input type="file" className="visually-hidden" accept="image/jpeg,image/png,image/webp" disabled={sending} onChange={sendPhoto} />
                </label>
                <input
                  className="form-control form-control-sm"
                  placeholder="Nhập tin nhắn..."
                  aria-label="Nhập tin nhắn cho WashCare"
                  maxLength={500}
                  value={text}
                  onChange={(e) => setText(e.target.value)}
                />
                <button type="submit" className="btn btn-primary btn-sm" aria-label="Gửi tin nhắn" disabled={sending || !text.trim()}>
                  <i className="bi bi-send-fill" aria-hidden="true" />
                </button>
              </form>
            </>
          )}
        </section>
      )}

      <button
        type="button"
        className={`chat-fab ${open ? 'is-open' : ''}`}
        aria-label={open ? 'Đóng khung nhắn tin' : 'Nhắn tin với WashCare'}
        title="Nhắn tin với WashCare"
        onClick={toggle}
      >
        <i className={`bi bi-${open ? 'x-lg' : 'chat-dots-fill'}`} aria-hidden="true" />
        {!open && unread > 0 && <span className="chat-fab-badge">{unread > 9 ? '9+' : unread}</span>}
      </button>
    </div>
  )
}
