import { useState } from 'react'
import { dateTime, localInput } from '../../format.js'
import { useFetch } from '../../useFetch.js'

export function DeliveryTime({ order, busy, act }) {
  const [value, setValue] = useState(null)
  const canChange = ['Quoted', 'Washing', 'Done'].includes(order.status)
  if (value === null) {
    return <>{dateTime(order.deliveryAt)}{canChange && <button type="button" className="btn btn-link btn-sm p-0 ms-2 align-baseline" onClick={() => setValue(localInput(new Date(order.deliveryAt)))}>Đổi giờ</button>}</>
  }
  const save = async (e) => {
    e.preventDefault()
    if (await act(`/orders/${order.id}/delivery`, 'PUT', { deliveryAt: value }, 'Đã đổi giờ giao.')) setValue(null)
  }
  return (
    <form className="d-flex gap-2 mt-1" onSubmit={save}>
      <input type="datetime-local" className="form-control form-control-sm" aria-label="Giờ giao mới" required value={value} onChange={(e) => setValue(e.target.value)} />
      <button className="btn btn-primary btn-sm" disabled={busy}>Lưu</button>
      <button type="button" className="btn btn-ghost btn-sm" onClick={() => setValue(null)}>Hủy</button>
    </form>
  )
}

/** Đổi giờ lấy đồ khi tiệm chưa lấy; giờ giao tự dời theo (máy chủ kiểm tra giờ mở cửa và thời gian xử lý). */

export function PickupTime({ order, busy, act }) {
  const [value, setValue] = useState(null)
  const [min, setMin] = useState('')
  const open = () => { setMin(localInput(new Date(Date.now() + 3600000))); setValue(localInput(new Date(order.pickupAt))) }
  if (value === null) {
    return <>{dateTime(order.pickupAt)}{order.status === 'Pending' && <button type="button" className="btn btn-link btn-sm p-0 ms-2 align-baseline" onClick={open}>Đổi giờ lấy</button>}</>
  }
  const save = async (e) => {
    e.preventDefault()
    if (await act(`/orders/${order.id}/pickup`, 'PUT', { pickupAt: value }, 'Đã đổi giờ lấy đồ, giờ giao dời theo tương ứng.')) setValue(null)
  }
  return (
    <form className="mt-1" onSubmit={save}>
      <div className="d-flex gap-2">
        <input type="datetime-local" className="form-control form-control-sm" aria-label="Giờ lấy đồ mới" required min={min} value={value} onChange={(e) => setValue(e.target.value)} />
        <button className="btn btn-primary btn-sm" disabled={busy}>Lưu</button>
        <button type="button" className="btn btn-ghost btn-sm" onClick={() => setValue(null)}>Hủy</button>
      </div>
      <small className="text-secondary">Giờ giao sẽ dời theo cùng khoảng thời gian.</small>
    </form>
  )
}

/** Admin chọn nhân viên phụ trách chuyến; nhân viên được báo ngay. */

export function AssignStaff({ order, busy, act }) {
  const { data: staff } = useFetch('/admin/users?role=Staff')
  const [value, setValue] = useState('')
  if (['Completed', 'Cancelled', 'Returned'].includes(order.status) || !staff) return null
  const active = staff.filter((u) => u.isActive)
  return (
    <form className="d-grid gap-2 mb-3" onSubmit={(e) => { e.preventDefault(); act(`/orders/${order.id}/assign?staffId=${value}`, 'POST', undefined, 'Đã phân công, nhân viên đã được báo.') }}>
      <select className="form-select form-select-sm" aria-label="Phân công nhân viên" required value={value} onChange={(e) => setValue(e.target.value)}>
        <option value="">{order.assignedStaffName ? 'Đổi người phụ trách...' : 'Chọn nhân viên phụ trách...'}</option>
        {active.filter((u) => u.id !== order.assignedStaffId).map((u) => <option key={u.id} value={u.id}>{u.fullName}</option>)}
      </select>
      <button className="btn btn-soft btn-sm text-nowrap" disabled={busy || !value}>Phân công</button>
    </form>
  )
}

export function ReturnTime({ order, busy, act }) {
  const [value, setValue] = useState(null)
  const canChange = order.status === 'Returning'
  if (value === null) {
    return <>{order.returnAt ? dateTime(order.returnAt) : 'Chưa hẹn giờ'}{canChange && <button type="button" className="btn btn-link btn-sm p-0 ms-2 align-baseline" onClick={() => setValue(localInput(new Date(order.returnAt || Date.now() + 60 * 60000)))}>Đổi giờ trả</button>}</>
  }
  const save = async (e) => {
    e.preventDefault()
    if (await act(`/orders/${order.id}/return-time`, 'PUT', { returnAt: value }, 'Đã cập nhật giờ trả đồ.')) setValue(null)
  }
  return (
    <form className="d-flex gap-2 mt-1" onSubmit={save}>
      <input type="datetime-local" className="form-control form-control-sm" aria-label="Giờ trả đồ mới" required value={value} onChange={(e) => setValue(e.target.value)} />
      <button className="btn btn-primary btn-sm" disabled={busy}>Lưu</button>
      <button type="button" className="btn btn-ghost btn-sm" onClick={() => setValue(null)}>Hủy</button>
    </form>
  )
}
