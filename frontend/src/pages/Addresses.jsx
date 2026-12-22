import { useState } from 'react'
import { api } from '../api.js'
import { useApp } from '../app-context.js'
import { CardTitle, Field, Form, Modal } from '../ui.jsx'
import { useFetch } from '../useFetch.js'

const blank = (user) => ({ label: '', recipientName: user.fullName, phone: user.phone, fullAddress: '', isDefault: false })

function AddressForm({ value, onSaved, onClose }) {
  const [f, setF] = useState(value)
  const bind = (k) => ({ value: f[k], onChange: (e) => setF({ ...f, [k]: e.target.value }) })
  const save = async () => onSaved(await api(f.id ? `/addresses/${f.id}` : '/addresses', { method: f.id ? 'PUT' : 'POST', body: f }))
  return (
    <Modal title={f.id ? 'Sửa địa chỉ' : 'Thêm địa chỉ'} onClose={onClose}>
      <Form submit="Lưu địa chỉ" onCancel={onClose} onSubmit={save}>
        <div className="row g-3 mb-3">
          <Field className="col-sm-5" label="Tên gợi nhớ (tùy chọn)" icon="bookmark" maxLength={50} placeholder="Nhà, Công ty..." {...bind('label')} />
          <Field className="col-sm-7" label="Người nhận" icon="person" required maxLength={100} {...bind('recipientName')} />
          <Field className="col-sm-5" label="Số điện thoại" icon="telephone" required type="tel" pattern="0\d{9}" title="10 chữ số, bắt đầu bằng 0" {...bind('phone')} />
          <Field className="col-sm-7" label="Địa chỉ" icon="geo-alt" required minLength={5} maxLength={250} {...bind('fullAddress')} />
          <div className="col-12 form-check ms-1">
            <input id="addr-default" className="form-check-input" type="checkbox" checked={f.isDefault} onChange={(e) => setF({ ...f, isDefault: e.target.checked })} />
            <label className="form-check-label" htmlFor="addr-default">Đặt làm địa chỉ mặc định</label>
          </div>
        </div>
      </Form>
    </Modal>
  )
}

/** Sổ địa chỉ lưu theo tài khoản trên máy chủ, dùng chung với ứng dụng điện thoại. */
export function AddressBook() {
  const { user, notify } = useApp()
  const { data, error, setData } = useFetch('/addresses')
  const [editing, setEditing] = useState(null)
  const act = (path, method, msg) => api(path, { method }).then((list) => { setData(list); notify(msg) }).catch((e) => notify(e.message, 'danger'))
  return (
    <div className="card mt-4"><div className="card-pad">
      <CardTitle icon="geo-alt" title="Sổ địa chỉ">
        <button type="button" className="btn btn-soft btn-sm" onClick={() => setEditing(blank(user))}><i className="bi bi-plus-lg" aria-hidden="true" />Thêm</button>
      </CardTitle>
      {error && <div className="alert alert-danger py-2">{error}</div>}
      {data?.length === 0 && <p className="text-secondary small mb-0">Chưa có địa chỉ nào. Thêm địa chỉ để đặt đơn nhanh hơn trên web và ứng dụng.</p>}
      <div className="d-grid gap-2">
        {data?.map((a) => (
          <div key={a.id} className="addr-row">
            <div className="flex-grow-1">
              <div className="fw-semibold">{a.label || a.recipientName}{a.isDefault && <span className="pill pill-success ms-2">Mặc định</span>}</div>
              <div className="small text-secondary">{a.recipientName} · {a.phone}</div>
              <div className="small">{a.fullAddress}</div>
            </div>
            <div className="d-flex gap-1 align-items-start">
              {!a.isDefault && <button type="button" className="btn btn-ghost btn-sm" onClick={() => act(`/addresses/${a.id}/default`, 'POST', 'Đã đặt làm mặc định.')}>Đặt mặc định</button>}
              <button type="button" className="btn btn-ghost btn-icon" aria-label={`Sửa ${a.fullAddress}`} onClick={() => setEditing(a)}><i className="bi bi-pencil" /></button>
              <button type="button" className="btn btn-ghost btn-icon text-danger" aria-label={`Xóa ${a.fullAddress}`} onClick={() => window.confirm('Xóa địa chỉ này? Đơn đã đặt không bị ảnh hưởng.') && act(`/addresses/${a.id}`, 'DELETE', 'Đã xóa địa chỉ.')}><i className="bi bi-trash3" /></button>
            </div>
          </div>
        ))}
      </div>
      {editing && <AddressForm value={editing} onClose={() => setEditing(null)} onSaved={(list) => { setData(list); setEditing(null); notify('Đã lưu địa chỉ.') }} />}
    </div></div>
  )
}
