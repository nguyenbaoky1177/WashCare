import { useState } from 'react'
import { Link, useLocation, useNavigate, useSearchParams } from 'react-router-dom'
import { api } from '../api.js'
import { useApp } from '../app-context.js'
import { dateTime, ENDED, FLOW, localInput, money, PAYMENT, quantityStep, STATUS } from '../format.js'
import { Avatar, Empty, Field, Form, Loading, Modal, PageHead, PaymentBadge, StatusBadge } from '../ui.jsx'
import { useFetch } from '../useFetch.js'
import { QrScannerModal } from './QrScannerModal.jsx'

function CustomerList({ orders, back }) {
  return (
    <div className="row g-3 g-lg-4">
      {orders.map((o) => (
        <div className="col-md-6 col-xl-4" key={o.id}>
          <Link className={`card order-card${ENDED.includes(o.status) && o.paymentStatus !== 'Paid' ? ' is-void' : ''}`} to={`/don-hang/${o.id}`} state={{ back }}>
            <div className="card-pad d-flex flex-column gap-3 h-100">
              <div className="d-flex justify-content-between align-items-center gap-2">
                <span className="code fs-5">{o.code}</span>
                <span className="d-flex flex-wrap gap-1 justify-content-end">
                  {o.isOverdue && <span className="pill pill-danger">Quá hạn</span>}
                  {o.complaintStatus === 'Open' && <span className="pill pill-danger">Khiếu nại</span>}
                  {o.rating && <span className="pill pill-warning">{o.rating} ★</span>}
                  <StatusBadge value={o.status} />
                </span>
              </div>
              {FLOW.includes(o.status) && <div className="progress-thin" aria-hidden="true"><span style={{ width: `${((FLOW.indexOf(o.status) + 1) / FLOW.length) * 100}%` }} /></div>}
              <div className="fw-semibold flex-grow-1">
                {o.services}
                {o.note && <div className="small text-secondary fw-normal mt-1"><i className="bi bi-chat-left-text me-1" aria-hidden="true" />{o.note}</div>}
              </div>
              <div className="row g-2">
                <div className="col-12 meta"><i className="bi bi-box-arrow-up" aria-hidden="true" /><span><small className="d-inline me-2">Thu gom</small>{dateTime(o.pickupAt)}</span></div>
                <div className="col-12 meta"><i className="bi bi-truck" aria-hidden="true" /><span><small className="d-inline me-2">Giao trả</small>{dateTime(o.deliveryAt)}</span></div>
              </div>
              <div className="d-flex justify-content-between align-items-center gap-2 border-top pt-3">
                <div><div className="price tnum">{money(o.total)}</div><PaymentBadge value={o.paymentStatus} status={o.status} /></div>
                <span className="fw-semibold text-primary">Chi tiết <i className="bi bi-arrow-right d-inline-block go" aria-hidden="true" /></span>
              </div>
            </div>
          </Link>
        </div>
      ))}
    </div>
  )
}

function StaffTable({ orders, back }) {
  return (
    <div className="card overflow-hidden">
      <div className="table-responsive">
        <table className="table table-hover table-stack wide orders-table align-middle mb-0">
          <thead><tr><th>Mã đơn</th><th>Khách hàng</th><th>Dịch vụ</th><th>Lịch hẹn</th><th className="text-end">Tổng tiền</th><th>Trạng thái</th><th><span className="visually-hidden">Thao tác</span></th></tr></thead>
          <tbody>
            {orders.map((o) => (
              <tr key={o.id} className={o.isOverdue || o.complaintStatus === 'Open' ? 'order-row-urgent' : undefined}>
                <td data-label="Mã đơn"><span className="code">{o.code}</span></td>
                <td data-label="Khách"><div className="d-flex align-items-center gap-2"><Avatar name={o.contactName} className="d-none d-xxl-inline-grid" /><div><div className="fw-semibold">{o.contactName}</div><div className="small text-secondary">{o.phone}</div></div></div></td>
                <td data-label="Dịch vụ" className="small" style={{ minWidth: 120, maxWidth: 210 }}>
                  <div>{o.services}</div>
                  {o.note && <div className="text-primary mt-1"><i className="bi bi-chat-left-text me-1" aria-hidden="true" />{o.note}</div>}
                </td>
                <td data-label="Lịch hẹn" className="small text-nowrap tnum"><div><div title="Thu gom"><i className="bi bi-box-arrow-up me-1 text-primary" aria-label="Thu gom" />{dateTime(o.pickupAt)}</div><div title="Giao trả"><i className="bi bi-truck me-1 text-primary" aria-label="Giao trả" />{dateTime(o.deliveryAt)}</div></div></td>
                <td data-label="Tổng tiền" className="text-end fw-bold tnum">{money(o.total)}</td>
                <td data-label="Trạng thái">
                  <div className="d-flex flex-column align-items-end align-items-md-start gap-1">
                    <StatusBadge value={o.status} />
                    <PaymentBadge value={o.paymentStatus} status={o.status} />
                    <div className="d-flex flex-wrap gap-1">
                      {o.isWalkIn && <span className="pill pill-info">Tại quầy</span>}
                      {o.isOverdue && <span className="pill pill-danger">Quá hạn</span>}
                      {o.pickupFailCount > 0 && o.status === 'Pending' && <span className="pill pill-warning">Lấy lỗi ×{o.pickupFailCount}</span>}
                      {o.deliveryFailCount > 0 && <span className="pill pill-warning">Giao lỗi ×{o.deliveryFailCount}</span>}
                      {o.refundAmount > 0 && <span className="pill pill-dark">Hoàn {money(o.refundAmount)}</span>}
                      {o.complaintStatus === 'Open' && <span className="pill pill-danger">Khiếu nại</span>}
                      {o.rating && <span className="pill pill-warning">{o.rating} ★</span>}
                    </div>
                  </div>
                </td>
                <td className="text-end"><Link className="btn btn-sm btn-soft text-nowrap ms-auto" to={`/don-hang/${o.id}`} state={{ back }}>Xử lý<i className="bi bi-arrow-right" aria-hidden="true" /></Link></td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    </div>
  )
}

/** Form tạo đơn trực tiếp tại quầy (Walk-in / POS) cho Nhân viên & Admin. */
function WalkInModal({ onClose, onCreated }) {
  const { data: services, error } = useFetch('/services')
  const { data: walkInVouchers } = useFetch('/vouchers/active?walkIn=true')
  const [f, setF] = useState(() => {
    const d = new Date()
    d.setDate(d.getDate() + 1)
    d.setHours(17, 0, 0, 0)
    return { contactName: '', phone: '', address: '', deliveryAt: localInput(d), note: '', voucherCode: '', paymentMethod: 'Cash', paidNow: false }
  })
  const [picked, setPicked] = useState({})
  const bind = (k) => ({ value: f[k], onChange: (e) => setF({ ...f, [k]: e.target.value }) })
  const toggle = (s) => setPicked((p) => {
    const next = { ...p }
    if (s.id in next) delete next[s.id]
    else next[s.id] = s.unit === 'kg' ? 3 : 1
    return next
  })
  const items = services ? services.filter((s) => s.id in picked) : []
  const subtotal = items.reduce((sum, s) => sum + Math.round(s.price * (Number(picked[s.id]) || 0)), 0)
  const selectedVoucher = (walkInVouchers ?? []).find((v) => v.code === f.voucherCode) ?? null
  let voucherDiscount = 0
  let voucherWarn = ''
  if (selectedVoucher && subtotal > 0) {
    if (selectedVoucher.minOrderSubtotal > 0 && subtotal < selectedVoucher.minOrderSubtotal) {
      voucherWarn = `Cần đơn từ ${money(selectedVoucher.minOrderSubtotal)} để áp dụng ${selectedVoucher.code}.`
    } else if (selectedVoucher.discountType === 'Percent') {
      const raw = Math.round((subtotal * selectedVoucher.value) / 100)
      voucherDiscount = selectedVoucher.maxDiscount > 0 ? Math.min(raw, selectedVoucher.maxDiscount) : raw
    } else {
      voucherDiscount = selectedVoucher.value
    }
    voucherDiscount = Math.min(voucherDiscount, subtotal)
  }
  const total = Math.max(0, subtotal - voucherDiscount)
  const submit = async () => {
    if (items.length === 0) throw new Error('Chọn ít nhất 1 dịch vụ.')
    if (voucherWarn) throw new Error(voucherWarn)
    const order = await api('/orders/walk-in', {
      method: 'POST',
      body: { ...f, items: items.map((s) => ({ serviceId: s.id, quantity: Number(picked[s.id]) })) },
    })
    onCreated(order)
  }
  return (
    <Modal title="Tạo đơn tại quầy (Walk-in)" onClose={onClose}>
      {!services ? <Loading error={error} /> : (
        <Form onSubmit={submit} onCancel={onClose} submit={`Tạo đơn tại quầy (${money(total)})`}>
          <div className="row g-2 mb-3">
            <Field className="col-md-6" label="Tên khách hàng" icon="person" required maxLength={100} {...bind('contactName')} />
            <Field className="col-md-6" label="Số điện thoại" icon="telephone" required pattern="0\d{9}" title="10 chữ số, bắt đầu bằng 0" {...bind('phone')} />
            <Field className="col-md-6" label="Giờ hẹn trả" type="datetime-local" required {...bind('deliveryAt')} />
            <Field className="col-md-6" label="Thanh toán" as="select" {...bind('paymentMethod')}>
              <option value="Cash">Tiền mặt</option>
              <option value="Transfer">Chuyển khoản</option>
            </Field>
            <Field className="col-12" label="Địa chỉ (để trống nếu khách tự tới lấy)" icon="geo-alt" maxLength={250} {...bind('address')} />
            <Field className="col-12" label="Ghi chú vết bẩn / yêu cầu riêng" maxLength={500} {...bind('note')} />
          </div>
          <div className="mb-3">
            <div className="form-label mb-2">Chọn dịch vụ &amp; nhập số lượng/kg đã cân tại quầy (miễn phí giao nhận)</div>
            <div className="d-grid gap-2" style={{ maxHeight: 220, overflowY: 'auto' }}>
              {services.map((s) => {
                const on = s.id in picked
                return (
                  <div key={s.id} className={`d-flex align-items-center justify-content-between gap-2 p-2 rounded-3 border ${on ? 'border-primary bg-primary bg-opacity-10' : ''}`}>
                    <label className="form-check mb-0 flex-grow-1" style={{ cursor: 'pointer' }}>
                      <input type="checkbox" className="form-check-input" checked={on} onChange={() => toggle(s)} />
                      <span className="form-check-label fw-semibold">{s.name} <small className="text-secondary fw-normal">({money(s.price)}/{s.unit})</small></span>
                    </label>
                    {on && (
                      <div className="input-group input-group-sm" style={{ width: 120 }}>
                        <input type="number" className="form-control" required min={quantityStep(s.unit)} max={100} step={quantityStep(s.unit)} value={picked[s.id]} onChange={(e) => setPicked({ ...picked, [s.id]: e.target.value })} />
                        <span className="input-group-text">{s.unit}</span>
                      </div>
                    )}
                  </div>
                )
              })}
            </div>
          </div>
          <div className="mb-3 p-2 rounded-3 bg-light border">
            <label className="form-label small mb-1" htmlFor="walkin-voucher">
              <i className="bi bi-ticket-perforated me-1 text-primary" aria-hidden="true" />
              Mã giảm giá áp dụng tại quầy
            </label>
            {walkInVouchers?.length > 0 ? (
              <select id="walkin-voucher" className="form-select form-select-sm" value={f.voucherCode} onChange={(e) => setF({ ...f, voucherCode: e.target.value })}>
                <option value="">Không áp dụng mã</option>
                {walkInVouchers.map((v) => (
                  <option key={v.id} value={v.code}>
                    {v.code} — {v.description || (v.discountType === 'Percent' ? `Giảm ${v.value}%` : `Giảm ${money(v.value)}`)}
                  </option>
                ))}
              </select>
            ) : (
              <div className="small text-secondary">Hiện chưa có mã giảm giá nào được bật áp dụng tại quầy.</div>
            )}
            {voucherWarn && <div className="small text-danger mt-1">{voucherWarn}</div>}
            {voucherDiscount > 0 && (
              <div className="small text-success fw-semibold mt-1">
                Đã giảm {money(voucherDiscount)} (tạm tính {money(subtotal)} → còn {money(total)})
              </div>
            )}
          </div>
          <label className="form-check mb-3">
            <input type="checkbox" className="form-check-input" checked={f.paidNow} onChange={(e) => setF({ ...f, paidNow: e.target.checked })} />
            <span className="form-check-label">Khách đã thanh toán ngay tại quầy</span>
          </label>
        </Form>
      )}
    </Modal>
  )
}

const NEEDS = [
  ['mine', 'person-check', 'Việc của tôi', 'primary'],
  ['unassigned', 'person-exclamation', 'Chưa có người nhận', 'warning'],
  ['overdue', 'alarm', 'Quá hẹn', 'danger'],
  ['weigh', 'speedometer2', 'Chờ cân / báo giá', 'info'],
  ['quote', 'hourglass-split', 'Chờ khách duyệt giá', 'warning'],
  ['transfer', 'bank', 'Chờ xác nhận chuyển khoản', 'warning'],
  ['complaint', 'chat-left-dots', 'Khiếu nại mở', 'danger'],
]

/** Bảng "việc cần làm": giúp nhân viên / chủ tiệm thấy ngay đơn bị bỏ quên, tự cập nhật theo realtime. */
function Attention({ value, onPick }) {
  const { data } = useFetch('/orders/attention', 60000)
  return (
    <div className="attention mb-3" role="group" aria-label="Việc cần làm">
      {NEEDS.map(([k, icon, label, tone]) => {
        const n = data?.[k] ?? 0
        return (
          <button type="button" key={k} className={`attention-item tone-${tone} ${n > 0 ? `has-${tone}` : ''}`} aria-pressed={value === k} onClick={() => onPick(value === k ? '' : k)}>
            <span className="attention-icon" aria-hidden="true"><i className={`bi bi-${icon}`} /></span>
            <span className="tnum">{data ? n : '…'}</span>
            <small>{label}</small>
          </button>
        )
      })}
    </div>
  )
}

export default function Orders() {
  const { user, notify } = useApp()
  const navigate = useNavigate()
  const location = useLocation()
  const [params, setParams] = useSearchParams()
  const staff = user.role !== 'Customer'
  const filter = {
    status: params.get('status') || '',
    payment: params.get('payment') || '',
    q: params.get('q') || '',
    need: params.get('need') || '',
    page: Math.max(1, Number(params.get('page')) || 1),
  }
  const [walkIn, setWalkIn] = useState(false)
  const [scanOpen, setScanOpen] = useState(false)
  const closeWalkIn = () => setWalkIn(false)
  const closeScan = () => setScanOpen(false)
  const updateParams = (next) => {
    const clean = new URLSearchParams()
    if (next.status) clean.set('status', next.status)
    if (next.payment) clean.set('payment', next.payment)
    if (next.q) clean.set('q', next.q)
    if (next.need) clean.set('need', next.need)
    if (next.page > 1) clean.set('page', String(next.page))
    setParams(clean, { replace: true })
  }
  const query = new URLSearchParams(Object.entries(filter).filter(([, v]) => v)).toString()
  const { data, error, reload } = useFetch(`/orders?${query}`, 60000)
  const change = (patch) => updateParams({ ...filter, page: 1, ...patch })
  const backUrl = location.pathname + location.search
  const all = data ? Object.values(data.counts).reduce((a, b) => a + b, 0) : 0
  const pages = data ? Math.max(1, Math.ceil(data.total / data.pageSize)) : 1
  const filtered = filter.status || filter.payment || filter.q || filter.need

  return (
    <>
      <PageHead eyebrow={staff ? 'Vận hành' : 'Tài khoản'} title={staff ? 'Xử lý đơn hàng' : 'Đơn hàng của tôi'} text={staff ? 'Tiếp nhận, cập nhật tiến độ và xác nhận thanh toán.' : 'Theo dõi tiến độ và thanh toán các đơn bạn đã đặt.'}>
        <button type="button" className="btn btn-outline-primary" onClick={reload}><i className="bi bi-arrow-clockwise" aria-hidden="true" />Làm mới</button>
        {staff && <button type="button" className="btn btn-soft" onClick={() => setScanOpen(true)}><i className="bi bi-qr-code-scan" aria-hidden="true" />Quét QR</button>}
        {staff
          ? <button type="button" className="btn btn-primary" onClick={() => setWalkIn(true)}><i className="bi bi-shop" aria-hidden="true" />Tạo đơn tại quầy</button>
          : <Link className="btn btn-primary" to="/#bang-gia"><i className="bi bi-plus-lg" aria-hidden="true" />Đặt đơn mới</Link>}
      </PageHead>

      {staff && <Attention value={filter.need} onPick={(need) => change({ need, status: '' })} />}

      <div className="row g-2 mb-2 toolbar-filters">
        <div className={staff ? 'col-md-7 col-xl-5' : 'col-md-6 col-xl-5'}>
          <div className="field-wrap">
            <i className="bi bi-search" aria-hidden="true" />
            <input className="form-control" placeholder={staff ? 'Tìm mã đơn (GU00001), tên hoặc SĐT...' : 'Tìm mã đơn (VD: GU00001)...'} aria-label="Tìm đơn" value={filter.q} onChange={(e) => change({ q: e.target.value })} />
          </div>
        </div>
        {staff && (
          <div className="col-md-5 col-xl-4">
            <select className="form-select" aria-label="Lọc thanh toán" value={filter.payment} onChange={(e) => change({ payment: e.target.value })}>
              <option value="">Mọi trạng thái thanh toán</option>
              {Object.entries(PAYMENT).map(([k, [label]]) => <option key={k} value={k}>{label}</option>)}
            </select>
          </div>
        )}
      </div>

      <div className="chip-scroll mb-3" role="group" aria-label="Lọc theo trạng thái">
        {['', ...Object.keys(STATUS)].map((s) => (
          <button type="button" key={s} className="chip" aria-pressed={filter.status === s} onClick={() => change({ status: s })}>
            {s ? STATUS[s][0] : 'Tất cả'}<span className="count">{data ? (s ? data.counts[s] ?? 0 : all) : '…'}</span>
          </button>
        ))}
      </div>

      {!data ? <Loading error={error} /> : (
        <>
          {error && <div className="alert alert-warning py-2">{error}</div>}
          {data.items.length === 0 ? (
            <div className="card">
              <Empty icon="inbox" title="Chưa có đơn nào" text={filtered ? 'Không có đơn khớp bộ lọc hiện tại.' : 'Đơn hàng sẽ xuất hiện tại đây.'}>
                {!staff && !filtered && <Link className="btn btn-primary" to="/">Chọn dịch vụ</Link>}
              </Empty>
            </div>
          ) : staff ? <StaffTable orders={data.items} back={backUrl} /> : <CustomerList orders={data.items} back={backUrl} />}
          {pages > 1 && (
            <nav className="d-flex justify-content-center align-items-center gap-3 mt-4" aria-label="Phân trang">
              <button type="button" className="btn btn-outline-primary btn-sm" disabled={filter.page <= 1} onClick={() => updateParams({ ...filter, page: filter.page - 1 })}><i className="bi bi-chevron-left" aria-hidden="true" />Trước</button>
              <span className="small fw-semibold">Trang {filter.page}/{pages}</span>
              <button type="button" className="btn btn-outline-primary btn-sm" disabled={filter.page >= pages} onClick={() => updateParams({ ...filter, page: filter.page + 1 })}>Sau<i className="bi bi-chevron-right" aria-hidden="true" /></button>
            </nav>
          )}
        </>
      )}
      {walkIn && <WalkInModal onClose={closeWalkIn} onCreated={(o) => { setWalkIn(false); notify(`Đã tạo đơn tại quầy ${o.code}!`); navigate(`/don-hang/${o.id}`) }} />}
      {scanOpen && <QrScannerModal onClose={closeScan} onFound={(id) => { setScanOpen(false); navigate(`/don-hang/${id}`) }} />}
    </>
  )
}
