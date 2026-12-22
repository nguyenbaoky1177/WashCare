import { useState } from 'react'
import { dateTime, ENDED, METHOD, money } from '../../format.js'
import { CardTitle, PaymentBadge } from '../../ui.jsx'
import { useFetch } from '../../useFetch.js'

function TransferInfo({ order }) {
  const { data: shop } = useFetch('/settings')
  const [broken, setBroken] = useState(false)
  if (!shop) return null
  const hasBank = shop.bankCode && shop.bankAccountNo
  const qr = `https://img.vietqr.io/image/${shop.bankCode}-${shop.bankAccountNo}-compact2.png?amount=${Math.round(order.total)}&addInfo=${order.code}&accountName=${encodeURIComponent(shop.bankAccountName)}`
  return (
    <div className="qr-box">
      {shop.bankAccountNo === '0000000000' && <div className="alert alert-warning py-1 small">Tài khoản DEMO, không chuyển tiền thật.</div>}
      {hasBank ? (
        <>
          {!broken && <img src={qr} alt={`Mã QR chuyển khoản cho đơn ${order.code}`} className="d-block mx-auto mb-2 rounded-3" style={{ width: '100%', maxWidth: 260, minHeight: 200 }} onError={() => setBroken(true)} />}
          <div>Ngân hàng <strong>{shop.bankCode}</strong> · STK <strong>{shop.bankAccountNo}</strong></div>
          <div className="small text-secondary">{shop.bankAccountName}</div>
        </>
      ) : <div>Tiệm chưa cấu hình tài khoản ngân hàng.</div>}
      {shop.momoPhone && <div className="mt-1">MoMo: <strong>{shop.momoPhone}</strong></div>}
      <div className="mt-2">Số tiền <strong>{money(order.total)}</strong> · Nội dung <strong>{order.code}</strong></div>
    </div>
  )
}

export function Payment({ order, staff, busy, act, pay }) {
  const [wantsQr, setWantsQr] = useState(false)
  const started = ['Washing', 'Done', 'Delivering'].includes(order.status)
  const cash = order.paymentMethod === 'Cash'
  const pending = order.paymentStatus === 'PendingConfirm'
  const ended = ENDED.includes(order.status)
  let body = null
  if (order.paymentStatus !== 'Paid' && !ended) {
    if (staff) {
      body = !started
        ? <p className="small text-secondary mb-0">{cash ? 'Tiền mặt thu khi giao đồ cho khách.' : 'Khách chuyển khoản sau khi đồng ý báo giá.'}</p>
        : cash && !pending
          ? <p className="small text-secondary mb-0">Tiền mặt thu khi giao đồ cho khách.</p>
          : <div className="d-grid gap-2">
            {pending
              ? <p className="small mb-0"><strong>Khách báo đã chuyển khoản.</strong> Kiểm tra tài khoản (nội dung {order.code}) trước khi xác nhận.</p>
              : <p className="small text-secondary mb-0">Khách chưa báo chuyển khoản. Chỉ bấm nút dưới khi tài khoản tiệm đã nhận tiền.</p>}
            <button type="button" className="btn btn-outline-success" disabled={busy} onClick={() => window.confirm(`Đã kiểm tra tài khoản và nhận đủ ${money(order.total)}?`) && pay('Paid', 'Transfer', 'Đã xác nhận chuyển khoản.')}><i className="bi bi-bank" aria-hidden="true" />Xác nhận đã nhận chuyển khoản</button>
            {pending && <button type="button" className="btn btn-outline-danger" disabled={busy} onClick={() => pay('Unpaid', 'Transfer', 'Đã báo khách chưa nhận được tiền.')}>Chưa nhận được tiền</button>}
          </div>
    } else if (!started) {
      body = <p className="small text-secondary mb-0">{cash ? 'Bạn trả tiền mặt cho nhân viên khi nhận lại đồ sạch.' : 'Mã QR sẽ hiện ở đây sau khi bạn đồng ý báo giá.'}</p>
    } else if (pending) {
      body = <p className="small mb-0"><span className="spinner-grow spinner-grow-sm text-warning me-2" aria-hidden="true" />Tiệm đang kiểm tra tài khoản và sẽ xác nhận khoản chuyển của bạn.</p>
    } else if (cash && !wantsQr) {
      body = <><p className="small mb-2">Bạn trả <strong>{money(order.total)}</strong> tiền mặt khi nhận lại đồ.</p><button type="button" className="btn btn-outline-primary btn-sm" onClick={() => setWantsQr(true)}><i className="bi bi-qr-code" aria-hidden="true" />Tôi muốn chuyển khoản</button></>
    } else {
      body = <>
        <TransferInfo order={order} />
        <button type="button" className="btn btn-primary w-100" disabled={busy} onClick={() => act(`/orders/${order.id}/report-transfer`, 'POST', undefined, 'Đã báo tiệm, tiệm sẽ kiểm tra và xác nhận.')}><i className="bi bi-send-check" aria-hidden="true" />Tôi đã chuyển khoản</button>
        <p className="small text-secondary mt-2 mb-0">Bấm sau khi chuyển xong. Hoặc trả tiền mặt cho nhân viên khi nhận đồ.</p>
      </>
    }
  }
  // Đơn hủy / trả lại đồ chưa thu đồng nào: không hiện số tiền kèm 'Chưa thanh toán' để tránh thu nhầm.
  if (ended && order.paymentStatus !== 'Paid' && !(order.refundAmount > 0)) {
    return (
      <div className="card mb-4"><div className="card-pad">
        <CardTitle icon="wallet2" title="Thanh toán" />
        <p className="mb-0"><strong>Không thu tiền.</strong> <span className="text-secondary">{order.status === 'Cancelled' ? 'Đơn đã hủy.' : 'Đơn không giặt, tiệm trả lại đồ cho khách.'}</span></p>
      </div></div>
    )
  }
  return (
    <div className="card mb-4"><div className="card-pad">
      <CardTitle icon="wallet2" title="Thanh toán" />
      <div className="pay-amount tnum">{order.needsWeighing && !ended && '≈ '}{money(order.total)}</div>
      <div className="mb-3">
        <div className="d-flex flex-wrap align-items-center gap-2">
          <span>{METHOD[order.paymentMethod]}</span>
          <PaymentBadge value={order.paymentStatus} />
        </div>
        {order.paidAt && <span className="d-block small text-secondary mt-1">Thu lúc {dateTime(order.paidAt)}</span>}
        {order.refundAmount > 0 && <span className="d-block small text-danger mt-1 fw-semibold">Đã hoàn tiền {money(order.refundAmount)}<span className="fw-normal text-secondary clamp-3" title={order.refundNote}>{order.refundNote}</span></span>}
      </div>
      {body}
    </div></div>
  )
}

/** Các bước nhân viên tự chuyển: lấy đồ, giặt xong, đi giao, giao xong, trả đồ xong. */
