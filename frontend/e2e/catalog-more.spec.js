import { expect, test } from '@playwright/test'
import { ACCOUNTS, login, stamp } from './helpers.js'

// Phần còn lại của danh mục điểm tương tác Web (docs/audit/INTERACTIONS.csv): mỗi bài ghi rõ mã W... đã bấm.
const local = (d) => new Date(d.getTime() - d.getTimezoneOffset() * 60000).toISOString().slice(0, 16)
const at = (days, hour) => { const d = new Date(); d.setDate(d.getDate() + days); d.setHours(hour, 0, 0, 0); return local(d) }
// PNG 1x1 hợp lệ cho ô tải ảnh
const PNG = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==', 'base64')

async function apiAs(request, role) {
  const [email, password] = ACCOUNTS[role]
  const { token } = await (await request.post('/api/auth/login', { data: { email, password } })).json()
  return async (method, url, data, headers = {}) => {
    const r = await request.fetch(`/api${url}`, { method, data, headers: { Authorization: `Bearer ${token}`, ...headers } })
    return { status: r.status(), body: await r.json().catch(() => null) }
  }
}

async function placeOrder(request, phone = '0911222333') {
  const customer = await apiAs(request, 'customer')
  const wash = (await customer('GET', '/services')).body.find((s) => s.unit === 'kg')
  const r = await customer('POST', '/orders', {
    contactName: 'Khách E2E', phone, address: `${stamp()} Đường Danh Mục`, pickupAt: at(1, 9), deliveryAt: at(3, 9),
    paymentMethod: 'Cash', items: [{ serviceId: wash.id, quantity: 3 }],
  })
  expect(r.status).toBe(200)
  return { customer, order: r.body, wash }
}

async function moveTo(admin, id, statuses) {
  for (const status of statuses) {
    const { body } = await admin('GET', `/orders/${id}`)
    const r = await admin('POST', `/orders/${id}/status`, { status }, { 'If-Match': body.rowVersion })
    expect(r.status, `-> ${status}`).toBe(200)
  }
}

test('CAT-STAFF-PENDING: in phiếu, sửa số lượng, hủy các ô đổi giờ, hộp thoại chưa lấy được, hủy đơn', async ({ page, request }) => {
  const { order, wash } = await placeOrder(request)
  const admin = await apiAs(request, 'admin')
  await login(page, 'staff')
  await page.goto(`/don-hang/${order.id}`)

  await page.evaluate(() => { window.__printed = 0; window.print = () => { window.__printed++ } })
  await page.getByRole('button', { name: 'In phiếu' }).click()
  expect(await page.evaluate(() => window.__printed)).toBe(1)
  await expect(page.locator('a[href="tel:0911222333"]').first()).toBeVisible()

  const qty = page.getByLabel(`Số lượng ${wash.name}`)
  await page.getByRole('button', { name: 'Sửa số lượng' }).click()
  await qty.fill('4')
  await page.getByRole('button', { name: 'Hủy sửa' }).click()
  await expect(qty).toBeHidden()
  expect((await admin('GET', `/orders/${order.id}`)).body.items[0].quantity).toBe(3)
  await page.getByRole('button', { name: 'Sửa số lượng' }).click()
  await qty.fill('4')
  await page.getByRole('button', { name: 'Lưu số lượng' }).click()
  await expect(qty).toBeHidden()
  await page.reload()
  await expect(page.getByText('4 kg').first()).toBeVisible()
  expect((await admin('GET', `/orders/${order.id}`)).body.items[0].quantity).toBe(4)

  const before = (await admin('GET', `/orders/${order.id}`)).body
  await page.getByRole('button', { name: 'Đổi giờ lấy' }).click()
  await expect(page.getByLabel('Giờ lấy đồ mới')).toBeVisible()
  await page.getByRole('button', { name: 'Hủy', exact: true }).first().click()
  await expect(page.getByLabel('Giờ lấy đồ mới')).toBeHidden()
  const after = (await admin('GET', `/orders/${order.id}`)).body
  expect([after.pickupAt, after.deliveryAt]).toEqual([before.pickupAt, before.deliveryAt])

  await page.getByRole('button', { name: /^Chưa lấy được/ }).click()
  await expect(page.getByLabel('Lý do thất bại')).toBeVisible()
  await page.getByRole('button', { name: 'Quay lại' }).click()
  await expect(page.getByLabel('Lý do thất bại')).toBeHidden()
  await page.getByRole('button', { name: 'Đã lấy đồ' }).first().click()
  const dialog = page.getByRole('dialog')
  await expect(dialog.locator('a[href="tel:0911222333"]')).toBeVisible()
  await dialog.getByRole('button', { name: 'Hủy', exact: true }).click()
  await expect(dialog).toBeHidden()
  expect((await admin('GET', `/orders/${order.id}`)).body.status).toBe('Pending')

  page.once('dialog', (d) => d.accept())
  await page.getByRole('button', { name: 'Hủy đơn' }).click()
  await expect(page.getByText('Đã hủy').first()).toBeVisible()
  expect((await admin('GET', `/orders/${order.id}`)).body.status).toBe('Cancelled')
})

test('CAT-QUOTE-UI: cân kèm ảnh, báo giá lại, khách mở/đóng từ chối, đồng ý, xem QR, lịch sử, ảnh bàn giao', async ({ browser, request }) => {
  const { order } = await placeOrder(request)
  const admin = await apiAs(request, 'admin')
  await moveTo(admin, order.id, ['Received'])
  const staff = await (await browser.newContext()).newPage()
  const customer = await (await browser.newContext()).newPage()
  await login(staff, 'staff')
  await staff.goto(`/don-hang/${order.id}`)
  await staff.getByPlaceholder('Số trên cân').fill('5')
  await staff.getByPlaceholder('VD: 12').fill('12')
  await staff.getByPlaceholder(/áo trắng có vết ố/).fill('Áo trắng ố cổ')
  await staff.locator('input[type=file]').first().setInputFiles({ name: 'can.png', mimeType: 'image/png', buffer: PNG })
  await staff.getByRole('button', { name: /Gửi báo giá cho khách/ }).click()
  await expect(staff.getByText('Đã gửi báo giá, khách đã được thông báo.')).toBeVisible()
  let o = (await admin('GET', `/orders/${order.id}`)).body
  expect([o.status, o.items[0].quantity, o.itemCount]).toEqual(['Quoted', 5, 12])
  expect(JSON.stringify(o.history)).toContain('Kiểm tra đồ: Áo trắng ố cổ')
  expect(o.scalePhotoUrl).toBeTruthy()

  await staff.getByRole('button', { name: /Cân\/đếm lại, sửa báo giá/ }).click()
  await staff.getByPlaceholder('Số trên cân').fill('6')
  await staff.getByRole('button', { name: /Gửi lại báo giá/ }).click()
  await expect.poll(async () => (await admin('GET', `/orders/${order.id}`)).body.items[0].quantity).toBe(6)
  const due = (await admin('GET', `/orders/${order.id}`)).body.deliveryAt
  await staff.getByRole('button', { name: 'Đổi giờ', exact: true }).click()
  await expect(staff.getByLabel('Giờ giao mới')).toBeVisible()
  await staff.getByRole('button', { name: 'Hủy', exact: true }).first().click()
  await expect(staff.getByLabel('Giờ giao mới')).toBeHidden()
  expect((await admin('GET', `/orders/${order.id}`)).body.deliveryAt).toBe(due)

  await login(customer, 'customer')
  await customer.goto(`/don-hang/${order.id}`)
  await customer.getByRole('button', { name: 'Không đồng ý, trả lại đồ' }).click()
  const returnAt = customer.getByLabel('Thời gian trả lại đồ')
  await returnAt.fill('')
  await customer.locator('.btn-soft.btn-sm', { hasText: /giờ|Ngày|Chiều|Sáng|mai/i }).first().click()
  await expect(returnAt).not.toHaveValue('')
  await customer.getByRole('button', { name: 'Quay lại' }).click()
  await expect(returnAt).toBeHidden()
  expect((await admin('GET', `/orders/${order.id}`)).body.status).toBe('Quoted')
  await customer.getByRole('button', { name: /Đồng ý, tiến hành giặt/ }).click()
  await expect(customer.getByText('Đang giặt').first()).toBeVisible()
  await customer.getByRole('button', { name: 'Tôi muốn chuyển khoản' }).click()
  await expect(customer.getByAltText(/Mã QR chuyển khoản/)).toBeVisible()

  await customer.getByRole('button', { name: /Xem toàn bộ lịch sử/ }).click()
  await expect(customer.getByRole('button', { name: 'Thu gọn lịch sử' })).toBeVisible()
  await customer.getByRole('button', { name: 'Thu gọn lịch sử' }).click()
  await expect(customer.getByRole('button', { name: /Xem toàn bộ lịch sử/ })).toBeVisible()

  await moveTo(admin, order.id, ['Done', 'Delivering'])
  await staff.reload()
  await staff.locator('label', { hasText: 'Chụp / tải ảnh bàn giao' }).locator('input[type=file]').setInputFiles({ name: 'giao.png', mimeType: 'image/png', buffer: PNG })
  await expect(staff.getByText('Đổi ảnh bàn giao')).toBeVisible()
  o = (await admin('GET', `/orders/${order.id}`)).body
  expect(o.deliveryPhotoUrl).toBeTruthy()
})

test('CAT-TRIPS-CARD: nhận/bỏ nhận chuyến, liên kết gọi/chỉ đường, hộp thoại xác nhận và hủy, mở đơn', async ({ page, request }) => {
  const phone = `09${stamp().padStart(8, '1').slice(-8)}`
  const { order } = await placeOrder(request, phone)
  const admin = await apiAs(request, 'admin')
  await login(page, 'staff')
  await page.goto('/giao-nhan')
  await expect(page.locator('.card.h-100')).toHaveCount(60) // DB thử có hàng nghìn đơn mở: chỉ dựng 60 thẻ đầu
  await page.getByRole('button', { name: /^Xem thêm 60 chuyến/ }).click()
  await expect(page.locator('.card.h-100')).toHaveCount(120)
  // Gom tuyến chỉ chọn các thẻ đang hiện, không chọn hàng nghìn đơn bị ẩn.
  await page.getByRole('button', { name: 'Gom tuyến' }).click()
  await expect(page.getByText('Chuyến gom tuyến: 120 đơn')).toBeVisible()
  await page.getByRole('button', { name: 'Bỏ chọn' }).click()
  // Tìm kiếm chạy trên toàn bộ đơn: đơn vừa tạo (giờ lấy xa nhất) nằm ngoài 120 thẻ đầu vẫn tìm ra.
  await page.getByLabel('Tìm đơn giao nhận').fill(order.code)
  const card = page.locator('.card.h-100', { has: page.getByRole('link', { name: order.code }) })
  await expect(card).toBeVisible()
  await expect(card.getByRole('link', { name: 'Gọi' })).toHaveAttribute('href', `tel:${phone}`)
  await expect(card.getByRole('link', { name: 'Chỉ đường' })).toHaveAttribute('href', /google\.com\/maps\/dir\/.*destination=/)

  await card.getByRole('button', { name: 'Nhận' }).click()
  await expect(card.locator('button', { hasText: 'Của tôi' })).toBeVisible()
  expect((await admin('GET', `/orders/${order.id}`)).body.assignedStaffName).toBeTruthy()
  await card.locator('button', { hasText: 'Của tôi' }).click()
  await expect(card.getByRole('button', { name: 'Nhận' })).toBeVisible()
  expect((await admin('GET', `/orders/${order.id}`)).body.assignedStaffId).toBeNull()

  await card.locator('.btn-primary.w-100').click()
  const dialog = page.getByRole('dialog')
  await expect(dialog.locator(`a[href="tel:${phone}"]`)).toBeVisible()
  await dialog.getByRole('button', { name: 'Hủy', exact: true }).click()
  await expect(dialog).toBeHidden()
  expect((await admin('GET', `/orders/${order.id}`)).body.status).toBe('Pending')

  await card.getByRole('link', { name: order.code }).click()
  await expect(page).toHaveURL(new RegExp(`/don-hang/${order.id}$`))
})

test('CAT-HOME-LINKS: liên kết trang chủ khách/nhân viên, gợi ý, ẩn hiện mật khẩu, đóng thông báo nổi', async ({ page, request }) => {
  const { order } = await placeOrder(request)
  const admin = await apiAs(request, 'admin')
  await moveTo(admin, order.id, ['Received'])
  const { body } = await admin('GET', `/orders/${order.id}`)
  expect((await admin('PUT', `/orders/${order.id}/items`, [{ serviceId: body.items[0].serviceId, quantity: 4 }], { 'If-Match': body.rowVersion })).status).toBe(200)

  await page.goto('/dang-nhap')
  const pw = page.getByPlaceholder('Nhập mật khẩu')
  await pw.fill('abc')
  await page.getByRole('button', { name: 'Hiện mật khẩu' }).click()
  await expect(pw).toHaveAttribute('type', 'text')
  await page.getByRole('button', { name: 'Ẩn mật khẩu' }).click()
  await expect(pw).toHaveAttribute('type', 'password')

  await login(page, 'customer')
  await page.goto('/')
  await expect(page.locator('footer a[href^="tel:"]').first()).toHaveAttribute('href', /^tel:\d+/)
  // Đơn chờ duyệt giá đứng đầu danh sách đơn đang chạy, nút là 'Xác nhận giá'.
  await page.locator('.active-row').filter({ has: page.locator('.btn', { hasText: /^Xác nhận giá$/ }) }).first().click()
  await expect(page).toHaveURL(/\/don-hang\/\d+$/)
  await page.goto('/')
  await page.getByRole('link', { name: order.code }).first().click()
  await expect(page).toHaveURL(new RegExp(`/don-hang/${order.id}$`))
  await page.goto('/')
  await page.getByRole('link', { name: /^Tất cả đơn/ }).click()
  await expect(page).toHaveURL(/\/don-hang$/)

  await page.goto('/')
  await page.getByRole('link', { name: /Gợi ý cho tôi/ }).click()
  await expect(page).toHaveURL(/#goi-y$/)
  const chip = page.locator('#goi-y').locator('..').locator('button.chip').first()
  await chip.click()
  await expect(chip).toHaveAttribute('aria-pressed', 'true')
  const urgent = page.getByRole('switch').first()
  await urgent.check()
  await expect(urgent).toBeChecked()

  for (const i of [0, -1]) {
    await page.goto('/')
    await page.getByRole('link', { name: /^Đặt đơn ngay/ }).nth(i).click()
    await expect(page).toHaveURL(/\/dat-don|#bang-gia/)
  }


  // Thông báo nổi: thao tác có toast rồi bấm Đóng
  await page.goto(`/don-hang/${order.id}`)
  await page.getByRole('button', { name: /Đồng ý, tiến hành giặt/ }).click()
  const toastClose = page.locator('.toast, [role=status]').getByRole('button', { name: 'Đóng' }).first()
  await toastClose.click()
  await expect(toastClose).toBeHidden()

  await page.getByRole('button', { name: 'Đăng xuất' }).first().click()
  await expect(page.getByRole('link', { name: 'Đăng nhập' }).first()).toBeVisible()
  await login(page, 'staff')
  await page.goto('/')
  await page.getByRole('link', { name: /Vào trang xử lý đơn/ }).click()
  await expect(page).toHaveURL(/\/don-hang$/)
  await page.locator('table').getByRole('link', { name: /^Xử lý/ }).first().click()
  await expect(page).toHaveURL(/\/don-hang\/\d+$/)
})
