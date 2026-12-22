import { readFileSync } from 'node:fs'
import { expect, test } from '@playwright/test'
import { ACCOUNTS, login } from './helpers.js'

// Các thao tác trước đây mới kiểm qua API: tải ảnh, hoàn tiền, xuất CSV, gom tuyến.
const PNG = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==', 'base64')

const local = (d) => new Date(d.getTime() - d.getTimezoneOffset() * 60000).toISOString().slice(0, 19)
const at = (days, hour) => { const d = new Date(); d.setDate(d.getDate() + days); d.setHours(hour, 0, 0, 0); return local(d) }

async function apiAs(request, role) {
  const [email, password] = ACCOUNTS[role]
  const { token } = await (await request.post('/api/auth/login', { data: { email, password } })).json()
  const call = async (method, url, data) => {
    const r = await request.fetch(`/api${url}`, { method, data, headers: { Authorization: `Bearer ${token}` } })
    return { status: r.status(), body: await r.json().catch(() => null) }
  }
  return call
}

async function placeOrder(customer, note) {
  const services = (await customer('GET', '/services')).body
  const wash = services.find((s) => s.unit === 'kg')
  const r = await customer('POST', '/orders', {
    contactName: 'Khách E2E', phone: '0911222333', address: `${note}, Quận 3`, pickupAt: at(1, 9), deliveryAt: at(3, 9),
    paymentMethod: 'Cash', items: [{ serviceId: wash.id, quantity: 3 }],
  })
  expect(r.status).toBe(200)
  return r.body
}

test('OPS-UPLOAD-REFUND: NV tải ảnh mặt cân; admin hoàn tiền qua giao diện, doanh thu giảm đúng', async ({ browser, request }) => {
  const customer = await apiAs(request, 'customer')
  const admin = await apiAs(request, 'admin')
  const order = await placeOrder(customer, '7 Đường Ảnh Cân')

  const staff = await (await browser.newContext()).newPage()
  await login(staff, 'staff')
  await staff.goto(`/don-hang/${order.id}`)
  await staff.getByRole('button', { name: 'Đã lấy đồ' }).first().click()
  await staff.getByRole('dialog').getByRole('button', { name: 'Đã lấy đồ' }).click()
  await staff.getByPlaceholder('Số trên cân').fill('4')
  await staff.locator('input[type=file]').setInputFiles({ name: 'can.png', mimeType: 'image/png', buffer: PNG })
  await staff.getByRole('button', { name: /Gửi báo giá cho khách/ }).click()
  await expect(staff.getByText('Đã gửi báo giá, khách đã được thông báo.')).toBeVisible()

  // Ảnh lưu riêng tư: chủ đơn xem được, người chưa đăng nhập thì không; giao diện hiển thị ảnh thật
  const quoted = (await customer('GET', `/orders/${order.id}`)).body
  expect(quoted.scalePhotoUrl).toMatch(/^\/api\/orders\/\d+\/photo\/scale/)
  expect((await request.get(quoted.scalePhotoUrl)).status()).toBe(401)
  await staff.reload()
  const img = staff.getByAltText('Ảnh mặt cân')
  await expect(img).toBeVisible()
  await expect.poll(() => img.evaluate((el) => el.naturalWidth)).toBeGreaterThan(0)

  // Khách đồng ý, NV giặt, giao và thu tiền mặt (qua API vì đã có FLOW-01 kiểm trên giao diện)
  expect((await customer('POST', `/orders/${order.id}/decision`, { approve: true, amount: quoted.total })).status).toBe(200)
  const staffApi = await apiAs(request, 'staff')
  for (const status of ['Done', 'Delivering']) expect((await staffApi('POST', `/orders/${order.id}/status`, { status })).status).toBe(200)
  expect((await staffApi('POST', `/orders/${order.id}/complete-cash`, { amount: quoted.total })).status).toBe(200)

  const today = local(new Date()).slice(0, 10)
  const stats = async () => (await admin('GET', `/admin/stats?from=${today}&to=${today}`)).body
  const before = await stats()

  const page = await (await browser.newContext()).newPage()
  await login(page, 'admin')
  await page.goto(`/don-hang/${order.id}`)
  await page.getByRole('button', { name: 'Hoàn tiền' }).click()
  await page.locator('input[type=number][min="1000"]').fill('10000')
  await page.getByPlaceholder('Lý do hoàn tiền...').fill('Áo bị phai màu, hoàn một phần')
  await page.getByRole('button', { name: 'Xác nhận hoàn tiền' }).click()
  await expect(page.getByText('Đã ghi nhận hoàn tiền.')).toBeVisible()
  await page.reload()
  await expect(page.getByText(/Đã hoàn tiền 10\.000đ/)).toBeVisible()

  const after = await stats()
  expect(after.revenue).toBe(before.revenue - 10000)
  expect(after.refundTotal).toBe((before.refundTotal ?? 0) + 10000)
  const done = (await customer('GET', `/orders/${order.id}`)).body
  expect(done.paymentStatus).toBe('Paid')
  expect(done.refundAmount).toBe(10000)
  expect(done.history.some((h) => h.note.startsWith('[Hoàn tiền] Hoàn 10.000đ'))).toBe(true)

  // Hoàn vượt phần còn lại bị chặn; hoàn hết thì nút "Hoàn tiền" biến mất
  expect((await admin('POST', `/orders/${order.id}/refund`, { amount: done.total, note: 'Hoàn vượt' })).status).toBe(400)
  expect((await admin('POST', `/orders/${order.id}/refund`, { amount: done.total - 10000, note: 'Hoàn phần còn lại' })).status).toBe(200)
  await page.reload()
  await expect(page.getByRole('button', { name: 'Hoàn tiền' })).toHaveCount(0)
})

test('OPS-CSV: admin xuất báo cáo CSV, file có BOM UTF-8 và đủ các mục', async ({ page }) => {
  await login(page, 'admin')
  await page.goto('/quan-tri/thong-ke')
  const [download] = await Promise.all([page.waitForEvent('download'), page.getByRole('button', { name: /Xuất Excel/ }).click()])
  expect(download.suggestedFilename()).toMatch(/^bao-cao-washcare-\d{4}-\d{2}-\d{2}-\d{4}-\d{2}-\d{2}\.csv$/)
  const text = readFileSync(await download.path(), 'utf8')
  expect(text.charCodeAt(0)).toBe(0xfeff)
  for (const heading of ['"Doanh thu thực (đ)"', '"DOANH THU THEO NGÀY"', '"DOANH THU THEO DỊCH VỤ"']) expect(text).toContain(heading)
  const revenue = Number(text.split('\r\n').find((l) => l.startsWith('"Doanh thu thực')).split(',')[1].replaceAll('"', ''))
  expect(revenue).toBeGreaterThan(0)
})

test('OPS-BATCH: NV gom 2 đơn cùng tuyến, xác nhận lấy cả hai một lần', async ({ page, request }) => {
  const customer = await apiAs(request, 'customer')
  const a = await placeOrder(customer, '1 Đường Gom Tuyến A')
  const b = await placeOrder(customer, '2 Đường Gom Tuyến B')
  page.on('dialog', (d) => d.accept())
  await login(page, 'staff')
  await page.goto('/giao-nhan')
  // Tìm và chọn từng đơn: đơn đã chọn không được rơi khỏi chuyến khi đổi ô tìm kiếm
  for (const o of [a, b]) {
    await page.getByLabel('Tìm đơn giao nhận').fill(o.code)
    await page.getByLabel(`Chọn gom đơn ${o.code}`).check()
  }
  await page.getByLabel('Tìm đơn giao nhận').fill('')
  await page.getByRole('button', { name: /Đã lấy tất cả|Xác nhận đã lấy 2 đơn/ }).first().click()
  await page.getByRole('dialog').getByRole('button', { name: 'Đã lấy tất cả (2 đơn)' }).click()
  await expect(page.getByText('Đã xác nhận lấy 2 đơn.')).toBeVisible()
  for (const o of [a, b]) expect((await customer('GET', `/orders/${o.id}`)).body.status).toBe('Received')
})
