import { useCallback, useState } from 'react'
import { money, STATUS } from '../../format.js'
import { CardTitle, Modal, StatusBadge } from '../../ui.jsx'

const FAIL_REASONS = ['Khách vắng nhà', 'Không liên lạc được khách', 'Khách hẹn lại giờ khác', 'Không tìm được địa chỉ']

export function Progress({ order, busy, act }) {
  const [note, setNote] = useState('')
  const [failing, setFailing] = useState(false)
  const [reason, setReason] = useState(FAIL_REASONS[0])
  const [nextAt, setNextAt] = useState('')
  const [confirming, setConfirming] = useState(null)
  const closeConfirm = useCallback(() => !busy && setConfirming(null), [busy])
  const { status, nextStatus } = order
  const delivering = status === 'Delivering'
  const canFail = status === 'Pending' || status === 'Delivering' || status === 'Returning'
  const pending = order.paymentStatus === 'PendingConfirm'
  const unpaid = order.paymentStatus === 'Unpaid'
  if (!nextStatus || ['Received', 'Quoted'].includes(status)) return null
  const advance = async () => {
    if (await act(`/orders/${order.id}/status`, 'POST', { status: nextStatus, note }, 'Đã cập nhật trạng thái.')) {
      setNote('')
      setConfirming(null)
    }
  }
  const collect = async () => {
    if (await act(`/orders/${order.id}/complete-cash`, 'POST', { amount: order.total }, 'Đã thu tiền mặt và hoàn thành đơn.')) {
      setNote('')
      setConfirming(null)
    }
  }
  const fail = async () => {
    const fullNote = [reason, note.trim()].filter(Boolean).join('. ')
    const path = status === 'Pending' ? `/orders/${order.id}/pickup-failed` : status === 'Returning' ? `/orders/${order.id}/return-failed` : `/orders/${order.id}/delivery-failed`
    const body = status === 'Delivering' ? { note: fullNote } : { note: fullNote, nextAt: nextAt || null }
    const msg = status === 'Pending' ? 'Đã ghi nhận chưa lấy được đồ.' : status === 'Returning' ? 'Đã ghi nhận chưa trả được đồ.' : 'Đã ghi nhận giao không thành công, đơn chờ giao lại.'
    if (await act(path, 'POST', body, msg)) {
      setFailing(false)
      setNextAt('')
      setNote('')
    }
  }
  const label = { Pending: 'Đã lấy đồ', Washing: 'Đã giặt xong', Done: 'Bắt đầu đi giao', Returning: 'Đã trả lại đồ cho khách' }[status] ?? `Chuyển sang “${STATUS[nextStatus][0]}”`
  const openAdvanceConfirm = () => setConfirming({
    title: {
      Pending: 'Xác nhận đã lấy đồ',
      Washing: 'Xác nhận đã giặt xong',
      Done: 'Xác nhận bắt đầu đi giao',
      Delivering: 'Xác nhận đã giao đồ',
      Returning: 'Xác nhận đã trả lại đồ',
    }[status] ?? 'Xác nhận cập nhật trạng thái',
    desc: {
      Pending: 'Xác nhận bạn đã nhận đủ đồ từ khách và đang mang về tiệm. Khách sẽ nhận được thông báo.',
      Washing: 'Xác nhận đồ đã giặt xong và sẵn sàng đi giao. Khách sẽ nhận được thông báo.',
      Done: 'Hãy gọi trước cho khách để chắc chắn có người nhận. Khách sẽ nhận thông báo để ý điện thoại.',
      Delivering: 'Đơn này đã được thanh toán trước. Xác nhận đã bàn giao đủ đồ sạch cho khách để hoàn thành đơn.',
      Returning: 'Xác nhận bạn đã mang trả lại đủ đồ cho khách. Đơn sẽ đóng và không thu tiền.',
    }[status] ?? `Chuyển đơn sang trạng thái “${STATUS[nextStatus][0]}”?`,
    confirmLabel: delivering ? 'Đã giao, hoàn thành' : label,
    confirmClass: delivering ? 'btn-success' : 'btn-primary',
    run: advance,
  })
  const openCollectConfirm = () => setConfirming({
    title: 'Xác nhận đã giao & thu tiền mặt',
    desc: 'Xác nhận đã bàn giao đủ đồ sạch và thu đủ tiền mặt từ khách.',
    amount: order.total,
    confirmLabel: 'Đã giao & thu đủ tiền',
    confirmClass: 'btn-success',
    run: collect,
  })
  return (
    <div className="card next-step mb-4"><div className="card-pad">
      <CardTitle icon={STATUS[nextStatus][2]} title={delivering ? 'Giao đồ cho khách' : status === 'Returning' ? 'Trả lại đồ' : 'Cập nhật tiến độ'} />
      {status === 'Done' && <p className="small text-secondary">Gọi khách <a href={`tel:${order.phone}`}>{order.phone}</a> trước khi đi. Khách nhận thông báo để ý điện thoại.</p>}
      {delivering && unpaid && <div className="mb-3"><div className="small text-secondary">Cần thu của khách</div><div className="pay-amount tnum">{money(order.total)}</div></div>}
      <input className="form-control mb-2" placeholder="Ghi chú (không bắt buộc)" aria-label="Ghi chú" maxLength={150} value={note} onChange={(e) => setNote(e.target.value)} />
      {failing ? (
        <>
          <select className="form-select mb-2" aria-label="Lý do thất bại" value={reason} onChange={(e) => setReason(e.target.value)}>{FAIL_REASONS.map((r) => <option key={r}>{r}</option>)}</select>
          {status !== 'Delivering' && (
            <div className="mb-2">
              <label className="form-label small d-block mb-1">{status === 'Pending' ? 'Hẹn giờ lấy lại (tùy chọn)' : 'Hẹn giờ trả lại (tùy chọn)'}</label>
              <input type="datetime-local" className="form-control form-control-sm" value={nextAt} onChange={(e) => setNextAt(e.target.value)} />
            </div>
          )}
          <div className="d-flex gap-2">
            <button type="button" className="btn btn-warning flex-fill" disabled={busy} onClick={fail}>
              {status === 'Pending' ? 'Xác nhận chưa lấy được' : status === 'Returning' ? 'Xác nhận chưa trả được' : 'Xác nhận không giao được'}
            </button>
            <button type="button" className="btn btn-ghost" onClick={() => setFailing(false)}>Quay lại</button>
          </div>
          {delivering && <div className="small text-secondary mt-2">Đơn quay về “Đã giặt xong”, khách được báo để chọn lại giờ giao.</div>}
        </>
      ) : (
        <div className="d-grid gap-2">
          {delivering && pending
            ? <p className="small mb-0"><strong>Khách đã báo chuyển khoản.</strong> Xác nhận hoặc từ chối ở mục “Thanh toán” trước khi hoàn thành đơn.</p>
            : delivering && unpaid
              ? <><button type="button" className="btn btn-success btn-lg" disabled={busy} onClick={openCollectConfirm}><i className="bi bi-cash-coin" aria-hidden="true" />Đã giao & thu tiền mặt</button><div className="small text-secondary">Khách muốn chuyển khoản tại chỗ: khách bấm “Tôi đã chuyển khoản”, bạn xác nhận ở mục “Thanh toán”.</div></>
              : <button type="button" className="btn btn-primary btn-lg" disabled={busy} onClick={openAdvanceConfirm}>{delivering ? 'Đã giao đồ, hoàn thành đơn' : label}<i className="bi bi-arrow-right" aria-hidden="true" /></button>}
          {canFail && <button type="button" className="btn btn-outline-warning" disabled={busy} onClick={() => setFailing(true)}><i className="bi bi-house-x" aria-hidden="true" />{status === 'Pending' ? 'Chưa lấy được / Hẹn lại' : status === 'Returning' ? 'Chưa trả được / Hẹn lại' : 'Không giao được'}</button>}
        </div>
      )}
      {confirming && (
        <Modal title={confirming.title} onClose={closeConfirm}>
          <p className="text-secondary mb-3">{confirming.desc}</p>
          <div className="rounded-3 bg-light p-3 mb-3 small">
            <div className="d-flex justify-content-between align-items-center gap-2 mb-1">
              <strong className="code fs-6">{order.code}</strong>
              <StatusBadge value={order.status} />
            </div>
            <div><strong>{order.contactName}</strong> · <a href={`tel:${order.phone}`}>{order.phone}</a></div>
            <div className="text-secondary">{order.address}</div>
            {note.trim() && <div className="mt-1">Ghi chú: <strong>{note.trim()}</strong></div>}
            {confirming.amount != null && (
              <div className="border-top mt-2 pt-2 d-flex justify-content-between align-items-baseline">
                <span>Tiền mặt cần thu</span>
                <strong className="pay-amount tnum fs-4">{money(confirming.amount)}</strong>
              </div>
            )}
          </div>
          <div className="d-flex justify-content-end gap-2">
            <button type="button" className="btn btn-ghost" disabled={busy} onClick={closeConfirm}>Hủy</button>
            <button type="button" className={`btn ${confirming.confirmClass}`} disabled={busy} onClick={confirming.run}>
              {busy ? <><span className="spinner-border spinner-border-sm" aria-hidden="true" />Đang xử lý...</> : confirming.confirmLabel}
            </button>
          </div>
        </Modal>
      )}
    </div></div>
  )
}
