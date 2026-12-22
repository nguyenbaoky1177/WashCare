// Kiểm thử toàn bộ luồng qua API. Chạy khi web đang bật: node tests/smoke.mjs
// Lưu ý: tạo thêm 1 tài khoản, 3 đơn, 1 dịch vụ và vài ảnh thử trong database.
import assert from 'node:assert/strict'

const BASE = process.env.BASE ?? 'http://localhost:5080'

async function call(method, path, { token, body, expect = 200 } = {}) {
  const res = await fetch(BASE + path, {
    method,
    headers: { ...(!(body instanceof FormData) && { 'Content-Type': 'application/json' }), ...(token && { Authorization: `Bearer ${token}` }) },
    body: body instanceof FormData ? body : body && JSON.stringify(body),
  })
  const text = await res.text()
  assert.equal(res.status, expect, `${method} ${path} -> ${res.status} ${text}`)
  return text.startsWith('{') || text.startsWith('[') ? JSON.parse(text) : text
}

const upload = (bytes) => { const form = new FormData(); form.append('file', new Blob([bytes]), 'anh.png'); return form }
const png = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==', 'base64')
const login = async (email, password) => (await call('POST', '/api/auth/login', { body: { email, password } })).token
const local = (d) => new Date(d.getTime() - d.getTimezoneOffset() * 60000).toISOString().slice(0, 19)
const at = (days, hour) => { const d = new Date(); d.setDate(d.getDate() + days); d.setHours(hour, 0, 0, 0); return local(d) }

const admin = await login('admin@giatui.vn', 'Admin@123')
const staff = await login('nhanvien@giatui.vn', 'Staff@123')
const email = `test${Date.now()}@example.com`
const reg = await call('POST', '/api/auth/register', { body: { email, password: 'Test@123', fullName: 'Khách Test', phone: '0911222333', address: '1 Đường Test' } })
const cus = reg.token
assert.equal(reg.user.role, 'Customer')

const services = await call('GET', '/api/services')
const wash = services.find((s) => s.unit === 'kg' && s.estimatedHours === 24)
const order = (extra) => ({ contactName: 'Khách Test', phone: '0911222333', address: '1 Đường Test', pickupAt: at(1, 9), deliveryAt: at(3, 9), paymentMethod: 'Cash', items: [{ serviceId: wash.id, quantity: 2 }], ...extra })

// Kiểm tra dữ liệu đầu vào
await call('POST', '/api/orders', { body: order(), expect: 401 })
await call('POST', '/api/orders', { token: staff, body: order(), expect: 403 }) // nhân viên không tự đặt đơn
await call('POST', '/api/orders', { token: cus, body: order({ pickupAt: at(-1, 9) }), expect: 400 })
await call('POST', '/api/orders', { token: cus, body: order({ pickupAt: local(new Date(Date.now() + 10 * 60000)) }), expect: 400 }) // phải hẹn trước ít nhất 1 giờ
await call('POST', '/api/orders', { token: cus, body: order({ deliveryAt: at(1, 10) }), expect: 400 })
await call('POST', '/api/orders', { token: cus, body: order({ items: [{ serviceId: wash.id, quantity: -1 }] }), expect: 400 })
await call('POST', '/api/orders', { token: cus, body: order({ items: [] }), expect: 400 })
await call('POST', '/api/orders', { token: cus, body: order({ phone: '123' }), expect: 400 })

const o = await call('POST', '/api/orders', { token: cus, body: order({ deliveryAt: at(3, 21) }) }) // đúng 21:00 hợp lệ
const settings = await call('GET', '/api/settings')
assert.equal(o.total, wash.price * 2 + settings.shippingFee)

// Phân quyền: khách khác không xem được đơn, khách không được đổi trạng thái / vào trang admin
const other = await login('khach@giatui.vn', 'Khach@123')
await call('GET', `/api/orders/${o.id}`, { token: other, expect: 404 })
await call('POST', `/api/orders/${o.id}/status`, { token: cus, body: { status: 'Received' }, expect: 403 })
await call('GET', '/api/admin/stats', { token: staff, expect: 403 })
await call('GET', '/api/admin/users', { token: cus, expect: 403 })

// Quy trình xử lý đơn
await call('POST', `/api/orders/${o.id}/report-transfer`, { token: cus, expect: 400 })
await call('POST', `/api/orders/${o.id}/status`, { token: staff, body: { status: 'Washing' }, expect: 400 })
await call('POST', `/api/orders/${o.id}/status`, { token: staff, body: { status: 'Received' } })
await call('POST', `/api/orders/${o.id}/status`, { token: staff, body: { status: 'Washing' }, expect: 400 }) // chưa cân
await call('PUT', `/api/orders/${o.id}/items`, { token: staff, body: [], expect: 400 })
await call('POST', `/api/orders/${o.id}/scale-photo`, { token: cus, body: upload(png), expect: 403 })
await call('POST', `/api/orders/${o.id}/scale-photo`, { token: staff, body: upload('<script>'), expect: 400 })
const photo = await call('POST', `/api/orders/${o.id}/scale-photo`, { token: staff, body: upload(png) })
// Ảnh cân là ảnh riêng tư: phải đăng nhập (chủ đơn hoặc nhân viên) mới xem được
assert.equal((await fetch(BASE + photo.scalePhotoUrl)).status, 401)
assert.equal((await fetch(BASE + photo.scalePhotoUrl, { headers: { Authorization: `Bearer ${cus}` } })).headers.get('content-type'), 'image/png')
await call('GET', photo.scalePhotoUrl, { token: other, expect: 404 })
assert.equal(photo.needsWeighing, true)
await call('PUT', `/api/orders/${o.id}/items?inspection=${'x'.repeat(251)}`, { token: staff, body: [{ serviceId: wash.id, quantity: 12.5 }], expect: 400 })
const weighed = await call('PUT', `/api/orders/${o.id}/items?inspection=${encodeURIComponent('Áo có vết ố')}`, { token: staff, body: [{ serviceId: wash.id, quantity: 12.5 }] })
assert.ok(weighed.history.some((h) => h.note === 'Kiểm tra đồ: Áo có vết ố'))
// Khách được báo trên web; không thấy thao tác của chính mình (kể cả sau khi đổi tên) hay đơn người khác
await call('PUT', '/api/auth/me', { token: cus, body: { fullName: 'Khách Test Đổi Tên', phone: '0911222333', address: '1 Đường Test' } })
const notes = async (token) => (await call('GET', '/api/notifications?limit=50', { token })).items
assert.ok((await notes(staff)).some((n) => n.orderId === o.id && n.type === 'order.Placed')) // nhân viên được báo đơn mới
const updates = await notes(cus)
assert.ok(updates.some((n) => n.orderId === o.id && n.type === 'order.Quoted' && n.priority === 'Action'))
assert.ok(updates.every((n) => n.orderId === o.id && n.type !== 'order.Placed')) // không báo việc của chính mình
await call('GET', '/api/orders/trips', { token: cus, expect: 403 })
assert.equal(weighed.total, wash.price * 12.5) // vượt mức miễn phí giao nhận
assert.equal(weighed.needsWeighing, false)
assert.equal(weighed.status, 'Quoted') // chờ khách đồng ý giá
assert.equal(weighed.items[0].estimatedQuantity, 2) // giữ lại số khách ước tính để đối chiếu
const pay = { status: 'Paid', method: 'Transfer', amount: weighed.total }
const cash = { ...pay, method: 'Cash' }
await call('POST', `/api/orders/${o.id}/payment`, { token: staff, body: pay, expect: 400 }) // chưa bắt đầu giặt
await call('POST', `/api/orders/${o.id}/payment`, { token: staff, body: cash, expect: 400 })
await call('POST', `/api/orders/${o.id}/report-transfer`, { token: cus, expect: 400 })
await call('POST', `/api/orders/${o.id}/status`, { token: staff, body: { status: 'Washing' }, expect: 400 }) // phải chờ khách đồng ý
await call('POST', `/api/orders/${o.id}/cancel`, { token: cus, expect: 400 }) // đồ đã ở tiệm: khách từ chối báo giá thay vì hủy
await call('POST', `/api/orders/${o.id}/decision`, { token: other, body: { approve: true, amount: weighed.total }, expect: 404 })
await call('POST', `/api/orders/${o.id}/decision`, { token: cus, body: { approve: true, amount: o.total }, expect: 400 }) // giá cũ, tiệm đã cân lại
const approved = await call('POST', `/api/orders/${o.id}/decision`, { token: cus, body: { approve: true, amount: weighed.total } })
assert.equal(approved.status, 'Washing')
// Khách đã quyết định: thông báo "chờ xác nhận giá" không còn là việc cần làm.
assert.ok((await notes(cus)).filter((n) => n.orderId === o.id && n.type === 'order.Quoted').every((n) => n.read))
await call('POST', `/api/orders/${o.id}/decision`, { token: cus, body: { approve: false }, expect: 400 }) // đã giặt, không đổi ý được
await call('POST', `/api/orders/${o.id}/scale-photo`, { token: staff, body: upload(png), expect: 400 })
await call('POST', `/api/orders/${o.id}/payment`, { token: staff, body: cash, expect: 400 }) // tiền mặt chỉ thu khi giao
await call('POST', `/api/orders/${o.id}/payment`, { token: staff, body: { ...pay, amount: o.total }, expect: 400 }) // số tiền cũ
await call('POST', `/api/orders/${o.id}/payment`, { token: staff, body: { ...pay, status: 'Unpaid' }, expect: 400 }) // khách chưa báo chuyển
await call('POST', `/api/orders/${o.id}/payment`, { token: staff, body: { ...pay, status: 99 }, expect: 400 })
await call('POST', `/api/orders/${o.id}/payment`, { token: staff, body: { ...pay, status: '99' }, expect: 400 })
await call('POST', `/api/orders/${o.id}/report-transfer`, { token: staff, expect: 403 }) // nhân viên không báo chuyển khoản hộ
const reported = await call('POST', `/api/orders/${o.id}/report-transfer`, { token: cus })
assert.equal(reported.paymentStatus, 'PendingConfirm')
await call('PUT', `/api/orders/${o.id}/items`, { token: staff, body: [{ serviceId: wash.id, quantity: 1 }], expect: 400 })
for (const status of ['Done', 'Delivering']) await call('POST', `/api/orders/${o.id}/status`, { token: staff, body: { status } })
await call('POST', `/api/orders/${o.id}/payment`, { token: staff, body: cash, expect: 400 }) // đang PendingConfirm không được thu tiền mặt
await call('POST', `/api/orders/${o.id}/status`, { token: staff, body: { status: 'Completed' }, expect: 400 })
const before = await call('GET', '/api/admin/stats', { token: admin })
await call('POST', `/api/orders/${o.id}/payment`, { token: staff, body: pay })
// Sổ quỹ ghi đúng người thu (đối soát cuối ngày) và chỉ admin xem được
const cashbook = await call('GET', '/api/admin/cashbook', { token: admin })
assert.equal(cashbook.payments.find((x) => x.id === o.id).paidByName, 'Nhân viên Lan')
await call('GET', '/api/admin/cashbook', { token: staff, expect: 403 })
const done = await call('POST', `/api/orders/${o.id}/status`, { token: staff, body: { status: 'Completed' } })
assert.equal(done.history.at(-1).status, 'Completed')
const after = await call('GET', '/api/admin/stats', { token: admin })
assert.equal(after.revenue - before.revenue, done.total)

// Tiền mặt: thu lúc giao đồ rồi mới hoàn thành
const c = await call('POST', '/api/orders', { token: cus, body: order() })
const step = (status, expect) => call('POST', `/api/orders/${c.id}/status`, { token: staff, body: { status }, expect })
await step('Received')
const cw = await call('PUT', `/api/orders/${c.id}/items`, { token: staff, body: [{ serviceId: wash.id, quantity: 3 }] })
await call('POST', `/api/orders/${c.id}/decision`, { token: staff, body: { approve: true, amount: cw.total } }) // khách đồng ý qua điện thoại
for (const status of ['Done', 'Delivering']) await step(status)
// Khách vắng nhà: đơn quay về chờ giao lại, khách đổi giờ giao
await call('POST', `/api/orders/${c.id}/delivery-failed`, { token: cus, body: { note: 'x' }, expect: 403 })
await call('POST', `/api/orders/${c.id}/delivery-failed`, { token: staff, body: { note: '' }, expect: 400 })
const failed = await call('POST', `/api/orders/${c.id}/delivery-failed`, { token: staff, body: { note: 'Khách vắng nhà' } })
assert.equal(failed.status, 'Done')
assert.ok((await call('GET', '/api/orders/trips', { token: staff })).find((t) => t.id === c.id).redeliver)
assert.ok((await notes(cus)).some((n) => n.orderId === c.id && n.type === 'order.DeliveryFailed'))
await call('PUT', `/api/orders/${c.id}/delivery`, { token: cus, body: { deliveryAt: at(2, 22) }, expect: 400 }) // ngoài giờ
await call('PUT', `/api/orders/${c.id}/delivery`, { token: cus, body: { deliveryAt: at(-1, 9) }, expect: 400 })
assert.equal((await call('PUT', `/api/orders/${c.id}/delivery`, { token: cus, body: { deliveryAt: at(2, 18) } })).deliveryAt, at(2, 18))
await step('Delivering')
await call('PUT', `/api/orders/${c.id}/delivery`, { token: cus, body: { deliveryAt: at(3, 18) }, expect: 400 }) // đang giao
const trip = (await call('GET', '/api/orders/trips', { token: staff })).find((t) => t.id === c.id)
assert.equal(trip.address, '1 Đường Test')
const collected = await call('POST', `/api/orders/${c.id}/payment`, { token: staff, body: { status: 'Paid', method: 'Cash', amount: cw.total } })
assert.equal(collected.paymentMethod, 'Cash')
await step('Completed')
assert.ok(!(await call('GET', '/api/orders/trips', { token: staff })).some((t) => t.id === c.id))

// Đơn không tính ký: đếm đúng thì giặt luôn, đếm khác thì chờ khách xác nhận
const shoe = services.find((s) => s.unit === 'đôi')
const pair = (q) => call('POST', '/api/orders', { token: cus, body: order({ deliveryAt: at(4, 9), items: [{ serviceId: shoe.id, quantity: q }] }) })
const p1 = await pair(1)
await call('POST', `/api/orders/${p1.id}/status`, { token: staff, body: { status: 'Received' } })
assert.equal((await call('PUT', `/api/orders/${p1.id}/items`, { token: staff, body: [{ serviceId: shoe.id, quantity: 1 }] })).status, 'Washing')
const p2 = await pair(1)
await call('POST', `/api/orders/${p2.id}/status`, { token: staff, body: { status: 'Received' } })
assert.equal((await call('PUT', `/api/orders/${p2.id}/items`, { token: staff, body: [{ serviceId: shoe.id, quantity: 2 }] })).status, 'Quoted')

// Khách hủy đơn mới
const o2 = await call('POST', '/api/orders', { token: cus, body: order() })
assert.equal((await call('POST', `/api/orders/${o2.id}/cancel`, { token: cus })).status, 'Cancelled')

// Khách không đồng ý báo giá: tiệm trả lại đồ rồi đóng đơn, không thu tiền
const r = await call('POST', '/api/orders', { token: cus, body: order() })
await call('POST', `/api/orders/${r.id}/status`, { token: staff, body: { status: 'Received' } })
await call('POST', `/api/orders/${r.id}/status`, { token: staff, body: { status: 'Quoted' }, expect: 400 }) // phải nhập cân
await call('POST', `/api/orders/${r.id}/decision`, { token: cus, body: { approve: true }, expect: 400 }) // chưa có báo giá
const rq = await call('PUT', `/api/orders/${r.id}/items`, { token: staff, body: [{ serviceId: wash.id, quantity: 6 }] })
const rejected = await call('POST', `/api/orders/${r.id}/decision`, { token: cus, body: { approve: false, note: 'Giá cao', amount: rq.total } })
assert.equal(rejected.status, 'Returning')
assert.ok(rejected.history.at(-1).note.includes('Giá cao'))
await call('POST', `/api/orders/${r.id}/report-transfer`, { token: cus, expect: 400 })
await call('POST', `/api/orders/${r.id}/status`, { token: staff, body: { status: 'Washing' }, expect: 400 })
await call('POST', `/api/orders/${r.id}/status`, { token: staff, body: { status: 'Cancelled' }, expect: 400 }) // đồ đang trả thì không hủy thẳng
assert.equal((await call('POST', `/api/orders/${r.id}/status`, { token: staff, body: { status: 'Returned' } })).status, 'Returned')

// Tiệm không nhận giặt sau khi kiểm tra: cũng trả lại đồ
const n = await call('POST', '/api/orders', { token: cus, body: order() })
await call('POST', `/api/orders/${n.id}/status`, { token: staff, body: { status: 'Cancelled' }, expect: 400 }) // hủy qua nút hủy
await call('POST', `/api/orders/${n.id}/status`, { token: staff, body: { status: 'Received' } })
await call('POST', `/api/orders/${n.id}/cancel`, { token: cus, expect: 400 })
assert.equal((await call('POST', `/api/orders/${n.id}/cancel?reason=${encodeURIComponent('Đồ rách nặng')}`, { token: staff })).status, 'Returning')

// Tìm kiếm và phân trang
const found = await call('GET', `/api/orders?q=${o.code}`, { token: staff })
assert.equal(found.items[0].id, o.id)
const foundUser = await call('GET', `/api/admin/users?q=${encodeURIComponent(`  ${email}  `)}`, { token: admin })
assert.equal(foundUser.length, 1)
const mine = await call('GET', '/api/orders', { token: cus })
assert.equal(mine.total, 7)

// Quản lý dịch vụ
const body = { name: 'DV thử', category: 'Test', unit: 'cái', price: 5000, estimatedHours: 5, isActive: true }
await call('POST', '/api/services', { token: staff, body, expect: 403 })
await call('POST', '/api/services/image', { token: staff, body: upload(png), expect: 403 })
await call('POST', '/api/services/image', { token: admin, body: upload('khong phai anh'), expect: 400 })
const { url } = await call('POST', '/api/services/image', { token: admin, body: upload(png) })
await call('POST', '/api/services', { token: admin, body: { ...body, imageUrl: 'https://example.com/a.png' }, expect: 400 })
const created = await call('POST', '/api/services', { token: admin, body: { ...body, imageUrl: url } })
assert.equal(created.imageUrl, url)
await call('PUT', `/api/services/${created.id}`, { token: admin, body: { ...body, price: -1 }, expect: 400 })
await call('DELETE', `/api/services/${created.id}`, { token: admin })

// Bấm đặt đơn nhiều lần cùng lúc (cùng Idempotency-Key): chỉ tạo 1 đơn, không lỗi 500
const idem = { Authorization: `Bearer ${cus}`, 'Content-Type': 'application/json', 'Idempotency-Key': `smoke-${Date.now()}` }
const burst = await Promise.all([1, 2, 3].map(() => fetch(BASE + '/api/orders', { method: 'POST', headers: idem, body: JSON.stringify(order()) })))
assert.deepEqual(burst.map((x) => x.status), [200, 200, 200])
assert.equal(new Set(await Promise.all(burst.map(async (x) => (await x.json()).id))).size, 1)

// Giờ gửi kèm múi giờ UTC ("Z") được đổi về giờ tiệm
const z = new Date(); z.setDate(z.getDate() + 1); z.setHours(9, 0, 0, 0)
const zo = await call('POST', '/api/orders', { token: cus, body: order({ pickupAt: z.toISOString(), deliveryAt: new Date(z.getTime() + 48 * 3600000).toISOString() }) })
assert.equal(zo.pickupAt, at(1, 9))

// Gom tuyến không được đưa đơn đang giao về "đã giặt xong" (phải ghi lý do giao thất bại)
const bo = await pair(1)
await call('POST', `/api/orders/${bo.id}/status`, { token: staff, body: { status: 'Received' } })
await call('PUT', `/api/orders/${bo.id}/items`, { token: staff, body: [{ serviceId: shoe.id, quantity: 1 }] })
for (const status of ['Done', 'Delivering']) await call('POST', `/api/orders/${bo.id}/status`, { token: staff, body: { status } })
await call('POST', '/api/orders/batch-status', { token: staff, body: { orderIds: [bo.id], status: 'Done' }, expect: 400 })

// Thông báo: đọc một / đọc tất cả, số chưa đọc lưu trên DB (đồng bộ mọi thiết bị)
const inbox = await call('GET', '/api/notifications', { token: cus })
assert.ok(inbox.unread > 0)
const afterOne = await call('POST', `/api/notifications/${inbox.items[0].id}/read`, { token: cus })
assert.equal(afterOne.unread, inbox.unread - 1)
await call('POST', `/api/notifications/${inbox.items[0].id}/read`, { token: other }) // không đụng được thông báo người khác
assert.equal((await call('POST', '/api/notifications/read-all', { token: cus })).unread, 0)
assert.equal((await call('GET', '/api/notifications', { token: cus })).unread, 0)
const page2 = await call('GET', `/api/notifications?limit=2&before=${inbox.items[1].id}`, { token: cus })
assert.ok(page2.items.every((n) => n.id < inbox.items[1].id))
await call('POST', '/api/devices', { token: cus, body: { token: 'short' }, expect: 400 })
await call('POST', '/api/devices', { token: cus, body: { token: 'fcm-test-token-0123456789', platform: 'android' } })
await call('POST', '/api/devices', { token: other, body: { token: 'fcm-test-token-0123456789', platform: 'android' } }) // đổi tài khoản trên cùng máy
await call('POST', '/api/devices/remove', { token: other, body: { token: 'fcm-test-token-0123456789' } })

// Sổ địa chỉ theo tài khoản: mặc định duy nhất, chống trùng, tách biệt giữa khách, không đổi địa chỉ đơn cũ
const addr = (fullAddress, extra) => ({ recipientName: 'Khách Test', phone: '0911222333', fullAddress, ...extra })
let book = await call('POST', '/api/addresses', { token: cus, body: addr('12 Lê Lợi, Q1') })
assert.equal(book[0].isDefault, true) // địa chỉ đầu tiên là mặc định
await call('POST', '/api/addresses', { token: cus, body: addr('  12  lê lợi, q1 ') , expect: 400 }) // trùng
await call('POST', '/api/addresses', { token: cus, body: addr('x'), expect: 400 })
book = await call('POST', '/api/addresses', { token: cus, body: addr('99 Hai Bà Trưng, Q3', { label: 'Công ty', isDefault: true }) })
assert.deepEqual(book.map((a) => a.isDefault), [true, false])
assert.equal(book[0].label, 'Công ty')
assert.deepEqual(await call('GET', '/api/addresses', { token: other }).then((l) => l.some((a) => a.fullAddress.includes('Hai Bà Trưng'))), false)
await call('PUT', `/api/addresses/${book[0].id}`, { token: other, body: addr('hack address'), expect: 404 })
await call('DELETE', `/api/addresses/${book[0].id}`, { token: other }) // không xóa được của người khác
assert.equal((await call('GET', '/api/addresses', { token: cus })).length, 2)
const ao = await call('POST', '/api/orders', { token: cus, body: order({ address: book[0].fullAddress }) })
book = await call('PUT', `/api/addresses/${book[0].id}`, { token: cus, body: addr('100 Hai Bà Trưng, Q3', { isDefault: false }) })
assert.equal(book.filter((a) => a.isDefault).length, 1) // không bỏ được mặc định khi chưa chọn cái khác
assert.equal((await call('GET', `/api/orders/${ao.id}`, { token: cus })).address, '99 Hai Bà Trưng, Q3')
const imp = await call('POST', '/api/addresses/import', { token: cus, body: [addr('12 Lê Lợi, Q1'), addr('5 Nguyễn Huệ, Q1', { isDefault: true })] })
assert.equal(imp.added, 1)
assert.equal(imp.items.filter((a) => a.isDefault).length, 1)
const def = imp.items.find((a) => a.isDefault)
book = await call('DELETE', `/api/addresses/${def.id}`, { token: cus })
assert.equal(book.length, 2)
assert.equal(book.filter((a) => a.isDefault).length, 1) // xóa mặc định thì chọn địa chỉ khác làm mặc định
assert.equal((await call('POST', `/api/addresses/${book[1].id}/default`, { token: cus }))[0].id, book[1].id)

// Khách đổi giờ lấy đồ khi đơn còn chờ: kiểm tra giờ tiệm, đủ giờ xử lý; nhân viên được báo
await call('PUT', `/api/orders/${ao.id}/pickup`, { token: cus, body: { pickupAt: at(2, 22) }, expect: 400 })
await call('PUT', `/api/orders/${ao.id}/pickup`, { token: cus, body: { pickupAt: at(2, 10), deliveryAt: at(2, 20) }, expect: 400 }) // không đủ 24 giờ
await call('PUT', `/api/orders/${ao.id}/pickup`, { token: other, body: { pickupAt: at(2, 10) }, expect: 404 })
const moved = await call('PUT', `/api/orders/${ao.id}/pickup`, { token: cus, body: { pickupAt: at(2, 10) } })
assert.equal(moved.pickupAt, at(2, 10))
assert.equal(moved.deliveryAt, at(4, 10)) // giờ giao dời theo cùng khoảng
assert.ok((await notes(staff)).some((n) => n.orderId === ao.id && n.type === 'order.CustomerRescheduled'))

// Admin phân công nhân viên; nhân viên nhận thông báo; nhân viên không tự điều chuyển cho người khác; có nhật ký
const tmpStaff = await call('POST', '/api/admin/users', { token: admin, body: { email: `nhanvien.tam.${Date.now()}@example.com`, password: 'Staff@123', fullName: 'NV Tạm', phone: '0911000111', role: 'Staff' } })
await call('POST', `/api/orders/${ao.id}/assign?staffId=${tmpStaff.id}`, { token: staff, expect: 403 })
assert.equal((await call('POST', `/api/orders/${ao.id}/assign?staffId=${tmpStaff.id}`, { token: admin })).assignedStaffId, tmpStaff.id)
const tmpToken = await login(tmpStaff.email, 'Staff@123')
assert.ok((await notes(tmpToken)).some((n) => n.orderId === ao.id && n.type === 'order.Assigned'))
await call('PUT', `/api/orders/${ao.id}/pickup`, { token: cus, body: { pickupAt: at(2, 11) } })
assert.ok((await notes(tmpToken)).some((n) => n.orderId === ao.id && n.type === 'order.CustomerRescheduled')) // chỉ báo người phụ trách
// Khóa nhân viên còn đơn: đơn được trả về hàng chờ phân công, admin được báo
await call('PUT', `/api/admin/users/${tmpStaff.id}`, { token: admin, body: { role: 'Staff', isActive: false } })
assert.equal((await call('GET', `/api/orders/${ao.id}`, { token: staff })).assignedStaffId, null)
const audit = await call('GET', `/api/admin/audit?q=${encodeURIComponent(tmpStaff.email)}`, { token: admin })
assert.ok(audit.items.some((a) => a.action === 'user.update' && a.detail.includes('bỏ phân công 1 đơn')))
assert.ok(audit.items.every((a) => !/Staff@123/.test(a.detail))) // không ghi mật khẩu
await call('GET', '/api/admin/audit', { token: staff, expect: 403 })

// OTP đặt lại mật khẩu: sai 5 lần thì mã bị hủy (có SINK: đọc mã từ email thật gửi qua SMTP cục bộ)
const SINK = process.env.SINK
const otp = async (fp) => {
  if (fp.demoCode) return fp.demoCode
  const mail = await (await fetch(`${SINK}/last?to=${encodeURIComponent(email)}`)).json()
  const raw = mail.body.split('\n\n').slice(1).join('')
  const text = /base64/i.test(mail.body) ? Buffer.from(raw.replace(/\s/g, ''), 'base64').toString('utf8') : raw
  return text.match(/\b\d{6}\b/)[0]
}
const fp = await call('POST', '/api/auth/forgot-password', { body: { email } })
if (SINK) assert.equal(fp.demoCode, undefined) // có SMTP thì không bao giờ trả mã về client
fp.demoCode = await otp(fp)
for (let i = 0; i < 4; i++) await call('POST', '/api/auth/reset-password', { body: { email, code: fp.demoCode === '000000' ? '111111' : '000000', newPassword: 'Test@123' }, expect: 400 })
const locked = await call('POST', '/api/auth/reset-password', { body: { email, code: '000000' === fp.demoCode ? '111111' : '000000', newPassword: 'Test@123' }, expect: 400 })
assert.match(locked.message, /quá 5 lần/)
await call('POST', '/api/auth/reset-password', { body: { email, code: fp.demoCode, newPassword: 'Test@123' }, expect: 400 }) // mã đúng cũng không dùng được nữa
// Yêu cầu mã mới; bấm gửi lại ngay không tạo thêm mã (chống spam); mã đúng đổi được mật khẩu
const fp2 = await call('POST', '/api/auth/forgot-password', { body: { email } })
const code2 = await otp(fp2)
assert.notEqual(code2, fp.demoCode)
assert.equal((await call('POST', '/api/auth/forgot-password', { body: { email } })).demoCode, undefined)
await call('POST', '/api/auth/reset-password', { body: { email, code: code2, newPassword: 'Test@456' } })
await call('POST', '/api/auth/reset-password', { body: { email, code: code2, newPassword: 'Test@789' }, expect: 400 }) // mã chỉ dùng 1 lần
await login(email, 'Test@456')

// Khóa tài khoản có hiệu lực ngay với token cũ
await call('PUT', `/api/admin/users/${reg.user.id}`, { token: admin, body: { role: 'Customer', isActive: false } })
await call('GET', '/api/orders', { token: cus, expect: 401 })
await call('POST', '/api/auth/login', { body: { email, password: 'Test@456' }, expect: 400 })

// Gợi ý gói giặt
const tip = await call('POST', '/api/suggest', { body: { itemType: 'giày', material: 'da' } })
assert.ok(services.find((s) => s.id === tip.suggestions[0].serviceId).tags.includes('da'))

// Công suất lấy đồ: khung đầy thì từ chối và gợi ý khung trống; bàn giao ca trả chuyến về hàng chờ
{
  const cus = await login('khach@giatui.vn', 'Khach@123') // phiên khách test ở trên đã bị thu hồi khi đổi mật khẩu
  const cfg = await call('GET', '/api/settings')
  await call('PUT', '/api/settings', { token: admin, body: { ...cfg, maxPickupsPerHour: 1 } })
  try {
    const first = await call('POST', '/api/orders', { token: cus, body: order({ pickupAt: at(6, 7), deliveryAt: at(8, 9) }) })
    const full = await call('POST', '/api/orders', { token: cus, body: order({ pickupAt: at(6, 7), deliveryAt: at(8, 9) }), expect: 400 })
    assert.match(full.message, /kín lịch/)
    await call('POST', `/api/orders/${first.id}/assign`, { token: staff })
    const shift = await call('GET', '/api/shift', { token: staff })
    assert.ok(shift.open.some((x) => x.id === first.id))
    const handed = await call('POST', '/api/shift/handover', { token: staff, body: { note: 'ca sáng' } })
    assert.ok(handed.codes.includes(first.code))
    assert.equal((await call('GET', `/api/orders/${first.id}`, { token: admin })).assignedStaffName, '')
    await call('GET', '/api/shift', { token: cus, expect: 403 })
    await call('POST', `/api/orders/${first.id}/cancel`, { token: cus, body: { reason: 'smoke' } })
  } finally {
    await call('PUT', '/api/settings', { token: admin, body: { ...cfg, maxPickupsPerHour: 0 } })
  }
}

await call('GET', '/api/khong-co', { expect: 404 })
console.log(`OK - tất cả kiểm tra đạt (gợi ý dùng nguồn: ${tip.source})`)
