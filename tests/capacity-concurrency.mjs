// Kiểm thử đồng thời giới hạn số đơn lấy mỗi giờ. Chạy trên backend KIỂM THỬ: BASE=http://localhost:5090 node tests/capacity-concurrency.mjs
// Mỗi vòng dùng một khung giờ riêng ở xa trong tương lai; cuối cùng trả cấu hình công suất về như cũ.
import assert from 'node:assert/strict'

const BASE = process.env.BASE ?? 'http://localhost:5090'
const LIMIT = 10

async function call(method, path, { token, body, headers = {} } = {}) {
  const res = await fetch(BASE + path, {
    method,
    headers: { 'Content-Type': 'application/json', ...(token && { Authorization: `Bearer ${token}` }), ...headers },
    body: body && JSON.stringify(body),
  })
  const text = await res.text()
  return { status: res.status, data: text.startsWith('{') || text.startsWith('[') ? JSON.parse(text) : text }
}
const ok = async (...a) => { const r = await call(...a); assert.equal(r.status, 200, `${a[0]} ${a[1]} -> ${r.status} ${JSON.stringify(r.data)}`); return r.data }
const login = async (email, password) => (await ok('POST', '/api/auth/login', { body: { email, password } })).token
const local = (d) => new Date(d.getTime() - d.getTimezoneOffset() * 60000).toISOString().slice(0, 19)

const admin = await login('admin@giatui.vn', 'Admin@123')
const customers = [await login('khach@giatui.vn', 'Khach@123'), await login('khach2.test@giatui.vn', 'Khach2@123')]
const original = await ok('GET', '/api/settings')
const closed = new Set((original.closedDates ?? '').split(/[\s,;]+/).filter(Boolean))
const setLimit = (n) => ok('PUT', '/api/settings', { token: admin, body: { ...original, maxPickupsPerHour: n } })
const wash = (await ok('GET', '/api/services')).find((s) => s.unit === 'kg' && s.estimatedHours === 24)

let dayOffset = 2 // mỗi vòng một ngày; giờ lấy chọn ngẫu nhiên để không trùng lần chạy trước
function freshSlot() {
  for (;;) {
    const d = new Date(); d.setDate(d.getDate() + dayOffset++); d.setHours(8 + Math.floor(Math.random() * 12), 0, 0, 0)
    if (!closed.has(local(d).slice(0, 10))) return d
  }
}
const body = (slot) => {
  const delivery = new Date(slot); delivery.setDate(delivery.getDate() + 2)
  return { contactName: 'Khách đồng thời', phone: '0911222333', address: '1 Đường Đồng Thời', pickupAt: local(slot), deliveryAt: local(delivery), paymentMethod: 'Cash', items: [{ serviceId: wash.id, quantity: 2 }] }
}
const create = (slot, i, key) => call('POST', '/api/orders', { token: customers[i % 2], body: body(slot), headers: key ? { 'Idempotency-Key': key } : {} })
const isFull = (r) => r.status === 400 && /kín lịch/.test(r.data.message ?? r.data)
const mine = []

const cancel = async (id) => { for (const t of customers) if ((await call('POST', `/api/orders/${id}/cancel`, { token: t, body: { reason: 'test đồng thời' } })).status === 200) return }

/** Tìm khung trống, lấp đến đúng LIMIT đơn (dừng khi bị từ chối vì kín), rồi hủy 1 đơn để còn đúng 1 chỗ. */
async function fillToNine() {
  for (;;) {
    const slot = freshSlot()
    const ids = []
    for (let i = 0; ; i++) {
      const r = await create(slot, i)
      if (isFull(r)) break
      assert.equal(r.status, 200, JSON.stringify(r.data))
      ids.push(r.data.id)
      assert.ok(ids.length <= LIMIT, 'lấp tuần tự đã vượt giới hạn')
    }
    if (ids.length === LIMIT) { await cancel(ids.pop()); mine.push(...ids); return { slot, ids } }
    for (const id of ids) await cancel(id) // khung đã có đơn khác: bỏ qua
  }
}
const results = []
try {
  await setLimit(LIMIT)

  // 9 đơn sẵn + N khách đặt cùng lúc: chỉ đúng 1 đơn lọt, khung không vượt 10
  for (const n of [2, 5, 10, 20]) {
    const { slot } = await fillToNine()
    const t = Date.now()
    const burst = await Promise.all(Array.from({ length: n }, (_, i) => create(slot, i)))
    const ms = Date.now() - t
    const won = burst.filter((r) => r.status === 200)
    const full = burst.filter(isFull)
    const other = burst.filter((r) => r.status !== 200 && !isFull(r))
    assert.equal(won.length, 1, `${n} khách: ${won.length} đơn lọt`)
    assert.equal(full.length, n - 1)
    assert.equal(other.length, 0, `lỗi khác: ${JSON.stringify(other.map((r) => [r.status, r.data]))}`)
    assert.ok(isFull(await create(slot, 0)), 'sau burst khung phải kín')
    mine.push(won[0].data.id)
    results.push(`9 đơn + ${n} khách đồng thời: 1 lọt, ${n - 1} báo kín, 0 lỗi khác (${ms} ms)`)
  }

  // Hủy giải phóng chỗ; đổi giờ ra khỏi khung giải phóng chỗ; đổi giờ vào khung kín bị từ chối
  {
    const { slot, ids } = await fillToNine()
    const last = await ok('POST', '/api/orders', { token: customers[0], body: body(slot) })
    assert.ok(isFull(await create(slot, 1)))
    const other = freshSlot()
    const outsider = await ok('POST', '/api/orders', { token: customers[0], body: body(other) })
    const moveIn = await call('PUT', `/api/orders/${outsider.id}/pickup`, { token: customers[0], body: { pickupAt: body(slot).pickupAt } })
    assert.ok(isFull(moveIn), 'đổi giờ vào khung kín phải bị từ chối')
    await ok('PUT', `/api/orders/${last.id}/pickup`, { token: customers[0], body: { pickupAt: body(other).pickupAt } })
    const refill = await create(slot, 1)
    assert.equal(refill.status, 200, 'đổi giờ ra phải giải phóng chỗ')
    mine.push(last.id, outsider.id, refill.data.id)
    results.push('Hủy và đổi giờ ra khỏi khung giải phóng chỗ; đổi giờ vào khung kín bị từ chối')

    // Đổi giờ và đặt mới tranh nhau chỗ cuối: chỉ một bên thắng
    await cancel(ids[0])
    const race = await Promise.all([
      call('PUT', `/api/orders/${outsider.id}/pickup`, { token: customers[0], body: { pickupAt: body(slot).pickupAt } }),
      ...Array.from({ length: 5 }, (_, i) => create(slot, i)),
    ])
    assert.equal(race.filter((r) => r.status === 200).length, 1, `đổi giờ + đặt mới: ${race.map((r) => r.status)}`)
    race.slice(1).filter((r) => r.status === 200).forEach((r) => mine.push(r.data.id))
    results.push('1 đổi giờ + 5 đặt mới tranh chỗ cuối: đúng 1 thành công')

    // Admin hạ công suất xuống 5 khi khung đang có 10: đơn cũ giữ nguyên, đơn mới bị từ chối; nâng lên 11 thì có thêm 1 chỗ
    await setLimit(5)
    assert.ok(isFull(await create(slot, 0)))
    await setLimit(11)
    const burst = await Promise.all(Array.from({ length: 6 }, (_, i) => create(slot, i)))
    assert.equal(burst.filter((r) => r.status === 200).length, 1)
    burst.filter((r) => r.status === 200).forEach((r) => mine.push(r.data.id))
    await setLimit(LIMIT)
    results.push('Hạ công suất 10→5: từ chối đơn mới; nâng lên 11 với 6 khách đồng thời: đúng 1 lọt')
  }

  // Cùng Idempotency-Key gửi 10 lần đồng thời (gửi lại sau mất mạng) vào khung còn 1 chỗ: 1 đơn, các lần sau trả lại đơn đó
  {
    const { slot } = await fillToNine()
    const key = `cap-${Date.now()}`
    const same = await Promise.all(Array.from({ length: 10 }, () => create(slot, 0, key)))
    assert.ok(same.every((r) => r.status === 200), `trùng khóa: ${JSON.stringify(same.map((r) => [r.status, r.data.message]))}`)
    assert.equal(new Set(same.map((r) => r.data.id)).size, 1)
    mine.push(same[0].data.id)
    assert.ok(isFull(await create(slot, 1)))
    results.push('10 request cùng Idempotency-Key vào chỗ cuối: 1 đơn, cả 10 nhận cùng mã đơn, khung kín đúng 10')
  }

  // Giới hạn 0 = không giới hạn: 20 đơn đồng thời đều được nhận
  {
    await setLimit(0)
    const slot = freshSlot()
    const burst = await Promise.all(Array.from({ length: 20 }, (_, i) => create(slot, i)))
    assert.ok(burst.every((r) => r.status === 200))
    burst.forEach((r) => mine.push(r.data.id))
    results.push('Giới hạn 0: 20 đơn đồng thời đều được nhận')
    // Không giới hạn thì không khóa khung giờ: hai bản cùng khóa có thể cùng ghi, unique index chặn bản sau.
    const key = `nolimit-${Date.now()}`
    const same = await Promise.all(Array.from({ length: 10 }, () => create(slot, 0, key)))
    assert.ok(same.every((r) => r.status === 200), `trùng khóa, không giới hạn: ${JSON.stringify(same.map((r) => [r.status, r.data.message]))}`)
    assert.equal(new Set(same.map((r) => r.data.id)).size, 1)
    mine.push(same[0].data.id)
    results.push('Giới hạn 0: 10 request cùng Idempotency-Key đồng thời chỉ tạo 1 đơn')
  }
} finally {
  await ok('PUT', '/api/settings', { token: admin, body: original })
  // Dọn: hủy các đơn thử còn chờ lấy để không chiếm khung giờ
  for (const id of mine) await cancel(id)
}
for (const r of results) console.log('PASS', r)
console.log(`OK - ${results.length} nhóm kiểm thử đồng thời đạt`)
