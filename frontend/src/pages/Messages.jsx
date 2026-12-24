import { useCallback, useEffect, useRef, useState } from 'react'
import { Link } from 'react-router-dom'
import { api, uploadImage } from '../api.js'
import { useApp } from '../app-context.js'
import { dateTime, ROLE } from '../format.js'
import { on } from '../realtime.js'
import { AuthImage, Avatar, Empty, Loading, PageHead, StatusBadge } from '../ui.jsx'

function shortTime(iso) {
  if (!iso) return ''
  const d = new Date(iso)
  const now = new Date()
  const sameDay = d.toDateString() === now.toDateString()
  return sameDay
    ? d.toLocaleTimeString('vi-VN', { hour: '2-digit', minute: '2-digit' })
    : d.toLocaleDateString('vi-VN', { day: '2-digit', month: '2-digit' })
}

export default function Messages() {
  const { user, notify } = useApp()
  const [threads, setThreads] = useState(null)
  const [error, setError] = useState('')
  const [activeKey, setActiveKey] = useState('')
  const [messages, setMessages] = useState([])
  const [q, setQ] = useState('')
  const [onlyWaiting, setOnlyWaiting] = useState(false)
  const [text, setText] = useState('')
  const [sending, setSending] = useState(false)
  const [mobileChat, setMobileChat] = useState(false)
  const listRef = useRef(null)

  const loadThreads = useCallback(() => {
    api('/chat/threads')
      .then((data) => {
        const list = Array.isArray(data) ? data : []
        setThreads(list)
        setError('')
        setActiveKey((cur) => (cur && list.some((t) => t.key === cur) ? cur : (list[0]?.key ?? '')))
      })
      .catch((e) => setError(e.message))
  }, [])

  const activeThread = threads?.find((t) => t.key === activeKey) ?? null
  const activeOrderId = activeThread?.orderId ?? null
  const activeCustomerId = activeThread?.customerId ?? null

  useEffect(() => {
    loadThreads()
    const offResync = on('resync', loadThreads)
    return () => offResync()
  }, [loadThreads])

  useEffect(() => {
    if (!activeKey) return
    let alive = true
    const path = activeOrderId
      ? `/orders/${activeOrderId}/messages`
      : `/chat/support?customerId=${activeCustomerId}`
    api(path)
      .then((list) => { if (alive) setMessages(Array.isArray(list) ? list : []) })
      .catch(() => { if (alive) setMessages([]) })
    return () => { alive = false }
  }, [activeKey, activeOrderId, activeCustomerId])

  useEffect(() => {
    const offChat = on('chat', (msg) => {
      if (!msg) return
      loadThreads()
      const msgKey = msg.orderId ? `order:${msg.orderId}` : `support:${msg.customerId}`
      if (msgKey === activeKey) {
        setMessages((prev) => (prev.some((m) => m.id === msg.id) ? prev : [...prev, msg]))
      }
    })
    return () => offChat()
  }, [activeKey, loadThreads])

  useEffect(() => {
    const el = listRef.current
    if (el) el.scrollTop = el.scrollHeight
  }, [messages.length, activeKey])

  const send = async (e) => {
    e.preventDefault()
    const content = text.trim()
    if (!content || !activeThread || sending) return
    setSending(true)
    try {
      const path = activeThread.orderId
        ? `/orders/${activeThread.orderId}/messages`
        : `/chat/support?customerId=${activeThread.customerId}`
      const saved = await api(path, { method: 'POST', body: { content } })
      setMessages((prev) => (prev.some((m) => m.id === saved.id) ? prev : [...prev, saved]))
      setText('')
      loadThreads()
    } catch (err) {
      notify(err.message, 'danger')
    } finally {
      setSending(false)
    }
  }

  const sendPhoto = async (e) => {
    const file = e.target.files?.[0]
    e.target.value = ''
    if (!file || !activeThread || sending) return
    setSending(true)
    try {
      const { imageRef } = await uploadImage('/chat/upload', file)
      const path = activeThread.orderId
        ? `/orders/${activeThread.orderId}/messages`
        : `/chat/support?customerId=${activeThread.customerId}`
      const saved = await api(path, { method: 'POST', body: { content: text.trim(), imageRef } })
      setMessages((prev) => (prev.some((m) => m.id === saved.id) ? prev : [...prev, saved]))
      setText('')
      loadThreads()
    } catch (err) {
      notify(err.message, 'danger')
    } finally {
      setSending(false)
    }
  }

  if (!threads && !error) return <Loading />

  const needle = q.trim().toLowerCase()
  const waitingCount = (threads ?? []).filter((t) => t.needsReply).length
  const filtered = (threads ?? []).filter((t) => {
    if (onlyWaiting && !t.needsReply) return false
    if (!needle) return true
    return (t.customerName || '').toLowerCase().includes(needle)
      || (t.customerPhone || '').includes(needle)
      || (t.orderCode || '').toLowerCase().includes(needle)
      || (t.lastMessage || '').toLowerCase().includes(needle)
  })

  return (
    <>
      <PageHead eyebrow="Vận hành" title="Tin nhắn khách hàng" text="Trả lời trực tiếp tin nhắn tư vấn chung và trao đổi theo từng đơn hàng theo thời gian thực.">
        <button type="button" className="btn btn-outline-primary" onClick={loadThreads}>
          <i className="bi bi-arrow-clockwise" aria-hidden="true" />Làm mới
        </button>
      </PageHead>

      {error && <div className="alert alert-warning py-2">{error}</div>}

      {(threads?.length ?? 0) === 0 ? (
        <div className="card">
          <Empty icon="chat-dots" title="Chưa có tin nhắn nào" text="Khi khách hàng nhắn tin từ nút chat góc phải hoặc trong đơn hàng, hội thoại sẽ hiện ngay tại đây." />
        </div>
      ) : (
        <div className={`card inbox-shell ${mobileChat ? 'show-chat' : ''}`}>
          {/* Cột trái: Danh sách hội thoại */}
          <aside className="inbox-sidebar">
            <div className="inbox-sidebar-head">
              <div className="field-wrap mb-2">
                <i className="bi bi-search" aria-hidden="true" />
                <input
                  className="form-control form-control-sm"
                  placeholder="Tìm khách, SĐT, mã đơn..."
                  aria-label="Tìm cuộc hội thoại"
                  value={q}
                  onChange={(e) => setQ(e.target.value)}
                />
              </div>
              <div className="d-flex gap-2">
                <button type="button" className={`btn btn-sm flex-fill ${!onlyWaiting ? 'btn-primary' : 'btn-outline-secondary'}`} onClick={() => setOnlyWaiting(false)}>
                  Tất cả ({threads.length})
                </button>
                <button type="button" className={`btn btn-sm flex-fill ${onlyWaiting ? 'btn-primary' : 'btn-outline-secondary'}`} onClick={() => setOnlyWaiting(true)}>
                  Chờ trả lời ({waitingCount})
                </button>
              </div>
            </div>

            <div className="inbox-threads">
              {filtered.length === 0 ? (
                <div className="p-4 text-center small text-secondary">Không tìm thấy hội thoại phù hợp.</div>
              ) : (
                filtered.map((t) => {
                  const selected = t.key === activeKey
                  return (
                    <button
                      type="button"
                      key={t.key}
                      className={`inbox-thread ${selected ? 'is-active' : ''} ${t.needsReply ? 'is-waiting' : ''}`}
                      onClick={() => { setActiveKey(t.key); setMobileChat(true) }}
                    >
                      <Avatar name={t.customerName} />
                      <div className="inbox-thread-body">
                        <div className="inbox-thread-top">
                          <strong className="text-truncate">{t.customerName}</strong>
                          <span className="inbox-time">{shortTime(t.lastAt)}</span>
                        </div>
                        <div className="d-flex align-items-center gap-1 my-1">
                          {t.orderCode
                            ? <span className="inbox-tag is-order"><i className="bi bi-receipt" aria-hidden="true" />{t.orderCode}</span>
                            : <span className="inbox-tag"><i className="bi bi-headset" aria-hidden="true" />Hỗ trợ chung</span>}
                          {t.needsReply && <span className="inbox-wait-dot" title="Khách đang chờ trả lời" />}
                        </div>
                        <div className="inbox-preview">
                          {t.lastSenderRole !== 'Customer' && <span className="text-primary">Bạn: </span>}
                          {t.lastMessage}
                        </div>
                      </div>
                    </button>
                  )
                })
              )}
            </div>
          </aside>

          {/* Cột phải: Nội dung chat */}
          <section className="inbox-main">
            {!activeThread ? (
              <div className="d-grid place-items-center h-100 p-4 text-secondary">Chọn một cuộc hội thoại ở bên trái để trả lời.</div>
            ) : (
              <>
                <header className="inbox-main-head">
                  <div className="d-flex align-items-center gap-2 min-w-0">
                    <button type="button" className="btn btn-ghost btn-icon d-lg-none" aria-label="Quay lại danh sách" onClick={() => setMobileChat(false)}>
                      <i className="bi bi-arrow-left fs-5" aria-hidden="true" />
                    </button>
                    <Avatar name={activeThread.customerName} />
                    <div className="min-w-0">
                      <div className="fw-bold text-truncate">{activeThread.customerName}</div>
                      <div className="small text-secondary text-truncate">
                        {activeThread.customerPhone
                          ? <a className="text-decoration-none" href={`tel:${activeThread.customerPhone}`}>{activeThread.customerPhone}</a>
                          : activeThread.customerEmail || 'Khách hàng'}
                        {activeThread.orderCode ? ` · Đơn ${activeThread.orderCode}` : ' · Tư vấn & hỗ trợ chung'}
                      </div>
                    </div>
                  </div>
                  <div className="d-flex align-items-center gap-2 flex-shrink-0">
                    {activeThread.orderStatus && <StatusBadge value={activeThread.orderStatus} />}
                    {activeThread.orderId && (
                      <Link className="btn btn-soft btn-sm text-nowrap" to={`/don-hang/${activeThread.orderId}`}>
                        Mở đơn<i className="bi bi-arrow-right" aria-hidden="true" />
                      </Link>
                    )}
                  </div>
                </header>

                <div className="inbox-messages" ref={listRef}>
                  {messages.length === 0 ? (
                    <div className="text-center small text-secondary py-4">Chưa có tin nhắn trong cuộc hội thoại này.</div>
                  ) : (
                    messages.map((m) => {
                      const mine = m.senderRole !== 'Customer'
                      return (
                        <div key={m.id} className={`chat-msg ${mine ? 'is-mine' : ''}`}>
                          <div className="chat-meta">
                            <strong>{m.senderId === user.id ? 'Bạn' : m.senderName}</strong>
                            <span className="chat-role">{ROLE[m.senderRole] ?? m.senderRole}</span>
                            <span>{dateTime(m.createdAt)}</span>
                          </div>
                          <div className="chat-bubble">
                            {m.imageUrl && <AuthImage src={m.imageUrl} alt="Ảnh đính kèm tin nhắn" className="chat-photo" />}
                            {m.content && <div>{m.content}</div>}
                          </div>
                        </div>
                      )
                    })
                  )}
                </div>

                <form className="inbox-composer" onSubmit={send}>
                  <label className="btn btn-outline-secondary btn-icon" title="Gửi ảnh cho khách" aria-label="Gửi ảnh cho khách">
                    <i className="bi bi-image" aria-hidden="true" />
                    <input type="file" className="visually-hidden" accept="image/jpeg,image/png,image/webp" disabled={sending} onChange={sendPhoto} />
                  </label>
                  <input
                    className="form-control"
                    placeholder={`Trả lời ${activeThread.customerName}...`}
                    aria-label="Nhập nội dung trả lời khách hàng"
                    maxLength={500}
                    value={text}
                    onChange={(e) => setText(e.target.value)}
                  />
                  <button type="submit" className="btn btn-primary" disabled={sending || !text.trim()}>
                    <i className="bi bi-send-fill" aria-hidden="true" />Gửi
                  </button>
                </form>
              </>
            )}
          </section>
        </div>
      )}
    </>
  )
}
