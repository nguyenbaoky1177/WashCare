import { useState } from 'react'
import { dateTime } from '../format.js'
import { Empty, Loading, PageHead } from '../ui.jsx'
import { useFetch } from '../useFetch.js'

const ACTIONS = {
  'user.create': 'Tạo tài khoản', 'user.update': 'Sửa tài khoản', 'service.create': 'Thêm dịch vụ', 'service.update': 'Sửa dịch vụ / giá',
  'service.delete': 'Xóa dịch vụ', 'service.deactivate': 'Ngừng dịch vụ', 'settings.update': 'Sửa cấu hình tiệm',
  'order.override': 'Hoàn tác đơn', 'order.refund': 'Hoàn tiền', 'order.assign': 'Phân công', 'shift.handover': 'Bàn giao ca',
}
const ENTITIES = { User: 'Tài khoản', Service: 'Dịch vụ', Order: 'Đơn', Settings: 'Cấu hình tiệm' }

/** "Dịch vụ · Giặt sấy tiêu chuẩn"; cấu hình tiệm chỉ có một bản ghi nên không cần mã. */
const target = (a) => a.entity === 'Settings' ? ENTITIES.Settings : `${ENTITIES[a.entity] ?? a.entity} · ${a.entityId}`

/** Nhật ký thao tác quản trị: ai làm gì, lúc nào, trên đối tượng nào. */
export default function AuditLog() {
  const [q, setQ] = useState('')
  const [page, setPage] = useState(1)
  const { data, error } = useFetch(`/admin/audit?page=${page}&q=${encodeURIComponent(q)}`)
  const pages = data ? Math.max(1, Math.ceil(data.total / data.pageSize)) : 1
  return (
    <>
      <PageHead eyebrow="Quản trị" title="Nhật ký thao tác" text="Lịch sử thay đổi giá, tài khoản, cấu hình, hoàn tiền và hoàn tác đơn." />
      <div className="field-wrap mb-3" style={{ maxWidth: 420 }}>
        <i className="bi bi-search" aria-hidden="true" />
        <input className="form-control" placeholder="Tìm theo người thực hiện, mã đơn, email..." aria-label="Tìm nhật ký" value={q} onChange={(e) => { setQ(e.target.value); setPage(1) }} />
      </div>
      {!data ? <Loading error={error} /> : data.items.length === 0 ? <div className="card"><Empty icon="journal-text" title="Chưa có nhật ký" text={q ? 'Không có mục khớp tìm kiếm.' : 'Các thao tác quản trị sẽ được ghi lại tại đây.'} /></div> : (
        <div className="card"><div className="table-responsive">
          <table className="table table-stack align-middle mb-0">
            <thead><tr><th>Thời gian</th><th>Người thực hiện</th><th>Hành động</th><th>Đối tượng</th><th>Chi tiết</th></tr></thead>
            <tbody>
              {data.items.map((a) => (
                <tr key={a.id}>
                  <td data-label="Thời gian" className="text-nowrap small">{dateTime(a.at)}</td>
                  <td data-label="Người thực hiện">{a.userName}</td>
                  <td data-label="Hành động"><span className="pill pill-info">{ACTIONS[a.action] ?? a.action}</span></td>
                  <td data-label="Đối tượng">{target(a)}</td>
                  <td data-label="Chi tiết" className="small">{a.detail}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div></div>
      )}
      {pages > 1 && (
        <nav className="d-flex justify-content-center align-items-center gap-3 mt-4" aria-label="Phân trang">
          <button type="button" className="btn btn-outline-primary btn-sm" disabled={page <= 1} onClick={() => setPage(page - 1)}>Trước</button>
          <span className="small fw-semibold">Trang {page}/{pages}</span>
          <button type="button" className="btn btn-outline-primary btn-sm" disabled={page >= pages} onClick={() => setPage(page + 1)}>Sau</button>
        </nav>
      )}
    </>
  )
}
