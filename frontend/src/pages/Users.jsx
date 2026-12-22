import { useCallback, useState } from 'react'
import { api } from '../api.js'
import { useApp } from '../app-context.js'
import { ROLE } from '../format.js'
import { Avatar, Empty, Field, Form, Loading, Modal, PageHead } from '../ui.jsx'
import { useFetch } from '../useFetch.js'

const EMPTY = { fullName: '', email: '', phone: '', address: '', password: '', role: 'Staff' }
const ROLE_PILL = { Admin: 'pill-dark', Staff: 'pill-primary', Customer: '' }
const roleOptions = Object.entries(ROLE).map(([k, v]) => <option key={k} value={k}>{v}</option>)

function UserForm({ initial, onDone, onCancel }) {
  const editing = Boolean(initial.id)
  const [f, setF] = useState({ ...initial, newPassword: '' })
  const bind = (k) => ({ value: f[k], onChange: (e) => setF({ ...f, [k]: e.target.value }) })
  const submit = async () => {
    if (editing) await api(`/admin/users/${f.id}`, { method: 'PUT', body: { role: f.role, isActive: f.isActive, newPassword: f.newPassword || null } })
    else await api('/admin/users', { method: 'POST', body: f })
    onDone(editing ? 'Đã cập nhật tài khoản.' : 'Đã tạo tài khoản.')
  }
  return (
    <Form onSubmit={submit} onCancel={onCancel} submit="Lưu">
      {editing ? <p><strong>{f.fullName}</strong> · {f.email}</p> : <>
        <Field label="Họ tên" required maxLength={100} {...bind('fullName')} />
        <Field label="Email" type="email" required autoComplete="off" {...bind('email')} />
        <Field label="Số điện thoại" required pattern="0\d{9}" title="10 chữ số, bắt đầu bằng 0" {...bind('phone')} />
        <Field label="Mật khẩu" type="password" required minLength={6} autoComplete="new-password" {...bind('password')} />
      </>}
      <Field label="Vai trò" as="select" {...bind('role')}>{roleOptions}</Field>
      {editing && <>
        <Field label="Đặt lại mật khẩu (để trống nếu giữ nguyên)" type="password" minLength={6} autoComplete="new-password" {...bind('newPassword')} />
        <label className="form-check mb-3"><input type="checkbox" className="form-check-input" checked={f.isActive} onChange={(e) => setF({ ...f, isActive: e.target.checked })} /><span className="form-check-label">Tài khoản đang hoạt động (bỏ chọn để khóa)</span></label>
      </>}
    </Form>
  )
}

export default function Users() {
  const { user: me, notify } = useApp()
  const [filter, setFilter] = useState({ q: '', role: '' })
  const query = new URLSearchParams(Object.entries(filter).filter(([, v]) => v)).toString()
  const { data, error, reload } = useFetch(`/admin/users?${query}`)
  const [editing, setEditing] = useState(null)
  const close = useCallback(() => setEditing(null), [])
  const done = (message) => { close(); notify(message); reload() }

  return (
    <>
      <PageHead eyebrow="Quản trị" title="Quản lý tài khoản" text="Phân quyền, khóa tài khoản và đặt lại mật khẩu.">
        <button type="button" className="btn btn-primary" onClick={() => setEditing(EMPTY)}><i className="bi bi-person-plus" aria-hidden="true" />Tạo tài khoản</button>
      </PageHead>
      <div className="row g-2 mb-3">
        <div className="col-md-6 col-xl-5"><div className="field-wrap"><i className="bi bi-search" aria-hidden="true" /><input className="form-control" placeholder="Tìm tên, email, số điện thoại" aria-label="Tìm tài khoản" value={filter.q} onChange={(e) => setFilter({ ...filter, q: e.target.value })} /></div></div>
        <div className="col-md-4 col-xl-3"><select className="form-select" aria-label="Lọc vai trò" value={filter.role} onChange={(e) => setFilter({ ...filter, role: e.target.value })}><option value="">Mọi vai trò</option>{roleOptions}</select></div>
      </div>
      {!data ? <Loading error={error} /> : (
        <div className="card overflow-hidden">
          {data.length === 0 ? <Empty icon="people" title="Không tìm thấy tài khoản" text="Thử từ khóa hoặc vai trò khác." /> : (
            <div className="table-responsive">
              <table className="table table-hover table-stack wide align-middle mb-0">
                <thead><tr><th>Người dùng</th><th>Điện thoại</th><th>Vai trò</th><th>Số đơn</th><th>Trạng thái</th><th><span className="visually-hidden">Thao tác</span></th></tr></thead>
                <tbody>
                  {data.map((u) => (
                    <tr key={u.id}>
                      <td data-label="Người dùng">
                        <div className="d-flex align-items-center gap-3">
                          <Avatar name={u.fullName} />
                          <div>
                            <div className="fw-semibold d-flex flex-wrap align-items-center gap-1">
                              {u.fullName}
                              {u.isLoyal && <span className="pill pill-warning"><i className="bi bi-award-fill" aria-hidden="true" />Thân thiết</span>}
                            </div>
                            <div className="small text-secondary">{u.email}</div>
                          </div>
                        </div>
                      </td>
                      <td data-label="Điện thoại" className="tnum">{u.phone}</td>
                      <td data-label="Vai trò"><span className={`pill ${ROLE_PILL[u.role]}`}>{ROLE[u.role]}</span></td>
                      <td data-label="Số đơn" className="tnum small"><span>{u.role === 'Customer' ? <><strong>{u.completedOrders ?? 0}</strong> hoàn thành / {u.totalOrders ?? 0} đơn</> : '—'}</span></td>
                      <td data-label="Trạng thái"><span className={`pill pill-${u.isActive ? 'success' : 'danger'}`}>{u.isActive ? 'Hoạt động' : 'Đã khóa'}</span></td>
                      <td className="text-end">{u.id !== me.id ? <button type="button" className="btn btn-sm btn-ghost btn-icon ms-auto" aria-label={`Sửa ${u.fullName}`} onClick={() => setEditing(u)}><i className="bi bi-pencil" /></button> : <span className="small text-secondary ms-auto">Bạn</span>}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}
        </div>
      )}
      {editing && <Modal title={editing.id ? 'Sửa tài khoản' : 'Tạo tài khoản'} onClose={close}><UserForm initial={editing} onDone={done} onCancel={close} /></Modal>}
    </>
  )
}
