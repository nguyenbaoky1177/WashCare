import { useCallback, useState } from 'react'
import { api, uploadImage } from '../api.js'
import { useApp } from '../app-context.js'
import { money } from '../format.js'
import { CardTitle, Field, Form, Loading, Modal, PageHead, ServiceImage } from '../ui.jsx'
import { useFetch } from '../useFetch.js'
import { VouchersTab } from './VouchersTab.jsx'

const EMPTY = { name: '', category: '', description: '', unit: 'kg', price: 20000, estimatedHours: 24, tags: '', icon: '🧺', imageUrl: '', isActive: true }

function ServiceForm({ initial, categories, onDone, onCancel }) {
  const [f, setF] = useState(initial)
  const bind = (k) => ({ value: f[k], onChange: (e) => setF({ ...f, [k]: e.target.value }) })
  const [upload, setUpload] = useState({ busy: false, error: '' })
  const pick = async (e) => {
    const file = e.target.files[0]
    e.target.value = ''
    if (!file) return
    setUpload({ busy: true, error: '' })
    try {
      const { url } = await uploadImage('/services/image', file)
      setF((current) => ({ ...current, imageUrl: url }))
      setUpload({ busy: false, error: '' })
    } catch (err) {
      setUpload({ busy: false, error: err.message })
    }
  }
  const submit = async () => {
    if (upload.busy) throw new Error('Ảnh đang tải lên, đợi một chút.')
    await api(f.id ? `/services/${f.id}` : '/services', { method: f.id ? 'PUT' : 'POST', body: { ...f, price: Number(f.price), estimatedHours: Number(f.estimatedHours) } })
    onDone('Đã lưu dịch vụ.')
  }
  return (
    <Form onSubmit={submit} onCancel={onCancel} submit="Lưu dịch vụ">
      <div className="row g-2 mb-3">
        <div className="col-12 d-flex flex-wrap align-items-center gap-3">
          <ServiceImage src={f.imageUrl} className="svc-preview" />
          <div>
            <label className="btn btn-outline-primary btn-sm">
              <i className="bi bi-upload" aria-hidden="true" />{upload.busy ? 'Đang tải...' : 'Tải ảnh lên'}
              <input type="file" className="visually-hidden" accept="image/jpeg,image/png,image/webp" disabled={upload.busy} onChange={pick} />
            </label>
            {f.imageUrl && <button type="button" className="btn btn-ghost btn-sm ms-1" onClick={() => setF({ ...f, imageUrl: '' })}>Bỏ ảnh</button>}
            <div className="small text-secondary mt-1">JPG, PNG hoặc WEBP. Nên dùng ảnh ngang.</div>
            {upload.error && <div className="small text-danger" role="alert">{upload.error}</div>}
          </div>
        </div>
        <Field className="col-12" label="Tên dịch vụ" required maxLength={100} {...bind('name')} />
        <Field className="col-md-6" label="Danh mục" required maxLength={50} list="categories" {...bind('category')} />
        <Field className="col-md-6" label="Đơn vị tính" as="select" {...bind('unit')}>{['kg', 'cái', 'bộ', 'đôi'].map((u) => <option key={u}>{u}</option>)}</Field>
        <Field className="col-md-6" label="Đơn giá (đ)" type="number" required min={1000} max={10000000} {...bind('price')} />
        <Field className="col-md-6" label="Thời gian xử lý (giờ)" type="number" required min={1} max={240} {...bind('estimatedHours')} />
        <Field className="col-12" label="Mô tả" as="textarea" rows={2} maxLength={500} {...bind('description')} />
        <Field className="col-12" label="Từ khóa gợi ý (loại đồ, chất liệu; cách nhau bằng dấu phẩy)" maxLength={300} {...bind('tags')} />
        <label className="form-check ms-1"><input type="checkbox" className="form-check-input" checked={f.isActive} onChange={(e) => setF({ ...f, isActive: e.target.checked })} /><span className="form-check-label">Đang cung cấp</span></label>
      </div>
      <datalist id="categories">{categories.map((c) => <option key={c} value={c} />)}</datalist>
    </Form>
  )
}

function ShopForm() {
  const { data, error, setData } = useFetch('/settings')
  const { notify } = useApp()
  if (!data) return <Loading error={error} />
  const bind = (k) => ({ value: data[k], onChange: (e) => setData({ ...data, [k]: e.target.value }) })
  const submit = async () => {
    setData(await api('/settings', {
      method: 'PUT',
      body: {
        ...data,
        shippingFee: Number(data.shippingFee),
        freeShipFrom: Number(data.freeShipFrom),
        loyaltyEveryOrders: Number(data.loyaltyEveryOrders || 0),
        loyaltyDiscountAmount: Number(data.loyaltyDiscountAmount || 0),
        openHour: Number(data.openHour),
        closeHour: Number(data.closeHour),
        maxPickupsPerHour: Number(data.maxPickupsPerHour || 0),
      },
    }))
    notify('Đã lưu cấu hình.')
  }
  return (
    <div className="card"><div className="card-pad">
      <CardTitle icon="shop" title="Giờ làm việc, phí giao nhận, ưu đãi, bồi hoàn & tài khoản" />
      <Form onSubmit={submit} submit="Lưu cấu hình" buttonClass="btn btn-primary">
        <div className="row g-3 mb-3 align-items-end">
          <Field className="col-md-4" label="Tên tiệm" required maxLength={100} {...bind('shopName')} />
          <Field className="col-md-3" label="Điện thoại" maxLength={15} {...bind('shopPhone')} />
          <Field className="col-md-5" label="Địa chỉ" maxLength={250} {...bind('shopAddress')} />
          <Field className="col-6 col-md-3" label="Giờ mở cửa" type="number" required min={0} max={23} {...bind('openHour')} />
          <Field className="col-6 col-md-3" label="Giờ đóng cửa" type="number" required min={1} max={24} {...bind('closeHour')} />
          <Field className="col-md-6" label="Số đơn lấy tối đa mỗi giờ (0 = không giới hạn)" type="number" required min={0} max={500} {...bind('maxPickupsPerHour')} />
          <Field className="col-md-6" label="Ngày nghỉ (lễ, Tết) — dạng 2027-02-17, cách nhau dấu phẩy" maxLength={1000} placeholder="2027-02-16, 2027-02-17" value={data.closedDates ?? ''} onChange={(e) => setData({ ...data, closedDates: e.target.value })} />
          <Field className="col-md-3" label="Phí giao nhận (đ)" type="number" required min={0} max={1000000} {...bind('shippingFee')} />
          <Field className="col-md-3" label="Miễn phí giao từ (đ, 0 = tắt)" type="number" required min={0} {...bind('freeShipFrom')} />
          <Field className="col-md-6" label="Ưu đãi thân thiết mỗi (N đơn, 0 = tắt)" type="number" required min={0} max={100} {...bind('loyaltyEveryOrders')} />
          <Field className="col-md-6" label="Mức giảm thân thiết (đ)" type="number" required min={0} max={1000000} {...bind('loyaltyDiscountAmount')} />
          <Field className="col-md-3" label="Mã ngân hàng (MB, VCB...)" maxLength={20} {...bind('bankCode')} />
          <Field className="col-md-3" label="Số tài khoản" maxLength={30} inputMode="numeric" {...bind('bankAccountNo')} />
          <Field className="col-md-3" label="Tên chủ tài khoản" maxLength={100} {...bind('bankAccountName')} />
          <Field className="col-md-3" label="Số MoMo" maxLength={10} inputMode="numeric" {...bind('momoPhone')} />
          <Field className="col-12" label="Chính sách bồi hoàn / xử lý khiếu nại" as="textarea" rows={2} maxLength={500} {...bind('compensationPolicy')} />
        </div>
      </Form>
    </div></div>
  )
}

export default function Services() {
  const { data, error, reload } = useFetch('/services/all')
  const { notify } = useApp()
  const [tab, setTab] = useState('catalog')
  const [editing, setEditing] = useState(null)
  const close = useCallback(() => setEditing(null), [])
  if (!data) return <Loading error={error} />
  const done = (message) => { close(); notify(message); reload() }
  const remove = async (s) => {
    if (!window.confirm(`Xóa dịch vụ "${s.name}"?`)) return
    try {
      done((await api(`/services/${s.id}`, { method: 'DELETE' })).message)
    } catch (e) {
      notify(e.message, 'danger')
    }
  }
  return (
    <>
      <PageHead eyebrow="Quản trị" title="Dịch vụ & cấu hình tiệm" text={`${data.filter((s) => s.isActive).length} dịch vụ đang cung cấp trên tổng số ${data.length}.`}>
        {tab === 'catalog' && <button type="button" className="btn btn-primary" onClick={() => setEditing(EMPTY)}><i className="bi bi-plus-lg" aria-hidden="true" />Thêm dịch vụ</button>}
      </PageHead>
      <div className="chip-row mb-3" role="tablist" aria-label="Quản lý dịch vụ và cấu hình">
        <button type="button" role="tab" aria-selected={tab === 'catalog'} aria-pressed={tab === 'catalog'} className="chip" onClick={() => setTab('catalog')}>
          <i className="bi bi-tags me-1" aria-hidden="true" />Bảng giá dịch vụ<span className="count">{data.length}</span>
        </button>
        <button type="button" role="tab" aria-selected={tab === 'settings'} aria-pressed={tab === 'settings'} className="chip" onClick={() => setTab('settings')}>
          <i className="bi bi-sliders me-1" aria-hidden="true" />Cấu hình tiệm, Ưu đãi & Thanh toán
        </button>
        <button type="button" role="tab" aria-selected={tab === 'vouchers'} aria-pressed={tab === 'vouchers'} className="chip" onClick={() => setTab('vouchers')}>
          <i className="bi bi-ticket-perforated me-1" aria-hidden="true" />Mã giảm giá
        </button>
      </div>
      {tab === 'catalog' ? (
        <div className="card mb-4 overflow-hidden"><div className="table-responsive">
          <table className="table table-hover table-stack wide align-middle mb-0">
            <thead><tr><th>Dịch vụ</th><th>Danh mục</th><th className="text-end">Đơn giá</th><th className="text-end">Xử lý</th><th>Trạng thái</th><th><span className="visually-hidden">Thao tác</span></th></tr></thead>
            <tbody>
              {data.map((s) => (
                <tr key={s.id}>
                  <td data-label="Dịch vụ"><div className="d-flex align-items-center gap-3"><ServiceImage src={s.imageUrl} /><strong>{s.name}</strong></div></td>
                  <td data-label="Danh mục"><span className="tag">{s.category}</span></td>
                  <td data-label="Đơn giá" className="text-end fw-semibold tnum">
                    <div>{money(s.price)}/{s.unit}</div>
                    {s.priceEffectiveFrom && new Date(s.priceEffectiveFrom).getFullYear() > 2000 && <small className="text-secondary fw-normal">Áp dụng {new Date(s.priceEffectiveFrom).toLocaleDateString('vi-VN')}</small>}
                  </td>
                  <td data-label="Xử lý" className="text-end tnum">{s.estimatedHours} giờ</td>
                  <td data-label="Trạng thái"><span className={`pill ${s.isActive ? 'pill-success' : ''}`}>{s.isActive ? 'Đang cung cấp' : 'Ngừng'}</span></td>
                  <td className="text-end text-nowrap">
                    <div className="d-inline-flex gap-1 ms-auto">
                      <button type="button" className="btn btn-sm btn-ghost btn-icon" aria-label={`Sửa ${s.name}`} onClick={() => setEditing(s)}><i className="bi bi-pencil" /></button>
                      <button type="button" className="btn btn-sm btn-ghost btn-icon text-danger" aria-label={`Xóa ${s.name}`} onClick={() => remove(s)}><i className="bi bi-trash3" /></button>
                    </div>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div></div>
      ) : tab === 'vouchers' ? <VouchersTab /> : <ShopForm />}
      {editing && <Modal title={editing.id ? 'Sửa dịch vụ' : 'Thêm dịch vụ'} onClose={close}><ServiceForm initial={editing} categories={[...new Set(data.map((s) => s.category))]} onDone={done} onCancel={close} /></Modal>}
    </>
  )
}
