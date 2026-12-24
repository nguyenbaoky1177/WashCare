import { useState } from 'react'
import { Link, useLocation, useNavigate, useParams } from 'react-router-dom'
import { api, uploadImage } from '../api.js'
import { useApp } from '../app-context.js'
import { dateTime, FLOW, STATUS } from '../format.js'
import { AuthImage, CardTitle, Loading, PageHead, PaymentBadge, StatusBadge } from '../ui.jsx'
import { useFetch } from '../useFetch.js'
import { Items, Quote, Decision, QuoteNotice } from './order-detail/Quote.jsx'
import { Payment } from './order-detail/Payment.jsx'
import { Progress } from './order-detail/Progress.jsx'
import { DeliveryTime, PickupTime, AssignStaff, ReturnTime } from './order-detail/Schedule.jsx'
import { ReviewCard, ComplaintCard, AdminRecoveryCard } from './order-detail/AfterService.jsx'
import { OrderChat } from './order-detail/OrderChat.jsx'
import { PrintTicket } from './order-detail/PrintTicket.jsx'

const Info = ({ icon, label, children }) => (
  <div className="meta mb-3"><i className={`bi bi-${icon}`} aria-hidden="true" /><span><small>{label}</small>{children}</span></div>
)

export default function OrderDetail() {
  const { id } = useParams()
  const navigate = useNavigate()
  const location = useLocation()
  const backUrl = typeof location.state?.back === 'string' && location.state.back.startsWith('/') ? location.state.back : '/don-hang'
  const backLabel = backUrl.startsWith('/giao-nhan') ? 'Quay lại giao nhận' : 'Danh sách đơn'
  const { user, setCart, notify } = useApp()
  const { data: order, error, setData, reload } = useFetch(`/orders/${id}`, 60000)
  const [busy, setBusy] = useState(false)
  const [requote, setRequote] = useState(false)
  const [showAllHistory, setShowAllHistory] = useState(false)
  const [printOpen, setPrintOpen] = useState(false)
  if (!order) return <Loading error={error} />

  const staff = user.role !== 'Customer'
  const reorder = () => {
    setCart(Object.fromEntries(order.items.map((i) => [i.serviceId, i.estimatedQuantity || i.quantity])))
    notify('Đã nạp lại các dịch vụ từ đơn cũ vào giỏ.')
    navigate('/dat-don')
  }
  // rowVersion truyền vào khi vừa có thao tác khác (VD tải ảnh) trong cùng lần bấm, vì `order` ở đây là bản trước đó.
  const act = async (path, method, body, message, rowVersion = order.rowVersion) => {
    setBusy(true)
    try {
      const headers = rowVersion ? { 'If-Match': rowVersion } : undefined
      setData(await api(path, { method, body, headers }))
      notify(message)
      setRequote(false)
      return true
    } catch (e) {
      notify(e.message, 'danger')
      reload()
      return false
    } finally {
      setBusy(false)
    }
  }
  const atShop = ['Received', 'Quoted'].includes(order.status)
  const cancel = () => {
    if (!atShop) return window.confirm(`Bạn chắc chắn muốn hủy đơn ${order.code}?`) && act(`/orders/${id}/cancel`, 'POST', undefined, 'Đã hủy đơn.')
    const reason = window.prompt('Lý do tiệm không nhận giặt (khách sẽ thấy):')
    if (reason !== null) act(`/orders/${id}/cancel?reason=${encodeURIComponent(reason)}`, 'POST', undefined, 'Đơn chuyển sang trả lại đồ.')
  }
  const pay = (status, method, message) => act(`/orders/${id}/payment`, 'POST', { status, method, amount: order.total }, message)

  const step = FLOW.indexOf(order.status)
  const canCancel = order.paymentStatus === 'Unpaid' && (order.status === 'Pending' || (staff && atShop))

  return (
    <>
      <Link to={backUrl} className="btn btn-ghost btn-sm mb-2"><i className="bi bi-arrow-left" aria-hidden="true" />{backLabel}</Link>
      <PageHead eyebrow={`Đặt lúc ${dateTime(order.createdAt)}`} title={`Đơn ${order.code}`}>
        {order.isWalkIn && <span className="pill pill-info">Tại quầy</span>}
        <StatusBadge value={order.status} />
        <PaymentBadge value={order.paymentStatus} status={order.status} />
        {order.isOverdue && <span className="pill pill-danger">Quá hạn</span>}
        {order.pickupFailCount > 0 && order.status === 'Pending' && <span className="pill pill-warning">Lấy lỗi ×{order.pickupFailCount}</span>}
        {order.deliveryFailCount > 0 && <span className="pill pill-warning">Giao lỗi ×{order.deliveryFailCount}</span>}
        {order.complaintStatus === 'Open' && <span className="pill pill-danger">Có khiếu nại</span>}
        {staff && <button type="button" className="btn btn-soft btn-sm d-print-none" onClick={() => setPrintOpen(true)}><i className="bi bi-qr-code" aria-hidden="true" />In phiếu / Tem QR</button>}
        {!staff && order.status === 'Completed' && <button type="button" className="btn btn-primary btn-sm" onClick={reorder}><i className="bi bi-arrow-repeat" aria-hidden="true" />Đặt lại đơn này</button>}
      </PageHead>

      {step >= 0 ? (
        <div className="card mb-4"><div className="card-pad">
          <div className="d-md-none">
            <div className="d-flex justify-content-between small mb-1">
              <span className="fw-semibold text-primary">Bước {step + 1}/{FLOW.length}: {STATUS[order.status][0]}</span>
              <span className="text-secondary">{Math.round(((step + 1) / FLOW.length) * 100)}%</span>
            </div>
            <div className="progress-thin" aria-hidden="true"><span style={{ width: `${((step + 1) / FLOW.length) * 100}%` }} /></div>
          </div>
          <div className="d-none d-md-block overflow-auto">
            <ol className="steps" style={{ minWidth: 640 }}>{FLOW.map((s, i) => <li key={s} className={i <= step ? 'done' : ''} aria-current={i === step ? 'step' : undefined}><i className={`bi bi-${STATUS[s][2]}`} aria-hidden="true" />{STATUS[s][0]}</li>)}</ol>
          </div>
        </div></div>
      ) : order.status === 'Returned'
        ? <div className="alert alert-secondary mb-4"><i className="bi bi-arrow-return-left me-2" aria-hidden="true" />Đơn đã trả lại đồ cho khách (không giặt, không thu tiền).</div>
        : order.status === 'Cancelled' && <div className="alert alert-danger mb-4"><i className="bi bi-x-circle me-2" aria-hidden="true" />Đơn hàng đã bị hủy.</div>}

      <QuoteNotice order={order} staff={staff} />

      <div className="row g-4 align-items-start">
        <div className="col-lg-7 col-xxl-8">
          <div className="card mb-4"><div className="card-pad"><CardTitle icon="basket2" title="Dịch vụ trong đơn" /><Items order={order} staff={staff} act={act} /></div></div>
          <OrderChat orderId={order.id} />
          {(order.status === 'Completed' || order.status === 'Cancelled' || order.status === 'Returned' || order.complaintStatus) && (
            <div className="row g-3 mb-4">
              {order.status === 'Completed' && (!staff || order.rating) && (
                <div className="col-md-6"><ReviewCard order={order} staff={staff} busy={busy} act={act} /></div>
              )}
              <div className={order.status === 'Completed' && (!staff || order.rating) ? 'col-md-6' : 'col-12'}>
                <ComplaintCard order={order} staff={staff} busy={busy} act={act} />
              </div>
            </div>
          )}
          <div className="card"><div className="card-pad">
            <CardTitle icon="clock-history" title={`Lịch sử xử lý (${order.history.length})`} />
            <ul className="timeline">
              {[...order.history].reverse().slice(0, showAllHistory ? undefined : 3).map((h, i) => (
                <li key={i}>
                  <div className="d-flex flex-wrap gap-2 align-items-center"><StatusBadge value={h.status} /><span className="small text-secondary">{dateTime(h.at)} · {h.changedBy}</span></div>
                  {h.note && <div className="mt-1">{h.note}</div>}
                </li>
              ))}
            </ul>
            {order.history.length > 3 && (
              <button type="button" className="btn btn-soft btn-sm mt-3" onClick={() => setShowAllHistory(!showAllHistory)}>
                <i className={`bi bi-chevron-${showAllHistory ? 'up' : 'down'}`} aria-hidden="true" />
                {showAllHistory ? 'Thu gọn lịch sử' : `Xem toàn bộ lịch sử (${order.history.length} mốc)`}
              </button>
            )}
          </div></div>
        </div>

        {/* Trên điện thoại, người cần thao tác thấy nút trước bảng dịch vụ; trên desktop dính theo tầm mắt. */}
        <div className={`col-lg-5 col-xxl-4 sticky-side ${staff || order.status === 'Quoted' ? 'order-first order-lg-last' : ''}`}>
          {order.status === 'Quoted' && <Decision order={order} staff={staff} busy={busy} act={act} />}
          {staff && order.status === 'Quoted' && !requote && <button type="button" className="btn btn-soft w-100 mb-4" onClick={() => setRequote(true)}><i className="bi bi-pencil" aria-hidden="true" />Cân/đếm lại, sửa báo giá</button>}
          {staff && (order.status === 'Received' || requote) && order.canEditItems && <Quote key={`quote-${order.status}`} order={order} busy={busy} act={act} setData={setData} />}
          {staff && <Progress key={`progress-${order.status}`} order={order} busy={busy} act={act} />}
          <Payment order={order} staff={staff} busy={busy} act={act} pay={pay} />

          <div className="card mb-3"><div className="card-pad pb-2">
            <CardTitle icon="geo-alt" title="Thông tin giao nhận" />
            <Info icon="person" label="Người liên hệ">{order.contactName} · <a href={`tel:${order.phone}`}>{order.phone}</a></Info>
            <Info icon="geo-alt" label="Địa chỉ">{order.address}</Info>
            {order.assignedStaffName && <Info icon="person-badge" label="Nhân viên phụ trách">{order.assignedStaffName}</Info>}
            {user.role === 'Admin' && <AssignStaff order={order} busy={busy} act={act} />}
            <Info icon="box-arrow-up" label="Thu gom"><PickupTime order={order} busy={busy} act={act} /></Info>
            <Info icon="truck" label="Giao trả"><DeliveryTime order={order} busy={busy} act={act} /></Info>
            {(order.status === 'Returning' || order.returnAt) && <Info icon="arrow-return-left" label="Hẹn trả đồ (không giặt)"><ReturnTime order={order} busy={busy} act={act} /></Info>}
            {order.deliveryPhotoUrl && (
              <div className="mb-3">
                <small className="text-secondary d-block mb-1">Ảnh bằng chứng bàn giao</small>
                <AuthImage src={order.deliveryPhotoUrl} alt="Ảnh bàn giao đồ" className="scale-photo" />
              </div>
            )}
            {staff && (['Delivering', 'Returning'].includes(order.status) || (order.status === 'Completed' && (user.role === 'Admin' || !order.deliveryPhotoUrl))) && (
              <label className="btn btn-soft btn-sm w-100 mb-3">
                <i className="bi bi-camera" aria-hidden="true" />{order.deliveryPhotoUrl ? 'Đổi ảnh bàn giao' : 'Chụp / tải ảnh bàn giao'}
                <input type="file" className="visually-hidden" accept="image/jpeg,image/png,image/webp" capture="environment" disabled={busy} onChange={async (e) => {
                  const file = e.target.files[0]
                  e.target.value = ''
                  if (!file) return
                  setBusy(true)
                  try {
                    setData(await uploadImage(`/orders/${order.id}/delivery-photo`, file))
                    notify('Đã lưu ảnh bàn giao đồ.')
                  } catch (err) {
                    notify(err.message, 'danger')
                  } finally {
                    setBusy(false)
                  }
                }} />
              </label>
            )}
            {order.note && (
              <div className="p-2 mb-2 rounded-3 bg-warning bg-opacity-10 border border-warning-subtle small">
                <i className="bi bi-chat-left-text-fill me-1 text-warning" aria-hidden="true" />
                <strong>Ghi chú khách:</strong> {order.note}
              </div>
            )}
          </div></div>

          {user.role === 'Admin' && <AdminRecoveryCard order={order} busy={busy} act={act} />}
          {canCancel && <button type="button" className="btn btn-outline-danger w-100" disabled={busy} onClick={cancel}><i className="bi bi-x-circle" aria-hidden="true" />{atShop ? 'Không nhận giặt, trả lại đồ' : 'Hủy đơn'}</button>}
        </div>
      </div>
      {printOpen && <PrintTicket order={order} onClose={() => setPrintOpen(false)} />}
    </>
  )
}
