import { useCallback, useState } from 'react'
import { api } from '../api.js'
import { useApp } from '../app-context.js'
import { dateTime, localInput, money } from '../format.js'
import { Empty, Field, Form, Loading, Modal } from '../ui.jsx'
import { useFetch } from '../useFetch.js'

const EMPTY_VOUCHER = {
  code: '',
  description: '',
  discountType: 'Fixed',
  value: 20000,
  minOrderSubtotal: 100000,
  maxDiscount: 0,
  maxUses: 100,
  expiresAt: '',
  allowWalkIn: false,
  isActive: true,
}

const TYPE_LABEL = {
  Fixed: 'Giảm tiền cố định',
  Percent: 'Giảm theo %',
  FreeShip: 'Miễn phí giao nhận',
}

function VoucherForm({ initial, onDone, onCancel }) {
  const [f, setF] = useState(() => ({
    ...EMPTY_VOUCHER,
    ...initial,
    expiresAt: initial.expiresAt ? localInput(new Date(initial.expiresAt)) : '',
  }))
  const bind = (k) => ({ value: f[k] ?? '', onChange: (e) => setF({ ...f, [k]: e.target.value }) })
  const submit = async () => {
    const body = {
      code: f.code.trim().toUpperCase(),
      description: f.description?.trim() ?? '',
      discountType: f.discountType,
      value: f.discountType === 'FreeShip' ? 0 : Number(f.value || 0),
      minOrderSubtotal: Number(f.minOrderSubtotal || 0),
      maxDiscount: f.discountType === 'Percent' ? Number(f.maxDiscount || 0) : 0,
      maxUses: Number(f.maxUses || 0),
      expiresAt: f.expiresAt ? f.expiresAt : null,
      allowWalkIn: f.discountType !== 'FreeShip' && Boolean(f.allowWalkIn),
      isActive: Boolean(f.isActive),
    }
    if (f.id) {
      await api(`/vouchers/${f.id}`, { method: 'PUT', body })
      onDone('Đã cập nhật mã giảm giá.')
    } else {
      await api('/vouchers', { method: 'POST', body })
      onDone('Đã thêm mã giảm giá mới.')
    }
  }
  return (
    <Form onSubmit={submit} onCancel={onCancel} submit={f.id ? 'Lưu thay đổi' : 'Tạo mã giảm giá'}>
      <div className="row g-3 mb-3">
        <Field className="col-md-5" label="Mã voucher" required maxLength={30} placeholder="VD: WASHCARE20" value={f.code} onChange={(e) => setF({ ...f, code: e.target.value.toUpperCase() })} />
        <Field className="col-md-7" label="Loại ưu đãi" as="select" {...bind('discountType')}>
          <option value="Fixed">Giảm tiền cố định (đ)</option>
          <option value="Percent">Giảm theo phần trăm (%)</option>
          <option value="FreeShip">Miễn phí giao nhận</option>
        </Field>
        {f.discountType !== 'FreeShip' && (
          <Field className="col-md-6" label={f.discountType === 'Percent' ? 'Phần trăm giảm (1–100%)' : 'Số tiền giảm (đ)'} type="number" required min={f.discountType === 'Percent' ? 1 : 1000} max={f.discountType === 'Percent' ? 100 : 10000000} {...bind('value')} />
        )}
        {f.discountType === 'Percent' && (
          <Field className="col-md-6" label="Giảm tối đa (đ, 0 = không giới hạn)" type="number" min={0} max={10000000} {...bind('maxDiscount')} />
        )}
        <Field className="col-md-6" label="Đơn tối thiểu (đ)" type="number" min={0} {...bind('minOrderSubtotal')} />
        <Field className="col-md-6" label="Số lượt tối đa (0 = không giới hạn)" type="number" min={0} {...bind('maxUses')} />
        <Field className="col-md-6" label="Hết hạn (để trống = không hết hạn)" type="datetime-local" {...bind('expiresAt')} />
        <Field className="col-12" label="Mô tả hiển thị cho khách" maxLength={200} placeholder="VD: Giảm 20.000đ cho đơn từ 100.000đ" {...bind('description')} />
        {f.discountType !== 'FreeShip' && (
          <div className="col-12 form-check ms-2">
            <input id="voucher-walkin" type="checkbox" className="form-check-input" checked={Boolean(f.allowWalkIn)} onChange={(e) => setF({ ...f, allowWalkIn: e.target.checked })} />
            <label className="form-check-label" htmlFor="voucher-walkin">Cho phép áp dụng cho đơn tạo tại quầy (Walk-in)</label>
          </div>
        )}
        <div className="col-12 form-check ms-2">
          <input id="voucher-active" type="checkbox" className="form-check-input" checked={Boolean(f.isActive)} onChange={(e) => setF({ ...f, isActive: e.target.checked })} />
          <label className="form-check-label" htmlFor="voucher-active">Đang hoạt động (khách được sử dụng)</label>
        </div>
      </div>
    </Form>
  )
}

export function VouchersTab() {
  const { data, error, reload } = useFetch('/vouchers')
  const { notify } = useApp()
  const [editing, setEditing] = useState(null)
  const close = useCallback(() => setEditing(null), [])
  if (!data) return <Loading error={error} />

  const done = (msg) => { close(); notify(msg); reload() }
  const remove = async (v) => {
    if (!window.confirm(`Xóa hoặc ngừng hoạt động mã "${v.code}"?`)) return
    try {
      done((await api(`/vouchers/${v.id}`, { method: 'DELETE' })).message)
    } catch (e) {
      notify(e.message, 'danger')
    }
  }

  return (
    <>
      <div className="d-flex flex-wrap justify-content-between align-items-center gap-2 mb-3">
        <span className="small text-secondary">{data.filter((v) => v.isActive).length} mã đang hoạt động trên tổng số {data.length}.</span>
        <button type="button" className="btn btn-primary btn-sm" onClick={() => setEditing(EMPTY_VOUCHER)}>
          <i className="bi bi-plus-lg" aria-hidden="true" />Thêm mã giảm giá
        </button>
      </div>
      {data.length === 0 ? (
        <div className="card"><Empty icon="ticket-perforated" title="Chưa có mã giảm giá nào" /></div>
      ) : (
        <div className="card mb-4 overflow-hidden"><div className="table-responsive">
          <table className="table table-hover table-stack wide align-middle mb-0">
            <thead>
              <tr><th>Mã</th><th>Ưu đãi</th><th className="text-end">Đơn tối thiểu</th><th className="text-end">Đã dùng</th><th>Trạng thái</th><th><span className="visually-hidden">Thao tác</span></th></tr>
            </thead>
            <tbody>
              {data.map((v) => (
                <tr key={v.id}>
                  <td data-label="Mã">
                    <strong className="code">{v.code}</strong>
                    {v.description && <small className="d-block text-secondary">{v.description}</small>}
                  </td>
                  <td data-label="Ưu đãi">
                    <span className="tag">{TYPE_LABEL[v.discountType] ?? v.discountType}</span>
                    <div className="small mt-1 fw-semibold">
                      {v.discountType === 'Fixed' && `-${money(v.value)}`}
                      {v.discountType === 'Percent' && `-${v.value}%${v.maxDiscount > 0 ? ` (tối đa ${money(v.maxDiscount)})` : ''}`}
                      {v.discountType === 'FreeShip' && 'Miễn phí giao nhận'}
                    </div>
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
                    <div className="d-inline-flex gap-1 ms-auto">
                      <button type="button" className="btn btn-sm btn-ghost btn-icon" aria-label={`Sửa mã ${v.code}`} onClick={() => setEditing(v)}><i className="bi bi-pencil" /></button>
                      <button type="button" className="btn btn-sm btn-ghost btn-icon text-danger" aria-label={`Xóa mã ${v.code}`} onClick={() => remove(v)}><i className="bi bi-trash3" /></button>
                    </div>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div></div>
      )}
      {editing && (
        <Modal title={editing.id ? `Sửa mã ${editing.code}` : 'Thêm mã giảm giá'} onClose={close}>
          <VoucherForm initial={editing} onDone={done} onCancel={close} />
        </Modal>
      )}
    </>
  )
}
