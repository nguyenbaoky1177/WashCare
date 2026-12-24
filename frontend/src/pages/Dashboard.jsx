import { useState } from 'react'
import { Link } from 'react-router-dom'
import { localInput, money, STATUS } from '../format.js'
import { CardTitle, Loading, PageHead, StatusBadge } from '../ui.jsx'
import { useFetch } from '../useFetch.js'

const day = (offset) => { const d = new Date(); d.setDate(d.getDate() - offset); return localInput(d).slice(0, 10) }
const shortDate = (s) => s.split('-').reverse().slice(0, 2).join('/')
const RANGES = [['Hôm nay', 0], ['7 ngày', 6], ['30 ngày', 29], ['90 ngày', 89]]

const timeOf = (s) => new Date(s).toLocaleTimeString('vi-VN', { hour: '2-digit', minute: '2-digit' })

/** Đối soát cuối ngày: ai đã thu bao nhiêu tiền mặt/chuyển khoản, hoàn tiền trong ngày. */
function Cashbook() {
  const [date, setDate] = useState(day(0))
  const { data, error } = useFetch(`/admin/cashbook?date=${date}`)
  return (
    <div className="card mb-4"><div className="card-pad">
      <CardTitle icon="wallet2" title="Đối soát tiền trong ngày">
        <input type="date" className="form-control form-control-sm w-auto" aria-label="Ngày đối soát" value={date} max={day(0)} onChange={(e) => e.target.value && setDate(e.target.value)} />
      </CardTitle>
      {error && <div className="alert alert-danger mb-0">{error}</div>}
      {!data ? (!error && <Loading />) : (
        <>
          <div className="row g-2 mb-3">
            {[['Tiền mặt đã thu', data.cash], ['Chuyển khoản', data.transfer], ['Hoàn tiền', data.refund]].map(([label, v]) => (
              <div className="col-4" key={label}><div className="text-secondary small">{label}</div><div className="fw-bold tnum">{money(v)}</div></div>
            ))}
          </div>
          {data.byCollector.length === 0 ? <p className="text-secondary mb-0">Chưa có khoản thu nào trong ngày này.</p> : (
            <div className="table-responsive">
              <table className="table table-sm align-middle mb-0">
                <thead><tr><th>Người thu</th><th className="text-end">Số đơn</th><th className="text-end">Tiền mặt cần nộp</th><th className="text-end">Chuyển khoản</th></tr></thead>
                <tbody>
                  {data.byCollector.map((c) => (
                    <tr key={c.name}><td>{c.name}</td><td className="text-end tnum">{c.orders}</td><td className="text-end tnum fw-semibold">{money(c.cash)}</td><td className="text-end tnum">{money(c.transfer)}</td></tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}
          {data.payments.length > 0 && (
            <details className="mt-3">
              <summary className="small fw-semibold">Chi tiết {data.payments.length} khoản thu{data.refunds.length > 0 ? ` · ${data.refunds.length} khoản hoàn` : ''}</summary>
              <ul className="list-unstyled small mt-2 mb-0">
                {data.payments.map((p) => <li key={p.id} className="d-flex justify-content-between gap-2 py-1 border-bottom"><span>{timeOf(p.paidAt)} · <Link to={`/don-hang/${p.id}`}>{p.code}</Link> · {p.paymentMethod === 'Cash' ? 'Tiền mặt' : 'Chuyển khoản'} · {p.paidByName || 'Chưa rõ'}</span><strong className="tnum">{money(p.total)}</strong></li>)}
                {data.refunds.map((r) => <li key={`r${r.id}`} className="d-flex justify-content-between gap-2 py-1 border-bottom text-danger"><span>{timeOf(r.refundedAt)} · Hoàn {r.code} · {r.refundNote}</span><strong className="tnum">-{money(r.refundAmount)}</strong></li>)}
              </ul>
            </details>
          )}
        </>
      )}
    </div></div>
  )
}

const Bar = ({ share }) => <div className="progress-thin" aria-hidden="true"><span style={{ width: `${share * 100}%` }} /></div>

export default function Dashboard() {
  const [range, setRange] = useState({ from: day(29), to: day(0) })
  const { data, error } = useFetch(`/admin/stats?from=${range.from}&to=${range.to}`)
  const peak = data ? Math.max(0, ...data.byDay.map((d) => d.revenue)) : 0
  const topService = data ? Math.max(1, ...data.byService.map((s) => s.revenue)) : 1
  const topStatus = data ? Math.max(1, ...Object.values(data.byStatus)) : 1

  const exportCsv = () => {
    if (!data) return
    const rows = [
      ['BÁO CÁO DOANH THU & VẬN HÀNH WASHCARE'],
      ['Từ ngày', data.from, 'Đến ngày', data.to],
      ['Doanh thu thực (đ)', data.revenue, 'Hoàn tiền (đ)', data.refundTotal ?? 0],
      ['Đơn đã thu tiền', data.paidOrders, 'Đơn mới', data.newOrders],
      ['Tổng giảm Voucher (đ)', data.promotions?.voucherDiscountTotal ?? 0, 'Ưu đãi thân thiết (đ)', data.promotions?.loyaltyDiscountTotal ?? 0],
      [],
      ['DOANH THU THEO NGÀY'],
      ['Ngày', 'Doanh thu (đ)', 'Số đơn đã thu'],
      ...data.byDay.map((d) => [d.date, d.revenue, d.orders]),
      [],
      ['DOANH THU THEO DỊCH VỤ'],
      ['Dịch vụ', 'Số lượng', 'Đơn vị', 'Doanh thu (đ)'],
      ...data.byService.map((s) => [s.name, s.quantity, s.unit, s.revenue]),
    ]
    const csv = '\uFEFF' + rows.map((r) => r.map((c) => `"${String(c ?? '').replaceAll('"', '""')}"`).join(',')).join('\r\n')
    const url = URL.createObjectURL(new Blob([csv], { type: 'text/csv;charset=utf-8' }))
    Object.assign(document.createElement('a'), { href: url, download: `bao-cao-washcare-${data.from}-${data.to}.csv` }).click()
    URL.revokeObjectURL(url)
  }

  return (
    <>
      <PageHead eyebrow="Quản trị" title="Thống kê doanh thu" text="Tổng quan hoạt động của tiệm trong khoảng thời gian đã chọn.">
        <div className="range-grid" role="group" aria-label="Khoảng thời gian">
          {RANGES.map(([text, n]) => <button type="button" key={n} className="chip" aria-pressed={range.from === day(n) && range.to === day(0)} onClick={() => setRange({ from: day(n), to: day(0) })}>{text}</button>)}
        </div>
        <input type="date" className="form-control form-control-sm w-auto" aria-label="Từ ngày" value={range.from} max={range.to} onChange={(e) => e.target.value && setRange({ ...range, from: e.target.value })} />
        <input type="date" className="form-control form-control-sm w-auto" aria-label="Đến ngày" value={range.to} min={range.from} onChange={(e) => e.target.value && setRange({ ...range, to: e.target.value })} />
        {data && <button type="button" className="btn btn-outline-primary btn-sm" onClick={exportCsv}><i className="bi bi-file-earmark-spreadsheet" aria-hidden="true" />Xuất Excel (CSV)</button>}
      </PageHead>
      {error && <div className="alert alert-danger">{error}</div>}
      {!data ? (!error && <Loading />) : (
        <>
          <div className="row g-3 mb-4">
            {[['Doanh thu', money(data.revenue), 'cash-stack'], ['Đơn đã thu tiền', data.paidOrders, 'check2-circle'], ['Đơn mới', data.newOrders, 'receipt'], ['Khách mới', data.newCustomers, 'person-plus']].map(([label, value, icon], i) => (
              <div className="col-6 col-xl-3" key={label}>
                <div className={`card kpi ${i === 0 ? 'hero-kpi' : ''}`}><div className="card-pad">
                  <span className="icon-tile mb-3"><i className={`bi bi-${icon}`} aria-hidden="true" /></span>
                  <div className="text-secondary small fw-semibold">{label}</div>
                  <div className="value tnum">{value}</div>
                </div></div>
              </div>
            ))}
          </div>

          <Cashbook />

          <div className="card mb-4"><div className="card-pad">
            <CardTitle icon="bar-chart-line" title="Doanh thu theo ngày"><span className="small text-secondary d-none d-sm-inline">Rê chuột vào cột để xem chi tiết</span></CardTitle>
            <div className="plot">
              <div className="y-axis tnum" aria-hidden="true"><span>{money(peak)}</span><span>{money(Math.round(peak / 2))}</span><span>0đ</span></div>
              <div style={{ minWidth: 0 }}>
                <div className="chart" role="img" aria-label={`Biểu đồ doanh thu theo ngày, tổng ${money(data.revenue)}, cao nhất ${money(peak)}`}>
                  {data.byDay.map((d, i) => {
                    const share = `${(d.revenue / (peak || 1)) * 100}%`
                    return <div className="bar" key={d.date} style={{ '--v': share }} data-tip={`${shortDate(d.date)} · ${money(d.revenue)}\n${d.orders} đơn`}><span style={{ height: share, animationDelay: `${Math.min(i * 12, 500)}ms` }} /></div>
                  })}
                </div>
                <div className="x-axis"><span>{shortDate(data.from)}</span><span>{shortDate(data.to)}</span></div>
              </div>
            </div>
          </div></div>

          {data.operations && (
            <div className="card mb-4"><div className="card-pad">
              <CardTitle icon="clipboard-data" title="Thống kê vận hành & xử lý đơn" />
              <div className="row g-2">
                {[
                  ['box-arrow-up', 'Chờ lấy đồ', data.operations.pendingPickup, `Đã lấy trong kỳ: ${data.operations.pickedUpInPeriod}`, 'primary'],
                  ['speedometer2', 'Chờ cân / báo giá', data.operations.pendingWeigh, `Đã cân trong kỳ: ${data.operations.weighedInPeriod}`, 'info'],
                  ['receipt', 'Chờ khách xác nhận', data.operations.waitingConfirm, `Đang giặt: ${data.operations.washing}`, 'warning'],
                  ['truck', 'Chờ giao / Đang giao', data.operations.readyForDelivery, `Đã giao xong trong kỳ: ${data.operations.deliveredInPeriod}`, 'dark'],
                  ['arrow-return-left', 'Trả lại (không giặt)', data.operations.returnedInPeriod, `Đang đi trả: ${data.operations.returningOpen}`, 'danger'],
                  ['house-x', 'Giao thất bại', data.operations.deliveryFailures, 'Lượt khách vắng / không nghe máy', 'warning'],
                  ['exclamation-octagon', 'Đơn đang quá hạn', data.operations.overdueCount, 'Cần ưu tiên xử lý ngay', data.operations.overdueCount > 0 ? 'danger' : 'success'],
                  ['star-fill', 'Đánh giá & Khiếu nại', data.operations.avgRating ? `${data.operations.avgRating} ★` : 'Chưa có', `${data.operations.reviewCount} đánh giá · ${data.operations.openComplaints} khiếu nại mở`, data.operations.openComplaints > 0 ? 'danger' : 'success'],
                ].map(([icon, label, val, sub, tone]) => (
                  <div className="col-6 col-lg-3" key={label}>
                    <div className="rounded-3 border px-3 py-2 h-100 bg-light bg-opacity-50">
                      <div className="d-flex align-items-center justify-content-between">
                        <span className="small text-secondary fw-semibold">{label}</span>
                        <i className={`bi bi-${icon} text-${tone}`} aria-hidden="true" />
                      </div>
                      <div className="fs-5 fw-bold tnum">{val}</div>
                      <div className="text-secondary" style={{ fontSize: '.76rem' }}>{sub}</div>
                    </div>
                  </div>
                ))}
              </div>
            </div></div>
          )}

          {data.promotions && (
            <div className="card mb-4"><div className="card-pad">
              <CardTitle icon="ticket-perforated" title="Hiệu quả Voucher & Ưu đãi khách hàng">
                <Link className="btn btn-soft btn-sm" to="/kho-voucher">Quản lý kho voucher<i className="bi bi-arrow-right" aria-hidden="true" /></Link>
              </CardTitle>
              <div className="row g-3 mb-3">
                {[
                  ['Tổng giảm từ Voucher', money(data.promotions.voucherDiscountTotal), `${data.promotions.voucherOrders} đơn áp dụng mã`, 'primary'],
                  ['Ưu đãi khách thân thiết', money(data.promotions.loyaltyDiscountTotal), `${data.promotions.loyaltyOrders} đơn hưởng ưu đãi`, 'success'],
                  ['Tổng chi phí ưu đãi', money((data.promotions.voucherDiscountTotal || 0) + (data.promotions.loyaltyDiscountTotal || 0)), 'Trong khoảng thời gian đang chọn', 'warning'],
                ].map(([label, val, sub, tone]) => (
                  <div className="col-md-4" key={label}>
                    <div className="rounded-3 border px-3 py-2 h-100 bg-light bg-opacity-50">
                      <div className="small text-secondary fw-semibold">{label}</div>
                      <div className={`fs-5 fw-bold tnum text-${tone}`}>{val}</div>
                      <div className="text-secondary" style={{ fontSize: '.76rem' }}>{sub}</div>
                    </div>
                  </div>
                ))}
              </div>
              {data.promotions.topVouchers?.length > 0 ? (
                <div className="table-responsive">
                  <table className="table table-sm align-middle mb-0">
                    <thead><tr><th>Top mã giảm giá</th><th className="text-end">Số đơn áp dụng</th><th className="text-end">Tổng tiền đã giảm</th></tr></thead>
                    <tbody>
                      {data.promotions.topVouchers.map((v) => (
                        <tr key={v.code}><td><strong className="code">{v.code}</strong></td><td className="text-end tnum">{v.orders}</td><td className="text-end tnum fw-semibold text-success">-{money(v.discount)}</td></tr>
                      ))}
                    </tbody>
                  </table>
                </div>
              ) : <p className="small text-secondary mb-0">Chưa có đơn hàng nào áp dụng mã giảm giá trong khoảng thời gian này.</p>}
            </div></div>
          )}

          <div className="row g-4">
            <div className="col-lg-7"><div className="card h-100"><div className="card-pad">
              <CardTitle icon="trophy" title="Doanh thu theo dịch vụ" />
              <ul className="list-unstyled mb-0">
                {data.byService.map((s) => (
                  <li className="rank" key={s.name}>
                    <div className="d-flex justify-content-between gap-3 mb-1"><span className="fw-semibold">{s.name} <small className="text-secondary fw-normal">{s.quantity.toLocaleString('vi-VN')} {s.unit}</small></span><strong className="tnum">{money(s.revenue)}</strong></div>
                    <Bar share={s.revenue / topService} />
                  </li>
                ))}
              </ul>
              {data.byService.length === 0 && <p className="text-secondary mb-0">Chưa có doanh thu trong khoảng này.</p>}
              <div className="sum-total"><span className="text-secondary">Phí giao nhận</span><strong className="tnum">{money(data.shippingRevenue)}</strong></div>
            </div></div></div>
            <div className="col-lg-5"><div className="card h-100"><div className="card-pad">
              <CardTitle icon="pie-chart" title="Đơn mới theo trạng thái" />
              <ul className="list-unstyled mb-0">
                {Object.keys(STATUS).map((k) => (
                  <li className="rank" key={k}>
                    <div className="d-flex justify-content-between align-items-center mb-1"><StatusBadge value={k} /><strong className="tnum">{data.byStatus[k] ?? 0}</strong></div>
                    <Bar share={(data.byStatus[k] ?? 0) / topStatus} />
                  </li>
                ))}
              </ul>
            </div></div></div>
          </div>
        </>
      )}
    </>
  )
}
