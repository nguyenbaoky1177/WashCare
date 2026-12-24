import { useNavigate } from 'react-router-dom'
import { useApp } from '../app-context.js'
import { dateTime, money } from '../format.js'
import { Empty, Loading, PageHead } from '../ui.jsx'
import { useFetch } from '../useFetch.js'
import { VouchersTab } from './VouchersTab.jsx'

function badgeInfo(v) {
  if (v.discountType === 'FreeShip') return { tone: 'green', big: 'FREE', sub: 'Giao nhận', icon: 'truck' }
  if (v.discountType === 'Percent') return { tone: 'amber', big: `-${v.value}%`, sub: v.maxDiscount > 0 ? `Tối đa ${money(v.maxDiscount)}` : 'Giảm phần trăm', icon: 'percent' }
  return { tone: 'blue', big: `-${money(v.value)}`, sub: 'Giảm trực tiếp', icon: 'ticket-perforated-fill' }
}

/** Trang Kho voucher cho Khách hàng (xem, sao chép, dùng ngay khi đặt đơn). */
export function CustomerVouchers() {
  const { cart, notify } = useApp()
  const { data, error, reload } = useFetch('/vouchers/active')
  const navigate = useNavigate()

  const copyCode = async (code) => {
    try {
      await navigator.clipboard.writeText(code)
      notify(`Đã sao chép mã ${code}!`)
    } catch {
      notify(`Mã của bạn: ${code}`)
    }
  }

  const applyNow = (code) => {
    sessionStorage.setItem('washcare_voucher', code)
    const hasItems = Object.keys(cart).length > 0
    notify(hasItems ? `Đã chọn mã ${code}, kiểm tra ở bước thanh toán.` : `Đã lưu mã ${code}. Hãy chọn dịch vụ giặt để áp dụng!`)
    navigate(hasItems ? '/dat-don' : '/#bang-gia')
  }

  return (
    <>
      <PageHead eyebrow="Ưu đãi" title="Kho voucher WashCare" text="Chọn hoặc sao chép mã giảm giá đang áp dụng để dùng ngay khi đặt đơn giặt ủi.">
        <button type="button" className="btn btn-outline-primary btn-sm" onClick={reload}>
          <i className="bi bi-arrow-clockwise" aria-hidden="true" />Làm mới
        </button>
      </PageHead>

      {!data ? <Loading error={error} /> : data.length === 0 ? (
        <div className="card">
          <Empty icon="ticket-perforated" title="Hiện chưa có mã giảm giá nào" text="Hãy quay lại sau hoặc theo dõi thông báo để nhận ưu đãi mới nhất từ WashCare." />
        </div>
      ) : (
        <div className="row g-3">
          {data.map((v) => {
            const b = badgeInfo(v)
            const remaining = v.maxUses > 0 ? Math.max(0, v.maxUses - v.usedCount) : null
            const usedPct = v.maxUses > 0 ? Math.min(100, Math.round((v.usedCount / v.maxUses) * 100)) : 0
            return (
              <div className="col-md-6 col-xl-4" key={v.id}>
                <div className={`voucher-card tone-${b.tone}`}>
                  <div className="voucher-stub">
                    <i className={`bi bi-${b.icon}`} aria-hidden="true" />
                    <strong className="tnum">{b.big}</strong>
                    <small>{b.sub}</small>
                  </div>
                  <div className="voucher-body">
                    <div className="d-flex align-items-center justify-content-between gap-2">
                      <span className="voucher-code">{v.code}</span>
                      {remaining !== null && <span className="small text-secondary tnum">Còn {remaining} lượt</span>}
                    </div>
                    <div className="voucher-desc">{v.description || 'Ưu đãi dịch vụ giặt ủi WashCare'}</div>
                    <div className="voucher-meta">
                      {v.minOrderSubtotal > 0
                        ? <span><i className="bi bi-bag-check me-1" aria-hidden="true" />Đơn từ {money(v.minOrderSubtotal)}</span>
                        : <span><i className="bi bi-bag-check me-1" aria-hidden="true" />Mọi đơn hàng</span>}
                      {v.expiresAt && <span><i className="bi bi-clock me-1" aria-hidden="true" />HSD: {dateTime(v.expiresAt)}</span>}
                    </div>
                    {v.maxUses > 0 && (
                      <div className="progress-thin my-2" aria-hidden="true"><span style={{ width: `${usedPct}%` }} /></div>
                    )}
                    <div className="d-flex gap-2 mt-auto pt-1">
                      <button type="button" className="btn btn-outline-primary btn-sm flex-fill" onClick={() => copyCode(v.code)}>
                        <i className="bi bi-clipboard" aria-hidden="true" />Sao chép
                      </button>
                      <button type="button" className="btn btn-primary btn-sm flex-fill" onClick={() => applyNow(v.code)}>
                        <i className="bi bi-lightning-charge-fill" aria-hidden="true" />Dùng ngay
                      </button>
                    </div>
                  </div>
                </div>
              </div>
            )
          })}
        </div>
      )}
    </>
  )
}

/** Trang Kho voucher cho Nhân viên (xem & sao chép mã tư vấn khách) và Quản trị (quản lý CRUD đầy đủ). */
export default function StaffVouchers() {
  const { user, notify } = useApp()
  const { data, error, reload } = useFetch('/vouchers')

  if (user.role === 'Admin') {
    return (
      <>
        <PageHead eyebrow="Vận hành & Ưu đãi" title="Kho voucher" text="Tạo mới, chỉnh sửa, theo dõi lượt sử dụng và quản lý toàn bộ mã giảm giá của tiệm." />
        <VouchersTab />
      </>
    )
  }

  const copyCode = async (code) => {
    try {
      await navigator.clipboard.writeText(code)
      notify(`Đã sao chép mã ${code} để gửi khách!`)
    } catch {
      notify(`Mã voucher: ${code}`)
    }
  }

  return (
    <>
      <PageHead eyebrow="Vận hành" title="Kho voucher" text="Xem nhanh các mã giảm giá đang áp dụng và sao chép gửi cho khách hàng khi tư vấn.">
        <button type="button" className="btn btn-outline-primary" onClick={reload}>
          <i className="bi bi-arrow-clockwise" aria-hidden="true" />Làm mới
        </button>
      </PageHead>

      {!data ? <Loading error={error} /> : data.length === 0 ? (
        <div className="card"><Empty icon="ticket-perforated" title="Chưa có mã giảm giá nào" /></div>
      ) : (
        <div className="card overflow-hidden"><div className="table-responsive">
          <table className="table table-hover table-stack wide align-middle mb-0">
            <thead>
              <tr><th>Mã</th><th>Ưu đãi</th><th className="text-end">Đơn tối thiểu</th><th className="text-end">Đã dùng</th><th>Trạng thái</th><th><span className="visually-hidden">Sao chép</span></th></tr>
            </thead>
            <tbody>
              {data.map((v) => (
                <tr key={v.id}>
                  <td data-label="Mã">
                    <strong className="code">{v.code}</strong>
                    {v.description && <small className="d-block text-secondary">{v.description}</small>}
                  </td>
                  <td data-label="Ưu đãi" className="fw-semibold">
                    {v.discountType === 'Fixed' && `Giảm ${money(v.value)}`}
                    {v.discountType === 'Percent' && `Giảm ${v.value}%${v.maxDiscount > 0 ? ` (tối đa ${money(v.maxDiscount)})` : ''}`}
                    {v.discountType === 'FreeShip' && 'Miễn phí giao nhận'}
                  </td>
                  <td data-label="Đơn tối thiểu" className="text-end tnum">{money(v.minOrderSubtotal)}</td>
                  <td data-label="Đã dùng" className="text-end tnum">
                    {v.usedCount}{v.maxUses > 0 ? `/${v.maxUses}` : ''}
                    {v.expiresAt && <small className="d-block text-secondary">Hạn {dateTime(v.expiresAt)}</small>}
                  </td>
                  <td data-label="Trạng thái">
                    <div className="d-flex flex-wrap gap-1">
                      <span className={`pill ${v.isActive ? 'pill-success' : ''}`}>{v.isActive ? 'Đang chạy' : 'Đã tắt'}</span>
                      {v.allowWalkIn && v.discountType !== 'FreeShip'
                        ? <span className="pill pill-info">Dùng tại quầy</span>
                        : <span className="pill">Chỉ online</span>}
                    </div>
                  </td>
                  <td className="text-end text-nowrap">
                    <button type="button" className="btn btn-soft btn-sm" onClick={() => copyCode(v.code)}>
                      <i className="bi bi-clipboard" aria-hidden="true" />Sao chép mã
                    </button>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div></div>
      )}
    </>
  )
}
