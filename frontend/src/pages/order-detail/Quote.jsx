import { useState } from 'react'
import { uploadImage } from '../../api.js'
import { useApp } from '../../app-context.js'
import { dateTime, ENDED, localInput, money, quantityStep } from '../../format.js'
import { AuthImage, CardTitle } from '../../ui.jsx'
import { useFetch } from '../../useFetch.js'

const qty = (n, unit) => `${n.toLocaleString('vi-VN')} ${unit}`

export function Items({ order, staff, act }) {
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
        {order.voucherDiscount > 0 && (
          <div className="sum-row text-success fw-semibold">
            <span><i className="bi bi-ticket-perforated me-1" aria-hidden="true" />Mã giảm giá ({order.voucherCode})</span>
            <span className="tnum">-{money(order.voucherDiscount)}</span>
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

export function Quote({ order, busy, act, setData }) {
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
      let rowVersion = order.rowVersion
      if (photo) {
        const withPhoto = await uploadImage(`/orders/${order.id}/scale-photo`, photo)
        setData(withPhoto)
        setPhoto(null)
        rowVersion = withPhoto.rowVersion
      }
      const body = order.items.map((i) => ({ serviceId: i.serviceId, quantity: Number(values[i.serviceId]) }))
      const qs = new URLSearchParams({ inspection, ...(itemCount ? { itemCount: String(itemCount) } : {}) }).toString()
      await act(`/orders/${order.id}/items?${qs}`, 'PUT', body, requote || heavy ? 'Đã gửi báo giá, khách đã được thông báo.' : 'Đã lưu kết quả kiểm tra.', rowVersion)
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

export function Decision({ order, staff, busy, act }) {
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

export function QuoteNotice({ order, staff }) {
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
