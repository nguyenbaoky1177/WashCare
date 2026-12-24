import { useCallback, useEffect, useRef, useState } from 'react'
import { api, uploadImage } from '../../api.js'
import { useApp } from '../../app-context.js'
import { dateTime, ROLE } from '../../format.js'
import { on } from '../../realtime.js'
import { AuthImage, CardTitle } from '../../ui.jsx'

export function OrderChat({ orderId }) {
  const { user, notify } = useApp()
  const [messages, setMessages] = useState([])
  const [text, setText] = useState('')
  const [sending, setSending] = useState(false)
  const listRef = useRef(null)

  const load = useCallback(() => {
    api(`/orders/${orderId}/messages`)
      .then((list) => setMessages(Array.isArray(list) ? list : []))
      .catch(() => {})
  }, [orderId])

  useEffect(() => {
    load()
    const offChat = on('chat', (msg) => {
      if (!msg || msg.orderId !== orderId) return
      setMessages((prev) => (prev.some((m) => m.id === msg.id) ? prev : [...prev, msg]))
    })
    const offResync = on('resync', load)
    return () => { offChat(); offResync() }
  }, [orderId, load])

  useEffect(() => {
    const el = listRef.current
    if (el) el.scrollTop = el.scrollHeight
  }, [messages.length])

  const sendPayload = async (body) => {
    setSending(true)
    try {
      const saved = await api(`/orders/${orderId}/messages`, { method: 'POST', body })
      setMessages((prev) => (prev.some((m) => m.id === saved.id) ? prev : [...prev, saved]))
      setText('')
    } catch (err) {
      notify(err.message, 'danger')
    } finally {
      setSending(false)
    }
  }

  const send = async (e) => {
    e.preventDefault()
    const content = text.trim()
    if (!content || sending) return
    await sendPayload({ content })
  }

  const sendPhoto = async (e) => {
    const file = e.target.files?.[0]
    e.target.value = ''
    if (!file || sending) return
    setSending(true)
    try {
      const { imageRef } = await uploadImage('/chat/upload', file)
      const saved = await api(`/orders/${orderId}/messages`, { method: 'POST', body: { content: text.trim(), imageRef } })
      setMessages((prev) => (prev.some((m) => m.id === saved.id) ? prev : [...prev, saved]))
      setText('')
    } catch (err) {
      notify(err.message, 'danger')
    } finally {
      setSending(false)
    }
  }

  return (
    <div className="card mb-4">
      <div className="card-pad">
        <CardTitle icon="chat-dots" title={`Trao đổi về đơn hàng (${messages.length})`} />
        <div className="chat-box" ref={listRef}>
          {messages.length === 0 ? (
            <div className="chat-empty">
              <i className="bi bi-chat-square-text" aria-hidden="true" />
              <span>Chưa có tin nhắn. Nhắn chữ hoặc gửi ảnh vết bẩn, tình trạng đồ trực tiếp tại đây.</span>
            </div>
          ) : (
            messages.map((m) => {
              const mine = m.senderId === user.id
              return (
                <div key={m.id} className={`chat-msg ${mine ? 'is-mine' : ''}`}>
                  <div className="chat-meta">
                    <strong>{mine ? 'Bạn' : m.senderName}</strong>
                    {!mine && <span className="chat-role">{ROLE[m.senderRole] ?? m.senderRole}</span>}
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
        <form className="chat-form mt-3" onSubmit={send}>
          <label className="btn btn-outline-secondary btn-icon" title="Gửi ảnh đính kèm" aria-label="Gửi ảnh đính kèm">
            <i className="bi bi-image" aria-hidden="true" />
            <input type="file" className="visually-hidden" accept="image/jpeg,image/png,image/webp" disabled={sending} onChange={sendPhoto} />
          </label>
          <input
            className="form-control"
            placeholder="Nhập tin nhắn hoặc chọn ảnh gửi..."
            aria-label="Nội dung tin nhắn đơn hàng"
            maxLength={500}
            value={text}
            onChange={(e) => setText(e.target.value)}
          />
          <button type="submit" className="btn btn-primary" disabled={sending || !text.trim()}>
            <i className="bi bi-send-fill" aria-hidden="true" />Gửi
          </button>
        </form>
      </div>
    </div>
  )
}
