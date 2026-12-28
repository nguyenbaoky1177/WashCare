import { useEffect, useRef, useState } from 'react'
import { Link, Navigate, useNavigate } from 'react-router-dom'
import { api } from '../api.js'
import { useApp } from '../app-context.js'
import { dateTime, localInput, METHOD, money, quantityStep, voucherAmount } from '../format.js'
import { CardTitle, Empty, Field, Form, Loading, Modal, PageHead, ServiceImage } from '../ui.jsx'
import { useFetch } from '../useFetch.js'

const BAGS = [[3, 'Túi nhỏ', 'khoảng 12 áo thun'], [5, 'Túi vừa', 'đồ một người mỗi tuần'], [8, 'Túi lớn', 'đồ cả gia đình']]
const METHODS = [['Cash', 'cash-coin', 'Tiền mặt', 'Trả khi nhận lại đồ sạch'], ['Transfer', 'qr-code', 'Chuyển khoản', 'Quét QR sau khi bạn đồng ý báo giá']]

/** Thời điểm sớm nhất >= date nằm trong giờ mở cửa và không rơi vào ngày nghỉ (closedDates: "yyyy-MM-dd,..."). */
function inOpenHours(date, open, close, closedDates = '') {
  const d = new Date(date)
  if (d.getHours() > close || (d.getHours() === close && d.getMinutes() > 0)) { d.setDate(d.getDate() + 1); d.setHours(open, 0, 0, 0) }
  else if (d.getHours() < open) d.setHours(open, 0, 0, 0)
  const closed = new Set(closedDates.split(',').map((x) => x.trim()).filter(Boolean))
  for (let i = 0; i < 30 && closed.has(localInput(d).slice(0, 10)); i++) { d.setDate(d.getDate() + 1); d.setHours(open, 0, 0, 0) }
  return d
}

function Quantity({ service, value, onChange }) {
  const min = quantityStep(service.unit)
  const jump = service.unit === 'kg' ? 0.5 : 1
  const nudge = (delta) => onChange(Math.min(100, Math.max(min, Math.round(((Number(value) || 0) + delta) * 10) / 10)))
  return (
    <div className="stepper">
      <button type="button" aria-label={`Giảm ${service.name}`} disabled={Number(value) <= min} onClick={() => nudge(-jump)}><i className="bi bi-dash-lg" /></button>
      <input type="number" form="order" aria-label={`Số lượng ${service.name}`} required min={min} max={100} step={min} value={value} onChange={(e) => onChange(e.target.value)} />
      <span>{service.unit}</span>
      <button type="button" aria-label={`Tăng ${service.name}`} disabled={Number(value) >= 100} onClick={() => nudge(jump)}><i className="bi bi-plus-lg" /></button>
    </div>
  )
}

export default function Checkout() {
  const { user, cart, setQty, setCart, notify } = useApp()
  const { data: services, error } = useFetch('/services')
  const { data: shop } = useFetch('/settings')
  const { data: loyalty } = useFetch('/auth/loyalty')
  const { data: book } = useFetch('/addresses')
  const { data: activeVouchers } = useFetch('/vouchers/active')
  const navigate = useNavigate()
  const [saveAddr, setSaveAddr] = useState(true)
  // Mã chọn từ Kho voucher: giữ tới khi đặt xong hoặc khách bỏ mã, và tự áp dụng khi danh sách mã tải về.
  const [savedCode] = useState(() => sessionStorage.getItem('washcare_voucher') || '')
  const [voucherInput, setVoucherInput] = useState(savedCode)
  const [chosenVoucher, setAppliedVoucher] = useState()
  const appliedVoucher = chosenVoucher === undefined ? activeVouchers?.find((v) => v.code === savedCode) ?? null : chosenVoucher
  const [voucherBusy, setVoucherBusy] = useState(false)
  const [form, setForm] = useState(() => {
    const tomorrow = new Date()
    tomorrow.setDate(tomorrow.getDate() + 1)
    tomorrow.setHours(9, 0, 0, 0)
    return { contactName: user.fullName, phone: user.phone, address: user.address, pickupAt: localInput(tomorrow), deliveryAt: '', note: '', paymentMethod: 'Cash' }
  })
  const bind = (k) => ({ value: form[k], onChange: (e) => setForm({ ...form, [k]: e.target.value }) })
  const [defaultPickup] = useState(form.pickupAt)
  // Mốc 'bây giờ' lấy một lần khi mở trang để giờ tối thiểu không nhảy theo mỗi lần render.
  const [openedAt] = useState(() => Date.now())
  const [review, setReview] = useState(false)
  // Có địa chỉ mặc định trong sổ thì điền sẵn (một lần, không ghi đè khi khách đã sửa).
  const prefilled = useRef(false)
  useEffect(() => {
    const def = book?.find((a) => a.isDefault)
    if (prefilled.current || !def) return
    prefilled.current = true
    setForm((f) => (f.address && f.address !== user.address ? f : { ...f, contactName: def.recipientName, phone: def.phone, address: def.fullAddress }))
  }, [book, user.address])
  const [idemKey] = useState(() => (typeof crypto !== 'undefined' && crypto.randomUUID ? crypto.randomUUID() : `${Date.now()}-${Math.random()}`))

  useEffect(() => {
    if (!services) return
    const valid = new Set(services.map((s) => String(s.id)))
    const stale = Object.keys(cart).filter((id) => !valid.has(id))
    if (stale.length > 0) setCart((c) => Object.fromEntries(Object.entries(c).filter(([id]) => valid.has(id))))
  }, [services, cart, setCart])

  if (user.role !== 'Customer') return <Navigate to="/don-hang" replace />
  if (!services || !shop) return <Loading error={error} />
  const lines = services.filter((s) => s.id in cart)
  if (lines.length === 0) {
    return <div className="card"><Empty icon="basket2" title="Bạn chưa chọn dịch vụ nào" text="Chọn ít nhất một gói giặt để bắt đầu đặt đơn."><Link className="btn btn-primary" to="/#bang-gia">Chọn dịch vụ</Link></Empty></div>
  }

  const amount = (s) => Math.round(s.price * (Number(cart[s.id]) || 0))
  const subtotal = lines.reduce((sum, s) => sum + amount(s), 0)
  const shipping = shop.freeShipFrom > 0 && subtotal >= shop.freeShipFrom ? 0 : shop.shippingFee
  const loyaltyDiscount = loyalty?.eligible ? Math.min(loyalty.discountAmount, subtotal + shipping) : 0
  const voucher = voucherAmount(appliedVoucher, subtotal, shipping)
  const voucherDiscount = Math.min(voucher.discount, Math.max(0, subtotal + shipping - loyaltyDiscount))
  const grandTotal = Math.max(0, subtotal + shipping - loyaltyDiscount - voucherDiscount)
  const weighed = lines.some((s) => s.unit === 'kg')
  const approx = weighed ? '≈ ' : ''
  const hours = Math.max(...lines.map((s) => s.estimatedHours))
  // Giờ lấy mặc định (9:00 ngày mai) dời qua ngày nghỉ; giờ khách tự chọn thì giữ nguyên để máy chủ báo lỗi rõ ràng.
  const pickupAt = form.pickupAt === defaultPickup ? localInput(inOpenHours(new Date(defaultPickup), shop.openHour, shop.closeHour, shop.closedDates)) : form.pickupAt
  const typed = new Date(pickupAt)
  // Đang gõ dở có thể ra ngày không hợp lệ (VD năm 20261).
  const pickup = typed.getFullYear() < 9999 ? typed : new Date(openedAt)
  const earliest = localInput(inOpenHours(new Date(pickup.getTime() + hours * 3600000), shop.openHour, shop.closeHour, shop.closedDates))
  // Tự đề xuất giờ giao sớm nhất, người dùng có thể chọn muộn hơn.
  const delivery = form.deliveryAt > earliest ? form.deliveryAt : earliest

  const applyVoucher = async (codeText) => {
    const code = (codeText ?? voucherInput).trim().toUpperCase()
    if (!code) return
    setVoucherBusy(true)
    try {
      const res = await api('/vouchers/validate', { method: 'POST', body: { code, subtotal, shippingFee: shipping } })
      setAppliedVoucher(res)
      setVoucherInput(res.code)
      notify(`Đã áp dụng mã ${res.code} (-${money(res.discount)}).`)
    } catch (e) {
      setAppliedVoucher(null)
      notify(e.message, 'danger')
    } finally {
      setVoucherBusy(false)
    }
  }

  const submit = async () => {
    const order = await api('/orders', {
      method: 'POST',
      headers: { 'Idempotency-Key': idemKey },
      body: { ...form, voucherCode: voucher.discount > 0 ? appliedVoucher.code : '', pickupAt, deliveryAt: delivery, items: lines.map((s) => ({ serviceId: s.id, quantity: Number(cart[s.id]) })) },
    })
    setCart({})
    sessionStorage.removeItem('washcare_voucher')
    const known = book?.some((a) => a.fullAddress.trim().toLowerCase() === form.address.trim().toLowerCase())
    if (saveAddr && !known) await api('/addresses', { method: 'POST', body: { recipientName: form.contactName, phone: form.phone, fullAddress: form.address } }).catch(() => {})
    notify(`Đặt đơn ${order.code} thành công!`)
    navigate(`/don-hang/${order.id}`)
  }

  return (
    <>
      <PageHead eyebrow="Đặt dịch vụ" title="Đặt đơn giặt ủi" text="Kiểm tra dịch vụ, hẹn giờ và chọn cách thanh toán." />
      <div className="row g-4">
        <div className="col-lg-8">
          <div className="card mb-4"><div className="card-pad">
            <CardTitle step="1" title="Dịch vụ đã chọn"><Link to="/" className="btn btn-soft btn-sm text-nowrap"><i className="bi bi-plus-lg" aria-hidden="true" />Thêm<span className="d-none d-sm-inline">dịch vụ</span></Link></CardTitle>
            {weighed && <p className="note mb-1"><i className="bi bi-info-circle" aria-hidden="true" /><span><strong>Bạn không cần cân đồ trước.</strong> Chọn cỡ túi gần đúng để xem giá tạm tính; tiệm lấy đồ về cân, kiểm tra rồi báo giá chính xác cho bạn trên web trước khi giặt.</span></p>}
            {lines.map((s) => (
              <div className="line-item" key={s.id}>
                <ServiceImage src={s.imageUrl} />
                <div className="flex-grow-1" style={{ minWidth: 150 }}><strong>{s.name}</strong><div className="small text-secondary">{money(s.price)}/{s.unit}</div></div>
                <Quantity service={s} value={cart[s.id]} onChange={(v) => setQty(s.id, v)} />
                <strong className="line-total tnum text-end ms-auto">{s.unit === 'kg' && '≈ '}{money(amount(s))}</strong>
                <button type="button" className="btn btn-ghost btn-icon" aria-label={`Bỏ ${s.name}`} onClick={() => setQty(s.id, null)}><i className="bi bi-trash3" /></button>
                {s.unit === 'kg' && (
                  <div className="bags" role="group" aria-label={`Cỡ túi ước chừng cho ${s.name}`}>
                    {BAGS.map(([kg, name, hint]) => <button type="button" className="bag" key={kg} aria-pressed={Number(cart[s.id]) === kg} onClick={() => setQty(s.id, kg)}><strong>{name} · ~{kg} kg</strong><small>{hint}</small></button>)}
                  </div>
                )}
              </div>
            ))}
          </div></div>

          <div className="card"><div className="card-pad">
            <CardTitle step="2" title="Thu gom & giao trả" />
            {/* Các ô thuộc form "order" ở cột bên phải. */}
            <div className="row g-3">
              <Field className="col-md-6" label="Người liên hệ" icon="person" form="order" required maxLength={100} {...bind('contactName')} />
              <Field className="col-md-6" label="Số điện thoại" icon="telephone" form="order" required type="tel" pattern="0\d{9}" title="10 chữ số, bắt đầu bằng 0" {...bind('phone')} />
              {book?.length > 0 && (
                <div className="col-12">
                  <div className="form-label mb-1">Chọn từ sổ địa chỉ</div>
                  <div className="addr-chips">
                    {book.map((a) => (
                      <button type="button" key={a.id} className="addr-chip" aria-pressed={form.address === a.fullAddress} onClick={() => setForm({ ...form, contactName: a.recipientName, phone: a.phone, address: a.fullAddress })}>
                        <strong>{a.label || a.recipientName}</strong><small>{a.fullAddress}</small>
                      </button>
                    ))}
                  </div>
                </div>
              )}
              <Field className="col-12 mb-0" label="Địa chỉ" icon="geo-alt" form="order" required maxLength={250} {...bind('address')} />
              {!book?.some((a) => a.fullAddress.trim().toLowerCase() === form.address.trim().toLowerCase()) && form.address.trim().length >= 5 && (
                <div className="col-12 form-check ms-1 mt-1">
                  <input id="save-addr" className="form-check-input" type="checkbox" checked={saveAddr} onChange={(e) => setSaveAddr(e.target.checked)} />
                  <label className="form-check-label small" htmlFor="save-addr">Lưu địa chỉ này vào sổ để lần sau chọn nhanh</label>
                </div>
              )}
              <Field className="col-md-6" label="Giờ thu gom" form="order" type="datetime-local" required min={localInput(new Date(openedAt + 3600000))} max="9998-12-31T23:59" {...bind('pickupAt')} value={pickupAt} />
              <Field className="col-md-6" label="Giờ giao trả" form="order" type="datetime-local" required min={earliest} max="9998-12-31T23:59" {...bind('deliveryAt')} value={delivery} />
              <p className="col-12 small text-secondary mb-0"><i className="bi bi-info-circle me-1" aria-hidden="true" />Tiệm nhận/giao từ {shop.openHour}:00 đến {shop.closeHour}:00{shop.closedDates ? ` (nghỉ ngày ${shop.closedDates.split(',').map((d) => d.split('-').reverse().join('/')).join(', ')})` : ''}. Dịch vụ đã chọn cần ít nhất {hours} giờ.</p>
              <Field className="col-12" label="Ghi chú" as="textarea" form="order" rows={2} maxLength={500} placeholder="Vết bẩn cần lưu ý, cách liên hệ..." {...bind('note')} />
            </div>
          </div></div>
        </div>

        <div className="col-lg-4">
          <div className="card sticky-side"><div className="card-pad">
            <CardTitle step="3" title="Thanh toán" />
            <fieldset className="choice-grid mb-2">
              <legend className="visually-hidden">Phương thức thanh toán</legend>
              {METHODS.map(([value, icon, title]) => (
                <label className="choice" key={value}>
                  <span className="icon-tile"><i className={`bi bi-${icon}`} aria-hidden="true" /></span>
                  <strong className="small">{title}</strong>
                  <input type="radio" className="form-check-input" name="method" form="order" checked={form.paymentMethod === value} onChange={() => setForm({ ...form, paymentMethod: value })} />
                </label>
              ))}
            </fieldset>
            <p className="small text-secondary mb-2">{METHODS.find(([v]) => v === form.paymentMethod)?.[3]}</p>

            <div className="mb-3 pt-2 border-top">
              <div className="form-label small mb-1"><i className="bi bi-ticket-perforated me-1 text-primary" aria-hidden="true" />Mã giảm giá</div>
              <div className="d-flex gap-2">
                <input
                  className="form-control form-control-sm"
                  placeholder="Nhập mã (VD: WASHCARE20)"
                  aria-label="Mã giảm giá"
                  maxLength={30}
                  value={voucherInput}
                  onChange={(e) => setVoucherInput(e.target.value.toUpperCase())}
                />
                {appliedVoucher ? (
                  <button type="button" className="btn btn-outline-secondary btn-sm text-nowrap" onClick={() => { setAppliedVoucher(null); setVoucherInput(''); sessionStorage.removeItem('washcare_voucher') }}>Bỏ mã</button>
                ) : (
                  <button type="button" className="btn btn-soft btn-sm text-nowrap" disabled={voucherBusy || !voucherInput.trim()} onClick={() => applyVoucher()}>Áp dụng</button>
                )}
              </div>
              {voucher.warn && <div className="small text-danger mt-1" role="status">{voucher.warn} Mã chưa được tính vào đơn.</div>}
              {activeVouchers?.length > 0 && (
                <div className="voucher-chips mt-2">
                  {activeVouchers.slice(0, 4).map((v) => (
                    <button
                      type="button"
                      key={v.id}
                      className={`voucher-chip ${appliedVoucher?.code === v.code ? 'is-active' : ''}`}
                      title={v.description || v.code}
                      onClick={() => applyVoucher(v.code)}
                    >
                      <strong>{v.code}</strong>
                      {v.description && <span>{v.description}</span>}
                    </button>
                  ))}
                </div>
              )}
            </div>

            <div className="sum-row"><span className="text-secondary">Tiền dịch vụ</span><span className="tnum">{approx}{money(subtotal)}</span></div>
            <div className="sum-row"><span className="text-secondary">Phí giao nhận</span>{shipping ? <span className="tnum">{money(shipping)}</span> : <span className="pill pill-success">Miễn phí</span>}</div>
            {loyaltyDiscount > 0 && (
              <div className="sum-row text-success fw-semibold"><span><i className="bi bi-gift me-1" aria-hidden="true" />Ưu đãi khách thân thiết</span><span className="tnum">-{money(loyaltyDiscount)}</span></div>
            )}
            {voucherDiscount > 0 && (
              <div className="sum-row text-success fw-semibold"><span><i className="bi bi-ticket-perforated me-1" aria-hidden="true" />Mã {appliedVoucher.code}</span><span className="tnum">-{money(voucherDiscount)}</span></div>
            )}
            {loyalty && loyalty.everyOrders > 0 && loyalty.discountAmount > 0 && !loyalty.eligible && (
              <div className="small text-secondary mt-1"><i className="bi bi-award me-1 text-warning" aria-hidden="true" />Khách thân thiết: {loyalty.progress}/{loyalty.everyOrders} đơn hoàn thành (còn {loyalty.remaining} đơn để giảm {money(loyalty.discountAmount)}).</div>
            )}
            {shop.freeShipFrom > 0 && shipping > 0 && (
              <div className="mt-2">
                <div className="small mb-1">Thêm <strong>{money(shop.freeShipFrom - subtotal)}</strong> để được miễn phí giao nhận</div>
                <div className="progress-thin"><span style={{ width: `${(subtotal / shop.freeShipFrom) * 100}%` }} /></div>
              </div>
            )}
            <div className="sum-total mb-2"><strong>{weighed ? 'Tạm tính' : 'Tổng cộng'}</strong><span className="pay-amount tnum">{approx}{money(grandTotal)}</span></div>
            <p className="small text-secondary mb-2">{weighed ? 'Giá chính xác chốt sau khi tiệm cân đồ.' : 'Tiệm đếm lại khi nhận đồ và gửi báo giá.'}</p>
            {/* Trình duyệt kiểm tra các ô trước, rồi mới mở bảng xem lại. */}
            <Form id="order" onSubmit={async () => setReview(true)} submit={<><i className="bi bi-card-checklist" aria-hidden="true" />Xem lại & đặt đơn</>} buttonClass="btn btn-primary btn-lg w-100" />
          </div></div>
        </div>
      </div>

      <div className="checkout-mobile-bar d-lg-none">
        <div className="d-flex align-items-center justify-content-between gap-3">
          <div>
            <small className="text-secondary d-block">{weighed ? 'Tạm tính' : 'Tổng cộng'}</small>
            <strong className="fs-5 tnum">{approx}{money(grandTotal)}</strong>
          </div>
          <button type="submit" form="order" className="btn btn-primary"><i className="bi bi-card-checklist" aria-hidden="true" />Xem lại & đặt đơn</button>
        </div>
      </div>

      {review && (
        <Modal title="Kiểm tra lại thông tin đơn" onClose={() => setReview(false)}>
          <table className="table table-sm align-middle mb-2">
            <tbody>
              {lines.map((s) => (
                <tr key={s.id}><td>{s.name}</td><td className="text-end text-nowrap">{s.unit === 'kg' && '≈ '}{Number(cart[s.id]).toLocaleString('vi-VN')} {s.unit}</td><td className="text-end tnum text-nowrap">{s.unit === 'kg' && '≈ '}{money(amount(s))}</td></tr>
              ))}
              <tr><td colSpan={2} className="text-secondary">Phí giao nhận</td><td className="text-end tnum">{money(shipping)}</td></tr>
              {loyaltyDiscount > 0 && <tr className="text-success"><td colSpan={2}>Ưu đãi khách thân thiết</td><td className="text-end tnum">-{money(loyaltyDiscount)}</td></tr>}
              {voucherDiscount > 0 && <tr className="text-success"><td colSpan={2}>Mã giảm giá ({appliedVoucher.code})</td><td className="text-end tnum">-{money(voucherDiscount)}</td></tr>}
              <tr><th colSpan={2}>{weighed ? 'Tạm tính' : 'Tổng cộng'}</th><th className="text-end tnum">{approx}{money(grandTotal)}</th></tr>
            </tbody>
          </table>
          <dl className="row small mb-3">
            <dt className="col-4">Người liên hệ</dt><dd className="col-8">{form.contactName} · {form.phone}</dd>
            <dt className="col-4">Địa chỉ</dt><dd className="col-8">{form.address}</dd>
            <dt className="col-4">Tiệm đến lấy</dt><dd className="col-8">{dateTime(pickupAt)}</dd>
            <dt className="col-4">Giao trả</dt><dd className="col-8">{dateTime(delivery)}</dd>
            <dt className="col-4">Thanh toán</dt><dd className="col-8">{METHOD[form.paymentMethod]}</dd>
            {form.note && <><dt className="col-4">Ghi chú</dt><dd className="col-8">{form.note}</dd></>}
          </dl>
          <p className="note mb-3"><i className="bi bi-info-circle" aria-hidden="true" /><span>{weighed
            ? 'Tiệm đến lấy đồ, cân và kiểm tra tại tiệm rồi gửi báo giá chính xác. Bạn đồng ý thì tiệm mới giặt; không đồng ý thì tiệm trả lại đồ.'
            : 'Tiệm đến lấy đồ và đếm lại. Nếu số lượng khác, tiệm gửi báo giá để bạn xác nhận trước khi giặt.'} Bạn chưa phải trả tiền lúc này.</span></p>
          <Form onSubmit={submit} submit={<><i className="bi bi-check2-circle" aria-hidden="true" />Xác nhận đặt đơn</>} buttonClass="btn btn-primary btn-lg w-100" />
          <button type="button" className="btn btn-ghost w-100 mt-2" onClick={() => setReview(false)}>Quay lại sửa</button>
        </Modal>
      )}
    </>
  )
}
