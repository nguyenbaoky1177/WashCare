import { useCallback, useState } from 'react'
import { Link, useLocation, useSearchParams } from 'react-router-dom'
import { api } from '../api.js'
import { useApp } from '../app-context.js'
import { dateTime, money } from '../format.js'
import { Empty, Field, Form, Loading, Modal, PageHead, PaymentBadge, StatusBadge } from '../ui.jsx'
import { useFetch } from '../useFetch.js'

const PAGE_SIZE = 60

const TABS = [
  { key: 'pickup', title: 'Đi lấy', hint: 'Chờ lấy đồ tại nhà', tone: 'blue', icon: 'box-arrow-up', time: 'pickupAt', match: (o) => o.status === 'Pending', empty: 'Không có đơn chờ lấy.', batchable: true },
  { key: 'weigh', title: 'Cân & báo giá', hint: 'Đã về tiệm chờ cân', tone: 'teal', icon: 'speedometer2', time: 'deliveryAt', match: (o) => o.status === 'Received', empty: 'Không có đồ chờ cân.' },
  { key: 'quoted', title: 'Chờ duyệt giá', hint: 'Đợi khách xác nhận', tone: 'amber', icon: 'receipt', time: 'deliveryAt', match: (o) => o.status === 'Quoted', empty: 'Không có báo giá đang chờ.' },
  { key: 'deliver', title: 'Đi giao', hint: 'Giặt xong & đang giao', tone: 'green', icon: 'truck', time: 'deliveryAt', match: (o) => o.status === 'Done' || o.status === 'Delivering', empty: 'Chưa có đơn cần giao.', batchable: true },
  { key: 'return', title: 'Trả đồ', hint: 'Khách không duyệt giá', tone: 'slate', icon: 'arrow-return-left', time: 'returnAt', match: (o) => o.status === 'Returning', empty: 'Không có đơn cần trả lại.' },
]

const CITY_RE = /^(việt nam|vietnam|(?:tp\.?\s*|thành phố\s+)?(?:hcm|hồ chí minh|ho chi minh|hà nội|ha noi|đà nẵng|da nang|cần thơ|can tho|hải phòng|hai phong))$/i

/** Trích xuất & chuẩn hóa quận/khu vực gom tuyến từ địa chỉ (bỏ hậu tố TP.HCM / Việt Nam nếu có). */
function routeArea(address = '') {
  const parts = address.split(',').map((s) => s.trim()).filter(Boolean)
  if (parts.length === 0) return 'Khác'
  while (parts.length > 1 && CITY_RE.test(parts[parts.length - 1])) parts.pop()
  const raw = parts[parts.length - 1]
  const cleaned = raw.replace(/^(tp\.?|thành phố)\s+/i, '').replace(/^(q\.?)\s*(\d+)/i, 'Quận $2').trim() || raw
  return cleaned
    .toLowerCase()
    .split(/\s+/)
    .map((w) => (w ? w[0].toUpperCase() + w.slice(1) : ''))
    .join(' ')
}

function shortStaffName(name = '') {
  const trimmed = name.trim()
  if (!trimmed) return ''
  if (trimmed.toLowerCase() === 'quản trị viên') return 'Quản trị'
  const words = trimmed.split(/\s+/)
  return words.length <= 2 ? trimmed : words.slice(-2).join(' ')
}

function capacityHint(kg, pieces) {
  const totalLoad = kg + pieces * 0.5
  if (totalLoad <= 8) return '1 túi lớn · xe máy bình thường'
  if (totalLoad <= 20) return '2–3 túi lớn · cần baga / giỏ xe máy'
  return 'Nhiều túi lớn · nên chia chuyến hoặc dùng xe chở hàng'
}

function singleStopMapsUrl(address, origin = '') {
  const dest = encodeURIComponent(address || '')
  const orig = origin.trim() ? `&origin=${encodeURIComponent(origin.trim())}` : ''
  return `https://www.google.com/maps/dir/?api=1${orig}&destination=${dest}&travelmode=driving`
}

function multiStopMapsUrl(orders, origin = '') {
  const addrs = orders.map((o) => o.address).filter(Boolean)
  if (addrs.length === 0) return '#'
  const dest = encodeURIComponent(addrs[addrs.length - 1])
  const waypoints = addrs.slice(0, -1).map(encodeURIComponent).join('|')
  const orig = origin.trim() ? `&origin=${encodeURIComponent(origin.trim())}` : ''
  return `https://www.google.com/maps/dir/?api=1${orig}&destination=${dest}${waypoints ? `&waypoints=${waypoints}` : ''}&travelmode=driving`
}

function Trip({ order, time, busy, ask, me, shopAddress, back, onAssign, selectable, checked, onToggle }) {
  const { id, status, total, paymentStatus } = order
  const move = (to) => api(`/orders/${id}/status`, { method: 'POST', body: { status: to } })
  const paid = paymentStatus === 'Paid'
  let action
  if (status === 'Pending') {
    action = ['bag-check', 'Đã lấy đồ', () => ask({
      order,
      title: 'Xác nhận đã lấy đồ',
      desc: 'Xác nhận bạn đã nhận đủ đồ từ khách và đang mang về tiệm. Khách sẽ nhận được thông báo.',
      confirmLabel: 'Xác nhận đã lấy đồ',
      confirmClass: 'btn-primary',
      message: 'Đã lấy đồ. Mang về tiệm để cân và kiểm tra.',
      work: () => move('Received'),
    })]
  } else if (status === 'Done') {
    action = ['truck', order.redeliver ? 'Đi giao lại' : 'Bắt đầu giao', () => ask({
      order,
      title: order.redeliver ? 'Xác nhận đi giao lại' : 'Xác nhận bắt đầu giao',
      desc: 'Hãy gọi trước cho khách để chắc chắn có người nhận. Khách sẽ nhận thông báo để ý điện thoại.',
      confirmLabel: order.redeliver ? 'Bắt đầu đi giao lại' : 'Bắt đầu đi giao',
      confirmClass: 'btn-primary',
      message: 'Đã báo khách để ý điện thoại.',
      work: () => move('Delivering'),
    })]
  } else if (status === 'Returning') {
    action = ['arrow-return-left', 'Đã trả lại đồ cho khách', () => ask({
      order,
      title: 'Xác nhận đã trả lại đồ',
      desc: 'Xác nhận bạn đã mang trả lại đủ đồ cho khách. Đơn sẽ đóng và không thu tiền.',
      confirmLabel: 'Xác nhận đã trả đồ',
      confirmClass: 'btn-primary',
      message: 'Đã trả đồ, đơn đã đóng.',
      work: () => move('Returned'),
    })]
  } else if (status === 'Delivering' && paid) {
    action = ['check2-circle', 'Đã giao, hoàn thành', () => ask({
      order,
      title: 'Xác nhận đã giao đồ',
      desc: 'Đơn này đã được thanh toán trước. Xác nhận đã bàn giao đủ đồ sạch cho khách để hoàn thành đơn.',
      confirmLabel: 'Đã giao, hoàn thành',
      confirmClass: 'btn-success',
      message: 'Đơn đã hoàn thành.',
      work: () => move('Completed'),
    })]
  } else if (status === 'Delivering' && paymentStatus === 'Unpaid') {
    action = ['cash-coin', 'Đã giao & thu tiền mặt', () => ask({
      order,
      title: 'Xác nhận đã giao & thu tiền mặt',
      desc: 'Xác nhận đã bàn giao đủ đồ sạch và thu đủ tiền mặt từ khách.',
      amount: total,
      confirmLabel: 'Đã giao & thu đủ tiền',
      confirmClass: 'btn-success',
      message: 'Đã thu tiền và hoàn thành đơn.',
      work: () => api(`/orders/${id}/complete-cash`, { method: 'POST', body: { amount: total } }),
    })]
  }
  const timeVal = order[time] || order.deliveryAt
  const timeLabel = time === 'pickupAt' ? 'Hẹn lấy' : time === 'returnAt' ? 'Hẹn trả đồ' : 'Hẹn giao'
  const late = order.isOverdue
  const areaLabel = routeArea(order.address)
  const needsCashCollect = status === 'Delivering' && !paid
  return (
    <div className={`card h-100 trip-card ${checked ? 'is-selected' : late ? 'is-late' : ''}`}>
      <div className="trip-row-grid">
        {/* Cột 1: Mã đơn, trạng thái, lịch hẹn & thông tin khách hàng */}
        <div className="trip-col-main">
          <div className="trip-head">
            <div className="d-flex align-items-center gap-2 min-w-0">
              {selectable && (
                <input type="checkbox" className="form-check-input trip-check mt-0" aria-label={`Chọn gom đơn ${order.code}`} checked={checked} onChange={onToggle} />
              )}
              <Link className="code trip-code text-decoration-none" to={`/don-hang/${id}`} state={{ back }}>{order.code}</Link>
            </div>
            <div className="d-flex flex-wrap gap-1">
              {order.pickupFailCount > 0 && status === 'Pending' && <span className="pill pill-warning">Lấy lại ×{order.pickupFailCount}</span>}
              {order.redeliver && <span className="pill pill-danger">Giao lại{order.deliveryFailCount > 0 ? ` ×${order.deliveryFailCount}` : ''}</span>}
              {late && <span className="pill pill-danger">Quá hạn</span>}
              <StatusBadge value={status} />
            </div>
          </div>

          <div className="trip-meta-strip">
            <span className={`trip-time-pill ${late ? 'is-late' : ''}`}>
              <i className={`bi bi-${late ? 'exclamation-triangle-fill' : 'clock-fill'}`} aria-hidden="true" />
              <span>{timeLabel}: <strong>{dateTime(timeVal)}</strong>{late && ' · Quá giờ'}</span>
            </span>
            <span className="trip-area-tag" title={`Khu vực: ${areaLabel}`}>
              <i className="bi bi-signpost-2-fill" aria-hidden="true" />{areaLabel}
            </span>
          </div>

          <div className="trip-customer">
            <div className="trip-row">
              <i className="bi bi-person-fill trip-row-icon" aria-hidden="true" />
              <div className="min-w-0">
                <strong className="text-dark">{order.contactName}</strong>
                <span className="text-secondary mx-1">·</span>
                <a className="fw-semibold text-decoration-none tnum" href={`tel:${order.phone}`}>{order.phone}</a>
              </div>
            </div>
            <div className="trip-row">
              <i className="bi bi-geo-alt-fill trip-row-icon text-primary" aria-hidden="true" />
              <div className="trip-address">{order.address}</div>
            </div>
          </div>
        </div>

        {/* Cột 2: Dịch vụ, khối lượng ước tính & ghi chú khách */}
        <div className="trip-col-cargo">
          <div className="trip-col-label">Dịch vụ &amp; đồ giặt</div>
          <div className="trip-services">{order.services}</div>
          {(order.estimatedKg > 0 || order.estimatedPieces > 0) && (
            <div className="trip-metrics">
              {order.estimatedKg > 0 && (
                <span className="trip-metric">
                  <i className="bi bi-box-seam" aria-hidden="true" />~{order.estimatedKg} kg
                </span>
              )}
              {order.estimatedPieces > 0 && (
                <span className="trip-metric">
                  <i className="bi bi-tags" aria-hidden="true" />{order.estimatedPieces} món
                </span>
              )}
            </div>
          )}
          {order.note && (
            <div className="trip-note">
              <i className="bi bi-chat-left-text-fill" aria-hidden="true" />
              <div><strong>Ghi chú khách:</strong> {order.note}</div>
            </div>
          )}
        </div>

        {/* Cột 3: Tiền thanh toán & các nút thao tác */}
        <div className="trip-col-actions">
          <div className={`trip-pay ${needsCashCollect ? 'is-cod' : ''}`}>
            <div className="d-flex flex-column min-w-0">
              <span className="trip-pay-label">
                {needsCashCollect ? 'Cần thu tiền mặt' : order.needsWeighing ? 'Tạm tính' : 'Tổng đơn'}
              </span>
              <strong className="price tnum trip-pay-val">{order.needsWeighing && '≈ '}{money(total)}</strong>
            </div>
            <PaymentBadge value={paymentStatus} />
          </div>

          {action
            ? <button type="button" className="btn btn-primary w-100" disabled={busy} onClick={action[2]}><i className={`bi bi-${action[0]}`} aria-hidden="true" />{action[1]}</button>
            : <Link className="btn btn-soft w-100" to={`/don-hang/${id}`} state={{ back }}>{{ Received: 'Cân/đếm & gửi báo giá', Quoted: 'Gọi khách rồi ghi nhận', Delivering: 'Giao không được / xác nhận tiền' }[status] ?? 'Mở đơn'}<i className="bi bi-arrow-right" aria-hidden="true" /></Link>}

          <div className="trip-util-row">
            <a className="btn btn-outline-primary btn-sm flex-fill" href={`tel:${order.phone}`}><i className="bi bi-telephone" aria-hidden="true" />Gọi</a>
            <a className="btn btn-outline-primary btn-sm flex-fill" target="_blank" rel="noreferrer" href={singleStopMapsUrl(order.address, shopAddress)}><i className="bi bi-geo-alt" aria-hidden="true" />Chỉ đường</a>
            {order.assignedStaffId === me.id ? (
              <button type="button" className="btn btn-soft btn-sm" disabled={busy} title="Bỏ nhận chuyến" onClick={() => onAssign(order.id, true)}><i className="bi bi-person-check-fill" aria-hidden="true" />Của tôi</button>
            ) : order.assignedStaffId ? (
              <span className="btn btn-ghost btn-sm disabled text-nowrap" title={`Đang phụ trách: ${order.assignedStaffName}`}><i className="bi bi-person-fill" aria-hidden="true" />{shortStaffName(order.assignedStaffName)}</span>
            ) : (
              <button type="button" className="btn btn-outline-secondary btn-sm" disabled={busy} onClick={() => onAssign(order.id, false)}><i className="bi bi-person-plus" aria-hidden="true" />Nhận</button>
            )}
          </div>

          {status === 'Pending' && <Link className="btn trip-fail-btn btn-sm w-100" to={`/don-hang/${id}`} state={{ back }}><i className="bi bi-house-x" aria-hidden="true" />Chưa lấy được / Hẹn lại</Link>}
          {status === 'Delivering' && action && <Link className="btn trip-fail-btn btn-sm w-100" to={`/don-hang/${id}`} state={{ back }}><i className="bi bi-house-x" aria-hidden="true" />Không giao được</Link>}
          {status === 'Returning' && <Link className="btn trip-fail-btn btn-sm w-100" to={`/don-hang/${id}`} state={{ back }}><i className="bi bi-house-x" aria-hidden="true" />Chưa trả được / Hẹn lại</Link>}
        </div>
      </div>
    </div>
  )
}

/** Hết ca: xem việc đang giữ, tiền mặt cần nộp, trả các chuyến chưa đi về hàng chờ cho ca sau. */
function Handover({ onClose, onDone }) {
  const { data, error } = useFetch('/shift')
  const [note, setNote] = useState('')
  return (
    <Modal title="Bàn giao ca" onClose={onClose}>
      {!data ? <Loading error={error} /> : (
        <Form onCancel={onClose} submit={`Trả ${data.releasable} chuyến về hàng chờ`} onSubmit={async () => {
          const r = await api('/shift/handover', { method: 'POST', body: { note } })
          onDone(`Đã bàn giao ${r.released} chuyến. Quản lý đã được báo.`)
        }}>
          <dl className="row small mb-3">
            <dt className="col-7 fw-normal text-secondary">Tiền mặt thu hôm nay (cần nộp)</dt><dd className="col-5 text-end fw-bold tnum">{money(data.cashToHandIn)}</dd>
            <dt className="col-7 fw-normal text-secondary">Chuyến chưa đi (sẽ trả về hàng chờ)</dt><dd className="col-5 text-end fw-bold">{data.releasable}</dd>
            <dt className="col-7 fw-normal text-secondary">Đơn đang trên đường giao/trả</dt><dd className="col-5 text-end fw-bold">{data.onTheRoad}</dd>
          </dl>
          {data.onTheRoad > 0 && <div className="alert alert-warning py-2 small">Đơn đang giao/trả không bàn giao được: hãy hoàn tất hoặc báo giao thất bại trước.</div>}
          {data.open.length > 0 && (
            <ul className="list-unstyled small mb-3">
              {data.open.map((o) => <li key={o.id} className="d-flex justify-content-between gap-2 py-1 border-bottom"><span><Link to={`/don-hang/${o.id}`}>{o.code}</Link> · {o.contactName}</span><StatusBadge value={o.status} /></li>)}
            </ul>
          )}
          <Field label="Ghi chú cho ca sau (không bắt buộc)" as="textarea" rows={2} maxLength={300} value={note} onChange={(e) => setNote(e.target.value)} />
        </Form>
      )}
    </Modal>
  )
}

export default function Trips() {
  const { user: me, notify } = useApp()
  const location = useLocation()
  const [params, setParams] = useSearchParams()
  const { data, error, reload } = useFetch('/orders/trips', 60000)
  const { data: shop } = useFetch('/settings')
  const shopAddress = shop?.shopAddress || ''
  const rawTab = params.get('tab') || 'pickup'
  const tab = TABS.some((t) => t.key === rawTab) ? rawTab : 'pickup'
  const q = params.get('q') || ''
  const area = params.get('area') || ''
  const onlyLate = params.get('late') === '1'
  const onlyMine = params.get('mine') === '1'
  // Giờ cao điểm có hàng nghìn đơn mở: chỉ dựng 60 thẻ đầu (sớm nhất), lọc/tìm/gom vẫn chạy trên toàn bộ.
  const [more, setMore] = useState({ key: '', count: PAGE_SIZE })
  const [selected, setSelected] = useState([])
  const [busy, setBusy] = useState(false)
  const [pending, setPending] = useState(null)
  const close = useCallback(() => !busy && setPending(null), [busy])
  const [handover, setHandover] = useState(false)

  const patchParams = (patch) => {
    const next = { tab, q, area, onlyLate, onlyMine, ...patch }
    const clean = new URLSearchParams()
    if (next.tab && next.tab !== 'pickup') clean.set('tab', next.tab)
    if (next.q) clean.set('q', next.q)
    if (next.area) clean.set('area', next.area)
    if (next.onlyLate) clean.set('late', '1')
    if (next.onlyMine) clean.set('mine', '1')
    setParams(clean, { replace: true })
  }

  const setQ = (val) => patchParams({ q: val })
  const setArea = (val) => patchParams({ area: val })
  const setOnlyLate = (val) => patchParams({ onlyLate: val })
  const setOnlyMine = (val) => patchParams({ onlyMine: val })
  const switchTab = (next) => { patchParams({ tab: next, area: '' }); setSelected([]) }
  const clearFilters = () => patchParams({ q: '', area: '', onlyLate: false, onlyMine: false })
  const backUrl = location.pathname + location.search
  const toggleSelect = (id) => setSelected((s) => (s.includes(id) ? s.filter((x) => x !== id) : [...s, id]))
  const onAssign = async (id, unassign) => {
    setBusy(true)
    try {
      await api(`/orders/${id}/assign?unassign=${unassign}`, { method: 'POST' })
      notify(unassign ? 'Đã bỏ nhận phụ trách chuyến.' : 'Đã nhận phụ trách chuyến.')
      reload()
    } catch (e) {
      notify(e.message, 'danger')
    } finally {
      setBusy(false)
    }
  }

  const confirm = async () => {
    if (!pending) return
    setBusy(true)
    try {
      await pending.work()
      notify(pending.message)
      setPending(null)
      setSelected([])
    } catch (e) {
      notify(e.message, 'danger')
    } finally {
      reload()
      setBusy(false)
    }
  }

  const activeTab = TABS.find((t) => t.key === tab) ?? TABS[0]
  const tabOrders = data ? data.filter(activeTab.match) : []
  const lateInTab = tabOrders.filter((o) => o.isOverdue).length
  const areas = [...new Set(tabOrders.map((o) => routeArea(o.address)))]
  const needle = q.trim().toLowerCase()
  const hasFilter = Boolean(needle || area || onlyLate || onlyMine)
  const filtered = tabOrders
    .filter((o) => (!area || routeArea(o.address) === area)
      && (!onlyLate || o.isOverdue)
      && (!onlyMine || o.assignedStaffId === me.id)
      && (!needle || o.code.toLowerCase().includes(needle) || o.contactName.toLowerCase().includes(needle)
        || o.phone.includes(needle) || o.address.toLowerCase().includes(needle)))
    // Giờ hẹn sớm nhất lên trước; cùng khung giờ thì đơn mới đặt lên trước để không bị chìm cuối khung.
    .sort((a, b) => (a[activeTab.time] || a.deliveryAt).localeCompare(b[activeTab.time] || b.deliveryAt) || b.id - a.id)

  // Đổi tab/bộ lọc thì quay về 60 thẻ đầu.
  const filterKey = [tab, area, onlyLate, onlyMine, needle].join('|')
  const shown = more.key === filterKey ? more.count : PAGE_SIZE

  const canBatch = (o) => (tab === 'pickup' ? o.status === 'Pending' : o.status === 'Done' || o.status === 'Delivering')
  // Chỉ gom các thẻ đang hiện: không xác nhận hàng loạt những đơn nhân viên chưa nhìn thấy.
  const eligibleBatch = filtered.slice(0, shown).filter(canBatch)
  // Đơn đã chọn vẫn nằm trong chuyến khi nhân viên đổi ô tìm kiếm/khu vực để chọn thêm đơn khác.
  const batchList = tabOrders.filter((o) => canBatch(o) && selected.includes(o.id))
  const batchActionable = batchList.filter((o) => (tab === 'pickup' ? o.status === 'Pending' : o.status === 'Done'))
  const batchKg = Math.round(batchList.reduce((s, o) => s + (o.estimatedKg || 0), 0) * 10) / 10
  const batchPieces = batchList.reduce((s, o) => s + (o.estimatedPieces || 0), 0)

  const openBatchConfirm = () => {
    const isPickup = tab === 'pickup'
    setPending({
      batch: batchActionable,
      title: isPickup ? `Xác nhận đã lấy ${batchActionable.length} đơn cùng tuyến` : `Xác nhận bắt đầu giao ${batchActionable.length} đơn cùng tuyến`,
      desc: isPickup
        ? `Xác nhận đã gom đủ ${batchActionable.length} đơn (~${batchKg} kg, ${batchPieces} món) mang về tiệm.`
        : `Xác nhận bắt đầu chuyến giao ${batchActionable.length} đơn. Tất cả khách sẽ nhận thông báo để ý điện thoại.`,
      confirmLabel: isPickup ? `Đã lấy tất cả (${batchActionable.length} đơn)` : `Bắt đầu giao (${batchActionable.length} đơn)`,
      confirmClass: 'btn-primary',
      message: isPickup ? `Đã xác nhận lấy ${batchActionable.length} đơn.` : `Đã bắt đầu giao ${batchActionable.length} đơn.`,
      work: () => api('/orders/batch-status', {
        method: 'POST',
        body: { orderIds: batchActionable.map((o) => o.id), status: isPickup ? 'Received' : 'Delivering' },
      }),
    })
  }

  return (
    <>
      <PageHead eyebrow="Vận hành" title="Giao nhận & gom tuyến" text="Tách riêng từng luồng xử lý, hỗ trợ tìm nhanh và gom nhiều đơn cùng tuyến đường.">
        <button type="button" className="btn btn-outline-primary" onClick={reload}><i className="bi bi-arrow-clockwise" aria-hidden="true" />Làm mới</button>
        <button type="button" className="btn btn-outline-secondary" onClick={() => setHandover(true)}><i className="bi bi-arrow-left-right" aria-hidden="true" />Bàn giao ca</button>
      </PageHead>
      {handover && <Handover onClose={() => setHandover(false)} onDone={(msg) => { setHandover(false); notify(msg); reload() }} />}

      {!data ? <Loading error={error} /> : (
        <>
          {error && <div className="alert alert-warning py-2">{error}</div>}

          <div className="trip-tabs mb-3" role="tablist" aria-label="Luồng giao nhận">
            {TABS.map((t) => {
              const items = data.filter(t.match)
              const count = items.length
              const overdue = items.filter((o) => o.isOverdue).length
              const active = tab === t.key
              return (
                <button
                  type="button"
                  role="tab"
                  aria-selected={active}
                  aria-pressed={active}
                  key={t.key}
                  className={`trip-tab tone-${t.tone}`}
                  onClick={() => switchTab(t.key)}
                >
                  <div className="trip-tab-top">
                    <span className="trip-tab-icon"><i className={`bi bi-${t.icon}`} aria-hidden="true" /></span>
                    <span className="trip-tab-count tnum">{count}</span>
                  </div>
                  <div className="trip-tab-title">{t.title}</div>
                  <div className="trip-tab-sub">
                    {overdue > 0
                      ? <span className="trip-tab-late"><i className="bi bi-exclamation-circle-fill me-1" aria-hidden="true" />{overdue} quá hạn</span>
                      : <span>{t.hint}</span>}
                  </div>
                </button>
              )
            })}
          </div>

          <div className="trip-toolbar mb-3">
            <div className="row g-2 align-items-center toolbar-filters">
              <div className="col-md-4 col-xl-4">
                <div className="field-wrap">
                  <i className="bi bi-search" aria-hidden="true" />
                  <input className="form-control" placeholder="Tìm mã đơn, tên khách, SĐT, địa chỉ..." aria-label="Tìm đơn giao nhận" value={q} onChange={(e) => setQ(e.target.value)} />
                  {q && (
                    <button type="button" aria-label="Xóa từ khóa" onClick={() => setQ('')}>
                      <i className="bi bi-x-lg" aria-hidden="true" />
                    </button>
                  )}
                </div>
              </div>
              <div className="col-md-3 col-xl-3">
                <select className="form-select" aria-label="Lọc theo khu vực" value={area} onChange={(e) => setArea(e.target.value)}>
                  <option value="">Mọi khu vực ({tabOrders.length})</option>
                  {areas.map((a) => <option key={a} value={a}>{a} ({tabOrders.filter((o) => routeArea(o.address) === a).length})</option>)}
                </select>
              </div>
              <div className="col-md-5 col-xl-5 d-flex flex-wrap gap-2 justify-content-md-end">
                <button type="button" className={`btn btn-sm ${onlyMine ? 'btn-primary' : 'btn-outline-secondary'}`} aria-pressed={onlyMine} onClick={() => setOnlyMine(!onlyMine)}>
                  <i className="bi bi-person-check" aria-hidden="true" />Của tôi
                </button>
                <button type="button" className={`btn btn-sm ${onlyLate ? 'btn-danger' : lateInTab > 0 ? 'btn-outline-danger' : 'btn-outline-secondary'}`} aria-pressed={onlyLate} onClick={() => setOnlyLate(!onlyLate)}>
                  <i className="bi bi-exclamation-circle" aria-hidden="true" />Quá hạn{lateInTab > 0 && ` (${lateInTab})`}
                </button>
                {activeTab.batchable && eligibleBatch.length > 0 && (
                  <button type="button" className={`btn btn-sm ${batchList.length > 0 ? 'btn-primary' : 'btn-soft'}`} onClick={() => {
                    const eligibleIds = eligibleBatch.map((o) => o.id)
                    setSelected(batchList.length > 0 ? [] : eligibleIds)
                  }}>
                    <i className="bi bi-check2-square" aria-hidden="true" />{batchList.length > 0 ? 'Bỏ chọn' : 'Gom tuyến'}
                  </button>
                )}
              </div>
            </div>
            {(hasFilter || tabOrders.length > 0) && (
              <div className="trip-toolbar-meta">
                <span>
                  Luồng <strong>{activeTab.title}</strong>: đang hiện <strong className="tnum">{Math.min(shown, filtered.length)}</strong> / <strong className="tnum">{filtered.length}</strong> đơn
                  {hasFilter && filtered.length !== tabOrders.length && <> (tổng {tabOrders.length})</>}
                </span>
                {hasFilter && (
                  <button type="button" className="btn btn-link btn-sm p-0 text-decoration-none fw-semibold" onClick={clearFilters}>
                    <i className="bi bi-x-circle me-1" aria-hidden="true" />Xóa bộ lọc
                  </button>
                )}
              </div>
            )}
          </div>

          {activeTab.batchable && batchList.length > 0 && (
            <div className="trip-batch-bar mb-3">
              <div className="d-flex align-items-start gap-3">
                <span className="trip-batch-icon"><i className="bi bi-signpost-split-fill" aria-hidden="true" /></span>
                <div>
                  <strong className="d-block text-dark">Chuyến gom tuyến: {batchList.length} đơn</strong>
                  <div className="trip-batch-pills mt-1">
                    <span className="trip-batch-pill"><i className="bi bi-box-seam" aria-hidden="true" />~{batchKg} kg</span>
                    {batchPieces > 0 && <span className="trip-batch-pill"><i className="bi bi-tags" aria-hidden="true" />{batchPieces} món</span>}
                    <span className="trip-batch-pill"><i className="bi bi-scooter" aria-hidden="true" />{capacityHint(batchKg, batchPieces)}</span>
                  </div>
                </div>
              </div>
              <div className="d-flex flex-wrap gap-2">
                <a className="btn btn-outline-primary btn-sm bg-white" target="_blank" rel="noreferrer" href={multiStopMapsUrl(batchList, shopAddress)}>
                  <i className="bi bi-map" aria-hidden="true" />Chỉ đường cả tuyến ({batchList.length} điểm)
                </a>
                {batchActionable.length > 0 && (
                  <button type="button" className="btn btn-primary btn-sm" disabled={busy} onClick={openBatchConfirm}>
                    <i className="bi bi-check2-all" aria-hidden="true" />{tab === 'pickup' ? `Đã lấy tất cả (${batchActionable.length})` : `Bắt đầu giao (${batchActionable.length})`}
                  </button>
                )}
              </div>
            </div>
          )}

          {filtered.length === 0 ? (
            <div className="card"><Empty icon={activeTab.icon} title={hasFilter ? 'Không tìm thấy đơn phù hợp' : activeTab.empty} /></div>
          ) : (
            <div className="trip-list">
              {filtered.slice(0, shown).map((o) => {
                const canSelect = activeTab.batchable && (tab === 'pickup' ? o.status === 'Pending' : o.status === 'Done' || o.status === 'Delivering')
                return (
                  <Trip key={o.id} order={o} time={activeTab.time} busy={busy} ask={setPending} me={me} shopAddress={shopAddress} back={backUrl} onAssign={onAssign} selectable={canSelect} checked={selected.includes(o.id)} onToggle={() => toggleSelect(o.id)} />
                )
              })}
              {filtered.length > shown && (
                <div className="text-center pt-2">
                  <button type="button" className="btn btn-soft" onClick={() => setMore({ key: filterKey, count: shown + PAGE_SIZE })}>
                    Xem thêm {Math.min(PAGE_SIZE, filtered.length - shown)} chuyến (còn {filtered.length - shown})
                  </button>
                </div>
              )}
            </div>
          )}
        </>
      )}

      {pending && (
        <Modal title={pending.title} onClose={close}>
          <p className="text-secondary mb-3">{pending.desc}</p>
          {pending.batch ? (
            <div className="rounded-3 bg-light p-3 mb-3 small d-grid gap-1">
              {pending.batch.map((o) => (
                <div key={o.id} className="d-flex justify-content-between gap-2">
                  <span><strong className="code">{o.code}</strong> · {o.contactName} ({o.address})</span>
                  <span className="text-nowrap text-secondary">{o.estimatedKg > 0 ? `~${o.estimatedKg}kg` : `${o.estimatedPieces} món`}</span>
                </div>
              ))}
            </div>
          ) : (
            <div className="rounded-3 bg-light p-3 mb-3 small">
              <div className="d-flex justify-content-between align-items-center gap-2 mb-1">
                <strong className="code fs-6">{pending.order.code}</strong>
                <StatusBadge value={pending.order.status} />
              </div>
              <div><strong>{pending.order.contactName}</strong> · <a href={`tel:${pending.order.phone}`}>{pending.order.phone}</a></div>
              <div className="text-secondary">{pending.order.address}</div>
              <div className="text-secondary mt-1">{pending.order.services}</div>
              {pending.amount != null && (
                <div className="border-top mt-2 pt-2 d-flex justify-content-between align-items-baseline">
                  <span>Tiền mặt cần thu</span>
                  <strong className="pay-amount tnum fs-4">{money(pending.amount)}</strong>
                </div>
              )}
            </div>
          )}
          <div className="d-flex justify-content-end gap-2">
            <button type="button" className="btn btn-ghost" disabled={busy} onClick={close}>Hủy</button>
            <button type="button" className={`btn ${pending.confirmClass}`} disabled={busy} onClick={confirm}>
              {busy ? <><span className="spinner-border spinner-border-sm" aria-hidden="true" />Đang xử lý...</> : pending.confirmLabel}
            </button>
          </div>
        </Modal>
      )}
    </>
  )
}
