import { useCallback, useState } from 'react'
import { Link, useNavigate, useParams } from 'react-router-dom'
import { api, uploadImage } from '../api.js'
import { useApp } from '../context.jsx'
import { dateTime, FLOW, localInput, METHOD, money, quantityStep, STATUS } from '../format.js'
import { AuthImage, CardTitle, Loading, Modal, PageHead, PaymentBadge, StatusBadge, useFetch } from '../ui.jsx'

const ENDED = ['Cancelled', 'Returning', 'Returned']
const FAIL_REASONS = ['Khách vắng nhà', 'Không liên lạc được khách', 'Khách hẹn lại giờ khác', 'Không tìm được địa chỉ']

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

const qty = (n, unit) => `${n.toLocaleString('vi-VN')} ${unit}`

function Items({ order, staff, act }) {
  const [draft, setDraft] = useState(null)
  // Trước khi lấy đồ nhân viên sửa theo điện thoại của khách; đồ đã ở tiệm thì nhập ở khung báo giá.
  const canEdit = staff && order.canEditItems && order.status === 'Pending'
  const editing = draft !== null && canEdit
  const estimate = order.needsWeighing && !ENDED.includes(order.status)
  const save = async (e) => {
    e.preventDefault()
    const body = order.items.map((i) => ({ serviceId: i.serviceId, quantity: Number(draft[i.serviceId]) }))
    if (await act(`/orders/${order.id}/items`, 'PUT', body, 'Đã cập nhật số lượng.')) setDraft(null)
  }
  const startEdit = () => setDraft(Object.fromEntries(order.items.map((i) => [i.serviceId, i.quantity])))
  return (
    <form onSubmit={save}>
      <div className="table-responsive">
        <table className="table table-stack align-middle">
          <thead><tr><th>Dịch vụ</th><th className="text-end">Đơn giá</th><th className="text-end">Số lượng</th><th className="text-end">Thành tiền</th></tr></thead>
          <tbody>
            {order.items.map((i) => {
              const guess = estimate && i.unit === 'kg'
              return (
                <tr key={i.id}>
                  <td data-label="Dịch vụ" className="fw-semibold">{i.serviceName}</td>
                  <td data-label="Đơn giá" className="text-end tnum">{money(i.unitPrice)}/{i.unit}</td>
                  <td data-label="Số lượng" className="text-end">
                    {editing
                      ? <input type="number" className="form-control form-control-sm d-inline-block" style={{ width: 100 }} aria-label={`Số lượng ${i.serviceName}`} required min={quantityStep(i.unit)} max={100} step={quantityStep(i.unit)} value={draft[i.serviceId]} onChange={(e) => setDraft({ ...draft, [i.serviceId]: e.target.value })} />
                      : <div>{guess && '≈ '}{qty(i.quantity, i.unit)}
                        {guess && <small className="d-block text-secondary">khách ước tính</small>}
                        {!guess && i.estimatedQuantity !== i.quantity && <small className="d-block text-secondary">khai ban đầu {qty(i.estimatedQuantity, i.unit)}</small>}
                      </div>}
                  </td>
                  <td data-label="Thành tiền" className="text-end fw-semibold tnum">{guess && '≈ '}{money(Math.round(i.unitPrice * i.quantity))}</td>
                </tr>
              )
            })}
          </tbody>
        </table>
      </div>
      <div className="px-md-3">
        <div className="sum-row"><span className="text-secondary">Phí giao nhận</span><span className="tnum">{money(order.shippingFee)}</span></div>
        {order.loyaltyDiscount > 0 && (
          <div className="sum-row text-success fw-semibold">
            <span><i className="bi bi-gift me-1" aria-hidden="true" />{order.loyaltyNote || 'Ưu đãi khách thân thiết'}</span>
            <span className="tnum">-{money(order.loyaltyDiscount)}</span>
          </div>
        )}
        <div className="sum-total"><strong>{estimate ? 'Tạm tính' : 'Tổng cộng'}</strong><span className="pay-amount tnum">{estimate && '≈ '}{money(order.total)}</span></div>
      </div>
      {canEdit && <div className="mt-3">{editing
        ? <><button key="save" className="btn btn-primary btn-sm me-2">Lưu số lượng</button><button key="cancel" type="button" className="btn btn-ghost btn-sm" onClick={() => setDraft(null)}>Hủy sửa</button></>
        : <button key="edit" type="button" className="btn btn-outline-primary btn-sm" onClick={startEdit}><i className="bi bi-pencil" aria-hidden="true" />Sửa số lượng</button>}</div>}
    </form>
  )
}

/** Nhân viên cân/đếm tại tiệm rồi gửi báo giá. Ô kg để trống để buộc nhập theo mặt cân, không lưu nhầm số ước tính. */
function Quote({ order, busy, act, setData }) {
  const { notify } = useApp()
  const requote = order.status === 'Quoted'
  const heavy = order.items.some((i) => i.unit === 'kg')
  const [values, setValues] = useState(() => Object.fromEntries(order.items.filter((i) => requote || i.unit !== 'kg').map((i) => [i.serviceId, i.quantity])))
  const [photo, setPhoto] = useState(null)
  const [itemCount, setItemCount] = useState(order.itemCount ?? '')
  const [inspection, setInspection] = useState('')
  const [saving, setSaving] = useState(false)
  const save = async (e) => {
    e.preventDefault()
    setSaving(true)
    try {
      if (photo) {
        setData(await uploadImage(`/orders/${order.id}/scale-photo`, photo))
        setPhoto(null)
      }
      const body = order.items.map((i) => ({ serviceId: i.serviceId, quantity: Number(values[i.serviceId]) }))
      const qs = new URLSearchParams({ inspection, ...(itemCount ? { itemCount: String(itemCount) } : {}) }).toString()
      await act(`/orders/${order.id}/items?${qs}`, 'PUT', body, requote || heavy ? 'Đã gửi báo giá, khách đã được thông báo.' : 'Đã lưu kết quả kiểm tra.')
    } catch (err) {
      notify(err.message, 'danger')
    } finally {
      setSaving(false)
    }
  }
  return (
    <form className={`card mb-4 ${requote ? '' : 'next-step'}`} onSubmit={save}><div className="card-pad">
      <CardTitle icon="speedometer2" title={requote ? 'Cân/đếm lại và gửi lại báo giá' : 'Cân/đếm, kiểm tra và gửi báo giá'} />
      {order.items.map((i) => (
        <label className="d-block mb-3" key={i.id}>
          <span className="form-label d-block mb-1">{i.serviceName} <span className="fw-normal text-secondary">(khách khai {qty(i.estimatedQuantity, i.unit)})</span></span>
          <div className="input-group"><input type="number" className="form-control" required min={quantityStep(i.unit)} max={100} step={quantityStep(i.unit)} inputMode={i.unit === 'kg' ? 'decimal' : 'numeric'} placeholder={i.unit === 'kg' ? 'Số trên cân' : 'Số lượng đếm được'} value={values[i.serviceId] ?? ''} onChange={(e) => setValues({ ...values, [i.serviceId]: e.target.value })} /><span className="input-group-text">{i.unit}</span></div>
        </label>
      ))}
      {order.items.some((i) => i.unit === 'kg') && (
        <label className="d-block mb-3">
          <span className="form-label d-block mb-1">Ảnh mặt cân <span className="fw-normal text-secondary">(nên có, để khách đối chiếu)</span></span>
          <input type="file" className="form-control" accept="image/jpeg,image/png,image/webp" capture="environment" onChange={(e) => setPhoto(e.target.files[0] ?? null)} />
        </label>
      )}
      <label className="d-block mb-3">
        <span className="form-label d-block mb-1">Tổng số món đếm được <span className="fw-normal text-secondary">(tùy chọn, đối chiếu chống thiếu đồ)</span></span>
        <div className="input-group"><input type="number" className="form-control" min={1} max={500} inputMode="numeric" placeholder="VD: 12" value={itemCount} onChange={(e) => setItemCount(e.target.value)} /><span className="input-group-text">món</span></div>
      </label>
      <label className="d-block mb-3">
        <span className="form-label d-block mb-1">Tình trạng đồ khi kiểm tra</span>
        <textarea className="form-control" rows={2} maxLength={250} placeholder="VD: áo trắng có vết ố ở cổ, quần jean ra màu..." value={inspection} onChange={(e) => setInspection(e.target.value)} />
      </label>
      <button className="btn btn-primary btn-lg w-100" disabled={busy || saving}><i className="bi bi-send-check" aria-hidden="true" />{saving ? 'Đang lưu...' : requote ? 'Gửi lại báo giá' : heavy ? 'Gửi báo giá cho khách' : 'Lưu kết quả kiểm tra'}</button>
      <div className="small text-secondary mt-2">{heavy || requote
        ? 'Khách xác nhận trên web (hoặc bạn ghi nhận khi khách trả lời qua điện thoại) rồi mới giặt.'
        : 'Đúng số lượng khách đặt thì giá không đổi, đơn chuyển sang giặt luôn. Số lượng khác thì gửi báo giá để khách xác nhận.'}</div>
    </div></form>
  )
}

const RETURN_PRESETS = [['Sau 30 phút', 30], ['Sau 60 phút', 60], ['Sau 2 giờ', 120]]

/** Báo giá đang chờ: khách bấm đồng ý/từ chối; nhân viên ghi nhận thay khi khách trả lời qua điện thoại. */
function Decision({ order, staff, busy, act }) {
  const { data: shop } = useFetch('/settings')
  const [rejecting, setRejecting] = useState(false)
  const [reason, setReason] = useState('')
  const [returnAt, setReturnAt] = useState(() => localInput(new Date(Date.now() + 60 * 60000)))
  const pickPreset = (mins) => setReturnAt(localInput(new Date(Date.now() + mins * 60000)))
  const decide = (approve) => act(
    `/orders/${order.id}/decision`,
    'POST',
    { approve, note: reason, amount: order.total, returnAt: approve ? null : returnAt },
    approve ? 'Đã đồng ý, tiệm bắt đầu giặt.' : 'Đã từ chối, tiệm sẽ trả lại đồ theo giờ đã hẹn.',
  )
  return (
    <div className="card next-step mb-4"><div className="card-pad">
      <CardTitle icon="receipt" title={staff ? 'Chờ khách xác nhận báo giá' : 'Xác nhận báo giá'} />
      <div className="small text-secondary">Giá sau khi cân/đếm tại tiệm</div>
      <div className="pay-amount tnum mb-2">{money(order.total)}</div>
      <p className="small mb-3">{staff
        ? <>Khách đã được thông báo trên web và ứng dụng; hệ thống tự nhắc nếu khách chưa trả lời. Nếu vẫn chưa phản hồi, hãy gọi <a href={`tel:${order.phone}`}>{order.phone}</a> rồi ghi nhận câu trả lời.</>
        : <>Xem khối lượng, tình trạng đồ bên dưới. Đồng ý thì tiệm bắt đầu giặt; không đồng ý thì tiệm mang trả lại đồ, không tính tiền giặt.{shop?.shopPhone && <> Cần hỏi thêm: <a href={`tel:${shop.shopPhone}`}>{shop.shopPhone}</a>.</>}</>}</p>
      {rejecting ? (
        <>
          <input className="form-control mb-2" placeholder="Lý do (không bắt buộc), VD: giá cao hơn dự kiến" aria-label="Lý do không đồng ý" maxLength={200} value={reason} onChange={(e) => setReason(e.target.value)} />
          <div className="mb-2">
            <label className="form-label small d-block mb-1">Thời gian dự kiến trả lại đồ</label>
            <div className="d-flex flex-wrap gap-1 mb-2">
              {RETURN_PRESETS.map(([text, mins]) => (
                <button type="button" key={mins} className="btn btn-soft btn-sm" onClick={() => pickPreset(mins)}>{text}</button>
              ))}
            </div>
            <input type="datetime-local" className="form-control form-control-sm" aria-label="Thời gian trả lại đồ" required value={returnAt} onChange={(e) => setReturnAt(e.target.value)} />
          </div>
          <div className="d-flex gap-2">
            <button type="button" className="btn btn-danger flex-fill" disabled={busy} onClick={() => decide(false)}>Xác nhận trả lại đồ</button>
            <button type="button" className="btn btn-ghost" onClick={() => setRejecting(false)}>Quay lại</button>
          </div>
        </>
      ) : (
        <div className="d-grid gap-2">
          <button type="button" className="btn btn-success btn-lg" disabled={busy} onClick={() => decide(true)}><i className="bi bi-check2-circle" aria-hidden="true" />{staff ? 'Khách đồng ý (qua điện thoại)' : 'Đồng ý, tiến hành giặt'}</button>
          <button type="button" className="btn btn-outline-danger" disabled={busy} onClick={() => setRejecting(true)}>{staff ? 'Khách không đồng ý' : 'Không đồng ý, trả lại đồ'}</button>
        </div>
      )}
    </div></div>
  )
}

function QuoteNotice({ order, staff }) {
  if (order.status === 'Cancelled') return null
  if (order.status === 'Returning') {
    const why = order.history.findLast((h) => h.status === 'Returning')
    return (
      <div className="note mb-4">
        <i className="bi bi-arrow-return-left" aria-hidden="true" />
        <span>
          <strong>Đơn không giặt, tiệm đang trả lại đồ (không thu tiền).</strong>
          {order.returnAt && <span className="d-block mt-1">Dự kiến trả đồ lúc: <strong>{dateTime(order.returnAt)}</strong></span>}
          {why && <span className="d-block mt-1">{why.note}</span>}
        </span>
      </div>
    )
  }
  if (['Pending', 'Received'].includes(order.status)) {
    if (staff) return null
    return order.needsWeighing
      ? <p className="note mb-4"><i className="bi bi-info-circle" aria-hidden="true" /><span><strong>Giá đang là tạm tính.</strong> Bạn không cần cân đồ: tiệm lấy đồ về, cân và kiểm tra tại tiệm rồi gửi báo giá tại đây. Tiệm chỉ giặt sau khi bạn đồng ý.</span></p>
      : <p className="note mb-4"><i className="bi bi-info-circle" aria-hidden="true" /><span>Tiệm lấy đồ về đếm và kiểm tra. Đúng số lượng bạn đặt thì giặt luôn; nếu khác, tiệm gửi báo giá để bạn xác nhận trước khi giặt.</span></p>
  }
  if (!order.weighedAt) return null
  const checked = order.history.findLast((h) => h.note.startsWith('Kiểm tra đồ: '))
  return (
    <div className="note ok mb-4">
      <i className="bi bi-patch-check" aria-hidden="true" />
      <span><strong>Đã cân/đếm lúc {dateTime(order.weighedAt)}{order.itemCount ? ` (${order.itemCount} món)` : ''}.</strong> Số lượng và giá bên dưới là số thực tế.
        {checked && <span className="d-block mt-1">{checked.note}</span>}</span>
      {order.scalePhotoUrl && <AuthImage src={order.scalePhotoUrl} alt="Ảnh mặt cân" className="scale-photo" />}
    </div>
  )
}

function Payment({ order, staff, busy, act, pay }) {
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
        {order.refundAmount > 0 && <span className="d-block small text-danger mt-1 fw-semibold">Đã hoàn tiền {money(order.refundAmount)} ({order.refundNote})</span>}
      </div>
      {body}
    </div></div>
  )
}

/** Các bước nhân viên tự chuyển: lấy đồ, giặt xong, đi giao, giao xong, trả đồ xong. */
function Progress({ order, busy, act }) {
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

function DeliveryTime({ order, busy, act }) {
  const [value, setValue] = useState(null)
  const canChange = ['Quoted', 'Washing', 'Done'].includes(order.status)
  if (value === null) {
    return <>{dateTime(order.deliveryAt)}{canChange && <button type="button" className="btn btn-link btn-sm p-0 ms-2 align-baseline" onClick={() => setValue(localInput(new Date(order.deliveryAt)))}>Đổi giờ</button>}</>
  }
  const save = async (e) => {
    e.preventDefault()
    if (await act(`/orders/${order.id}/delivery`, 'PUT', { deliveryAt: value }, 'Đã đổi giờ giao.')) setValue(null)
  }
  return (
    <form className="d-flex gap-2 mt-1" onSubmit={save}>
      <input type="datetime-local" className="form-control form-control-sm" aria-label="Giờ giao mới" required value={value} onChange={(e) => setValue(e.target.value)} />
      <button className="btn btn-primary btn-sm" disabled={busy}>Lưu</button>
      <button type="button" className="btn btn-ghost btn-sm" onClick={() => setValue(null)}>Hủy</button>
    </form>
  )
}

/** Đổi giờ lấy đồ khi tiệm chưa lấy; giờ giao tự dời theo (máy chủ kiểm tra giờ mở cửa và thời gian xử lý). */
function PickupTime({ order, busy, act }) {
  const [value, setValue] = useState(null)
  if (value === null) {
    return <>{dateTime(order.pickupAt)}{order.status === 'Pending' && <button type="button" className="btn btn-link btn-sm p-0 ms-2 align-baseline" onClick={() => setValue(localInput(new Date(order.pickupAt)))}>Đổi giờ lấy</button>}</>
  }
  const save = async (e) => {
    e.preventDefault()
    if (await act(`/orders/${order.id}/pickup`, 'PUT', { pickupAt: value }, 'Đã đổi giờ lấy đồ, giờ giao dời theo tương ứng.')) setValue(null)
  }
  return (
    <form className="mt-1" onSubmit={save}>
      <div className="d-flex gap-2">
        <input type="datetime-local" className="form-control form-control-sm" aria-label="Giờ lấy đồ mới" required min={localInput(new Date(Date.now() + 3600000))} value={value} onChange={(e) => setValue(e.target.value)} />
        <button className="btn btn-primary btn-sm" disabled={busy}>Lưu</button>
        <button type="button" className="btn btn-ghost btn-sm" onClick={() => setValue(null)}>Hủy</button>
      </div>
      <small className="text-secondary">Giờ giao sẽ dời theo cùng khoảng thời gian.</small>
    </form>
  )
}

/** Admin chọn nhân viên phụ trách chuyến; nhân viên được báo ngay. */
function AssignStaff({ order, busy, act }) {
  const { data: staff } = useFetch('/admin/users?role=Staff')
  const [value, setValue] = useState('')
  if (['Completed', 'Cancelled', 'Returned'].includes(order.status) || !staff) return null
  const active = staff.filter((u) => u.isActive)
  return (
    <form className="d-grid gap-2 mb-3" onSubmit={(e) => { e.preventDefault(); act(`/orders/${order.id}/assign?staffId=${value}`, 'POST', undefined, 'Đã phân công, nhân viên đã được báo.') }}>
      <select className="form-select form-select-sm" aria-label="Phân công nhân viên" required value={value} onChange={(e) => setValue(e.target.value)}>
        <option value="">{order.assignedStaffName ? 'Đổi người phụ trách...' : 'Chọn nhân viên phụ trách...'}</option>
        {active.filter((u) => u.id !== order.assignedStaffId).map((u) => <option key={u.id} value={u.id}>{u.fullName}</option>)}
      </select>
      <button className="btn btn-soft btn-sm text-nowrap" disabled={busy || !value}>Phân công</button>
    </form>
  )
}

function ReturnTime({ order, busy, act }) {
  const [value, setValue] = useState(null)
  const canChange = order.status === 'Returning'
  const base = order.returnAt || new Date(Date.now() + 60 * 60000).toISOString()
  if (value === null) {
    return <>{order.returnAt ? dateTime(order.returnAt) : 'Chưa hẹn giờ'}{canChange && <button type="button" className="btn btn-link btn-sm p-0 ms-2 align-baseline" onClick={() => setValue(localInput(new Date(base)))}>Đổi giờ trả</button>}</>
  }
  const save = async (e) => {
    e.preventDefault()
    if (await act(`/orders/${order.id}/return-time`, 'PUT', { returnAt: value }, 'Đã cập nhật giờ trả đồ.')) setValue(null)
  }
  return (
    <form className="d-flex gap-2 mt-1" onSubmit={save}>
      <input type="datetime-local" className="form-control form-control-sm" aria-label="Giờ trả đồ mới" required value={value} onChange={(e) => setValue(e.target.value)} />
      <button className="btn btn-primary btn-sm" disabled={busy}>Lưu</button>
      <button type="button" className="btn btn-ghost btn-sm" onClick={() => setValue(null)}>Hủy</button>
    </form>
  )
}

const COMPLAINT_TYPES = ['Trả thiếu đồ', 'Hư hại / Đứt nút / Rách', 'Ủi hỏng / Phai màu', 'Chưa sạch như yêu cầu', 'Khác']

function ReviewCard({ order, staff, busy, act }) {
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

function ComplaintCard({ order, staff, busy, act }) {
  const { data: shop } = useFetch('/settings')
  const [openForm, setOpenForm] = useState(false)
  const [type, setType] = useState(COMPLAINT_TYPES[0])
  const [note, setNote] = useState('')
  const [resolution, setResolution] = useState('')
  const [comp, setComp] = useState('0')

  const eligible = order.status === 'Completed' || order.status === 'Cancelled'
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
function AdminRecoveryCard({ order, busy, act }) {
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

const Info = ({ icon, label, children }) => (
  <div className="meta mb-3"><i className={`bi bi-${icon}`} aria-hidden="true" /><span><small>{label}</small>{children}</span></div>
)

export default function OrderDetail() {
  const { id } = useParams()
  const navigate = useNavigate()
  const { user, setCart, notify } = useApp()
  const { data: order, error, setData, reload } = useFetch(`/orders/${id}`, 60000)
  const [busy, setBusy] = useState(false)
  const [requote, setRequote] = useState(false)
  const [showAllHistory, setShowAllHistory] = useState(false)
  if (!order) return <Loading error={error} />

  const staff = user.role !== 'Customer'
  const reorder = () => {
    setCart(Object.fromEntries(order.items.map((i) => [i.serviceId, i.estimatedQuantity || i.quantity])))
    notify('Đã nạp lại các dịch vụ từ đơn cũ vào giỏ.')
    navigate('/dat-don')
  }
  const act = async (path, method, body, message) => {
    setBusy(true)
    try {
      const headers = order.rowVersion ? { 'If-Match': order.rowVersion } : undefined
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
      <Link to="/don-hang" className="btn btn-ghost btn-sm mb-2"><i className="bi bi-arrow-left" aria-hidden="true" />Danh sách đơn</Link>
      <PageHead eyebrow={`Đặt lúc ${dateTime(order.createdAt)}`} title={`Đơn ${order.code}`}>
        {order.isWalkIn && <span className="pill pill-info">Tại quầy</span>}
        <StatusBadge value={order.status} />
        <PaymentBadge value={order.paymentStatus} />
        {order.isOverdue && <span className="pill pill-danger">Quá hạn</span>}
        {order.pickupFailCount > 0 && order.status === 'Pending' && <span className="pill pill-warning">Lấy lỗi ×{order.pickupFailCount}</span>}
        {order.deliveryFailCount > 0 && <span className="pill pill-warning">Giao lỗi ×{order.deliveryFailCount}</span>}
        {order.complaintStatus === 'Open' && <span className="pill pill-danger">Có khiếu nại</span>}
        {staff && <button type="button" className="btn btn-soft btn-sm d-print-none" onClick={() => window.print()}><i className="bi bi-printer" aria-hidden="true" />In phiếu</button>}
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
    </>
  )
}
