import { useState } from 'react'
import { dateTime, money, STATUS } from '../../format.js'
import { CardTitle } from '../../ui.jsx'
import { useFetch } from '../../useFetch.js'

const COMPLAINT_TYPES = ['Trả thiếu đồ', 'Hư hại / Đứt nút / Rách', 'Ủi hỏng / Phai màu', 'Chưa sạch như yêu cầu', 'Khác']

export function ReviewCard({ order, staff, busy, act }) {
  const [stars, setStars] = useState(order.rating || 5)
  const [note, setNote] = useState(order.reviewNote || '')
  if (order.status !== 'Completed') return null
  if (order.rating) {
    return (
      <div className="card h-100"><div className="card-pad">
        <CardTitle icon="star-fill" title="Đánh giá của khách hàng" />
        <div className="fs-4 text-warning mb-1" aria-label={`${order.rating} trên 5 sao`}>
          {[1, 2, 3, 4, 5].map((n) => <i key={n} className={`bi bi-star${n <= order.rating ? '-fill' : ''} me-1`} aria-hidden="true" />)}
          <span className="fs-6 text-dark fw-bold ms-1">{order.rating}/5</span>
        </div>
        {order.reviewNote && <p className="mb-1">{order.reviewNote}</p>}
        {order.reviewedAt && <small className="text-secondary">Đánh giá lúc {dateTime(order.reviewedAt)}</small>}
      </div></div>
    )
  }
  if (staff) return null
  const submit = async (e) => {
    e.preventDefault()
    await act(`/orders/${order.id}/review`, 'POST', { rating: stars, note }, 'Cảm ơn bạn đã đánh giá dịch vụ!')
  }
  return (
    <form className="card h-100" onSubmit={submit}><div className="card-pad">
      <CardTitle icon="star" title="Đánh giá dịch vụ" />
      <p className="small text-secondary mb-2">Bạn có hài lòng với chất lượng giặt ủi và giao nhận của đơn này không?</p>
      <div className="d-flex gap-1 mb-3" role="group" aria-label="Chọn số sao">
        {[1, 2, 3, 4, 5].map((n) => (
          <button type="button" key={n} className="btn btn-ghost btn-sm p-1 fs-4 text-warning" aria-label={`${n} sao`} onClick={() => setStars(n)}>
            <i className={`bi bi-star${n <= stars ? '-fill' : ''}`} aria-hidden="true" />
          </button>
        ))}
      </div>
      <textarea className="form-control mb-2" rows={2} maxLength={500} placeholder="Góp ý thêm cho tiệm (không bắt buộc)..." value={note} onChange={(e) => setNote(e.target.value)} />
      <button className="btn btn-primary btn-sm" disabled={busy}><i className="bi bi-send" aria-hidden="true" />Gửi đánh giá</button>
    </div></form>
  )
}

export function ComplaintCard({ order, staff, busy, act }) {
  const { data: shop } = useFetch('/settings')
  const [openForm, setOpenForm] = useState(false)
  const [type, setType] = useState(COMPLAINT_TYPES[0])
  const [note, setNote] = useState('')
  const [resolution, setResolution] = useState('')
  const [comp, setComp] = useState('0')

  const eligible = order.status === 'Completed' || order.status === 'Returned'
  if (!eligible && !order.complaintStatus) return null

  const sendComplaint = async (e) => {
    e.preventDefault()
    if (await act(`/orders/${order.id}/complaint`, 'POST', { type, note }, 'Đã gửi khiếu nại. Tiệm sẽ liên hệ xử lý sớm nhất.')) {
      setOpenForm(false)
      setNote('')
    }
  }
  const resolve = async (e) => {
    e.preventDefault()
    await act(`/orders/${order.id}/complaint/resolve`, 'POST', { resolution, compensationAmount: Number(comp) || 0 }, 'Đã cập nhật kết quả xử lý khiếu nại.')
  }

  return (
    <div className={`card h-100 ${order.complaintStatus === 'Open' ? 'border-danger' : ''}`}><div className="card-pad">
      <CardTitle icon="shield-exclamation" title="Khiếu nại & Chính sách bồi hoàn">
        {order.complaintStatus === 'Open' && <span className="pill pill-danger">Đang xử lý</span>}
        {order.complaintStatus === 'Resolved' && <span className="pill pill-success">Đã giải quyết</span>}
      </CardTitle>

      {shop?.compensationPolicy && (
        <p className="small text-secondary mb-3"><i className="bi bi-shield-check me-1 text-primary" aria-hidden="true" />{shop.compensationPolicy}</p>
      )}

      {order.complaintStatus ? (
        <div className="rounded-3 bg-light p-3 small">
          <div><strong>Sự cố:</strong> {order.complaintType}</div>
          <div className="mt-1"><strong>Chi tiết khách báo:</strong> {order.complaintNote}</div>
          {order.complaintAt && <div className="text-secondary mt-1">Gửi lúc {dateTime(order.complaintAt)}</div>}
          {order.complaintStatus === 'Resolved' && (
            <div className="border-top mt-2 pt-2 text-success">
              <div><strong>Phương án xử lý:</strong> {order.complaintResolution}</div>
              {order.compensationAmount > 0 && <div><strong>Bồi hoàn:</strong> {money(order.compensationAmount)}</div>}
              {order.complaintResolvedAt && <div className="text-secondary">Xử lý lúc {dateTime(order.complaintResolvedAt)}</div>}
            </div>
          )}
          {staff && order.complaintStatus === 'Open' && (
            <form className="border-top mt-3 pt-3" onSubmit={resolve}>
              <label className="form-label d-block mb-1">Phương án xử lý / bồi hoàn</label>
              <textarea className="form-control mb-2" rows={2} required maxLength={500} placeholder="VD: Đã đính lại nút miễn phí / Hoàn 100% tiền giặt..." value={resolution} onChange={(e) => setResolution(e.target.value)} />
              <label className="form-label d-block mb-1">Số tiền bồi hoàn (đ, 0 nếu sửa/giặt lại miễn phí)</label>
              <input type="number" className="form-control form-control-sm mb-2" min={0} max={50000000} value={comp} onChange={(e) => setComp(e.target.value)} />
              <button className="btn btn-success btn-sm" disabled={busy}><i className="bi bi-check2-circle" aria-hidden="true" />Xác nhận đã giải quyết</button>
            </form>
          )}
        </div>
      ) : !staff && (
        openForm ? (
          <form onSubmit={sendComplaint}>
            <label className="form-label small d-block mb-1">Loại sự cố</label>
            <select className="form-select form-select-sm mb-2" value={type} onChange={(e) => setType(e.target.value)}>
              {COMPLAINT_TYPES.map((t) => <option key={t}>{t}</option>)}
            </select>
            <textarea className="form-control mb-2" rows={2} required maxLength={500} placeholder="Mô tả chi tiết (VD: thiếu 1 áo sơ mi trắng, vest bị đứt nút)..." value={note} onChange={(e) => setNote(e.target.value)} />
            <div className="d-flex gap-2">
              <button className="btn btn-danger btn-sm" disabled={busy}>Gửi khiếu nại</button>
              <button type="button" className="btn btn-ghost btn-sm" onClick={() => setOpenForm(false)}>Hủy</button>
            </div>
          </form>
        ) : (
          <button type="button" className="btn btn-outline-danger btn-sm" onClick={() => setOpenForm(true)}>
            <i className="bi bi-exclamation-triangle" aria-hidden="true" />Báo thiếu đồ / hư hại / khiếu nại
          </button>
        )
      )}
    </div></div>
  )
}

/** Quyền Admin: hoàn tác khi nhân viên bấm nhầm trạng thái/thanh toán hoặc ghi nhận hoàn tiền. */

export function AdminRecoveryCard({ order, busy, act }) {
  const [open, setOpen] = useState(null) // 'override' | 'refund'
  const [status, setStatus] = useState(order.status)
  const [resetPayment, setResetPayment] = useState(false)
  const [reason, setReason] = useState('')
  const [amount, setAmount] = useState(() => String(Math.max(0, order.total - (order.refundAmount || 0))))
  const submitOverride = async (e) => {
    e.preventDefault()
    if (await act(`/orders/${order.id}/override`, 'POST', { status: status !== order.status ? status : null, resetPayment, reason }, 'Đã hoàn tác đơn hàng.')) {
      setOpen(null)
      setReason('')
      setResetPayment(false)
    }
  }
  const submitRefund = async (e) => {
    e.preventDefault()
    if (await act(`/orders/${order.id}/refund`, 'POST', { amount: Number(amount), note: reason }, 'Đã ghi nhận hoàn tiền.')) {
      setOpen(null)
      setReason('')
    }
  }
  return (
    <div className="card mb-3"><div className="card-pad">
      <CardTitle icon="tools" title="Quản trị: Hoàn tác & Hoàn tiền" />
      <div className="d-flex flex-wrap gap-2">
        <button type="button" className="btn btn-outline-secondary btn-sm flex-fill" onClick={() => { setOpen(open === 'override' ? null : 'override'); setStatus(order.status) }}>
          <i className="bi bi-arrow-counterclockwise" aria-hidden="true" />Hoàn tác bấm nhầm
        </button>
        {order.paymentStatus === 'Paid' && order.refundAmount < order.total && (
          <button type="button" className="btn btn-outline-danger btn-sm flex-fill" onClick={() => setOpen(open === 'refund' ? null : 'refund')}>
            <i className="bi bi-cash-stack" aria-hidden="true" />Hoàn tiền
          </button>
        )}
      </div>
      {open === 'override' && (
        <form className="border-top mt-3 pt-3" onSubmit={submitOverride}>
          <label className="form-label small d-block mb-1">Chuyển về trạng thái</label>
          <select className="form-select form-select-sm mb-2" value={status} onChange={(e) => setStatus(e.target.value)}>
            {Object.entries(STATUS).map(([k, [label]]) => <option key={k} value={k}>{label}</option>)}
          </select>
          {order.paymentStatus !== 'Unpaid' && (
            <label className="form-check mb-2 small">
              <input type="checkbox" className="form-check-input" checked={resetPayment} onChange={(e) => setResetPayment(e.target.checked)} />
              <span className="form-check-label">Đặt lại thanh toán về “Chưa thanh toán”</span>
            </label>
          )}
          <input className="form-control form-control-sm mb-2" required maxLength={250} placeholder="Lý do hoàn tác (bắt buộc)..." value={reason} onChange={(e) => setReason(e.target.value)} />
          <button className="btn btn-warning btn-sm w-100" disabled={busy}>Xác nhận hoàn tác</button>
        </form>
      )}
      {open === 'refund' && (
        <form className="border-top mt-3 pt-3" onSubmit={submitRefund}>
          <label className="form-label small d-block mb-1">Số tiền hoàn (tối đa {money(order.total - (order.refundAmount || 0))})</label>
          <input type="number" className="form-control form-control-sm mb-2" required min={1000} max={order.total - (order.refundAmount || 0)} value={amount} onChange={(e) => setAmount(e.target.value)} />
          <input className="form-control form-control-sm mb-2" required maxLength={300} placeholder="Lý do hoàn tiền..." value={reason} onChange={(e) => setReason(e.target.value)} />
          <button className="btn btn-danger btn-sm w-100" disabled={busy}>Xác nhận hoàn tiền</button>
        </form>
      )}
    </div></div>
  )
}
