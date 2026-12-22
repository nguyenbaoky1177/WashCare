import { expect, test } from '@playwright/test'
import { ACCOUNTS, login, stamp } from './helpers.js'

// Các thao tác nhỏ trong danh mục điểm tương tác chưa có bài E2E riêng (docs/audit/INTERACTIONS.md).
const local = (d) => new Date(d.getTime() - d.getTimezoneOffset() * 60000).toISOString().slice(0, 16)
const at = (days, hour) => { const d = new Date(); d.setDate(d.getDate() + days); d.setHours(hour, 0, 0, 0); return local(d) }

async function apiAs(request, role) {
  const [email, password] = ACCOUNTS[role]
  const { token } = await (await request.post('/api/auth/login', { data: { email, password } })).json()
  return async (method, url, data) => {
    const r = await request.fetch(`/api${url}`, { method, data, headers: { Authorization: `Bearer ${token}` } })
    return { status: r.status(), body: await r.json().catch(() => null) }
  }
}

async function placeOrder(request, note) {
  const customer = await apiAs(request, 'customer')
  const wash = (await customer('GET', '/services')).body.find((s) => s.unit === 'kg')
  const r = await customer('POST', '/orders', {
    contactName: 'Khách E2E', phone: '0911222333', address: note, pickupAt: at(1, 9), deliveryAt: at(3, 9),
    paymentMethod: 'Cash', items: [{ serviceId: wash.id, quantity: 3 }],
  })
  expect(r.status).toBe(200)
  return { customer, order: r.body }
}

test('CAT-ACCOUNT: khách thêm/sửa/xóa địa chỉ, dùng chuông thông báo và đăng xuất', async ({ page }) => {
  page.on('dialog', (d) => d.accept())
  await login(page, 'customer')
  await page.goto('/tai-khoan')
  const addr = `${stamp()} Đường Sổ Địa Chỉ`
  await page.getByRole('button', { name: 'Thêm' }).click()
  const dialog = page.getByRole('dialog')
  await dialog.getByLabel('Địa chỉ', { exact: true }).fill(addr)
  await dialog.getByRole('button', { name: 'Lưu địa chỉ' }).click()
  await page.reload()
  await expect(page.getByText(addr)).toBeVisible()
  await page.getByRole('button', { name: `Sửa ${addr}` }).click()
  await dialog.getByLabel('Địa chỉ', { exact: true }).fill(`${addr} (đã sửa)`)
  await dialog.getByRole('button', { name: 'Lưu địa chỉ' }).click()
  await expect(page.getByText(`${addr} (đã sửa)`)).toBeVisible()
  await page.getByRole('button', { name: `Xóa ${addr} (đã sửa)` }).click()
  await expect(page.getByText(`${addr} (đã sửa)`)).toHaveCount(0)
  await page.reload()
  await expect(page.getByText(`${addr} (đã sửa)`)).toHaveCount(0)

  await page.getByRole('button', { name: /^Thông báo/ }).click()
  await page.getByRole('button', { name: 'Đánh dấu đã đọc hết' }).click()
  await expect(page.getByRole('button', { name: 'Thông báo', exact: true })).toBeVisible()
  await page.getByRole('button', { name: 'Đóng thông báo' }).click()

  await page.getByRole('button', { name: 'Đăng xuất' }).first().click()
  await expect(page.getByRole('link', { name: 'Đăng nhập' }).first()).toBeVisible()
})

test('CAT-SCHEDULE: admin đổi giờ lấy, phân công, rồi đổi giờ giao khi đồ đã ở tiệm', async ({ page, request }) => {
  const { customer, order } = await placeOrder(request, '5 Đường Đổi Lịch, Quận 1')
  // Admin: đổi lịch và phân công (nhân viên không thấy ô phân công)
  await login(page, 'admin')
  await page.goto(`/don-hang/${order.id}`)
  await page.getByRole('button', { name: 'Đổi giờ lấy' }).click()
  await page.getByLabel('Giờ lấy đồ mới').fill(at(2, 10))
  await page.getByRole('button', { name: 'Lưu' }).click()
  await expect.poll(async () => (await customer('GET', `/orders/${order.id}`)).body.pickupAt.slice(0, 16)).toBe(at(2, 10))
  const pick = page.getByLabel('Phân công nhân viên')
  const option = await pick.locator('option').nth(1).getAttribute('value')
  await pick.selectOption(option)
  await page.getByRole('button', { name: 'Phân công' }).click()
  await expect.poll(async () => String((await customer('GET', `/orders/${order.id}`)).body.assignedStaffId)).toBe(option)

  // Giờ giao chỉ đổi được khi đồ đã ở tiệm: lấy đồ + cân khác số khách khai để đơn chờ duyệt giá
  const staff = await apiAs(request, 'staff')
  expect((await staff('POST', `/orders/${order.id}/status`, { status: 'Received' })).status).toBe(200)
  expect((await staff('PUT', `/orders/${order.id}/items`, [{ serviceId: order.items[0].serviceId, quantity: 4 }])).status).toBe(200)
  await page.reload()
  await page.getByRole('button', { name: 'Đổi giờ', exact: true }).click()
  await page.getByLabel('Giờ giao mới').fill(at(5, 15))
  await page.getByRole('button', { name: 'Lưu' }).click()
  await expect.poll(async () => (await customer('GET', `/orders/${order.id}`)).body.deliveryAt.slice(0, 16)).toBe(at(5, 15))
})

test('CAT-AFTER: khách đánh giá và khiếu nại, admin giải quyết khiếu nại qua giao diện', async ({ browser, request }) => {
  const { customer, order } = await placeOrder(request, '9 Đường Hậu Mãi, Quận 5')
  const staff = await apiAs(request, 'staff')
  for (const status of ['Received']) expect((await staff('POST', `/orders/${order.id}/status`, { status })).status).toBe(200)
  expect((await staff('PUT', `/orders/${order.id}/items`, [{ serviceId: order.items[0].serviceId, quantity: 3 }])).status).toBe(200)
  const quoted = (await customer('GET', `/orders/${order.id}`)).body
  if (quoted.status === 'Quoted') expect((await customer('POST', `/orders/${order.id}/decision`, { approve: true, amount: quoted.total })).status).toBe(200)
  for (const status of ['Done', 'Delivering']) expect((await staff('POST', `/orders/${order.id}/status`, { status })).status).toBe(200)
  expect((await staff('POST', `/orders/${order.id}/complete-cash`, { amount: quoted.total })).status).toBe(200)

  const page = await (await browser.newContext()).newPage()
  await login(page, 'customer')
  await page.goto(`/don-hang/${order.id}`)
  await page.getByRole('button', { name: '4 sao' }).click()
  await page.getByPlaceholder('Góp ý thêm cho tiệm (không bắt buộc)...').fill('Giặt sạch, giao đúng giờ')
  await page.getByRole('button', { name: 'Gửi đánh giá' }).click()
  await expect.poll(async () => (await customer('GET', `/orders/${order.id}`)).body.rating).toBe(4)

  await page.getByRole('button', { name: /Báo thiếu đồ/ }).click()
  await page.locator('form select').first().selectOption({ index: 1 })
  await page.getByPlaceholder(/Mô tả chi tiết/).fill('Thiếu 1 áo sơ mi trắng')
  await page.getByRole('button', { name: 'Gửi khiếu nại' }).click()
  await expect.poll(async () => (await customer('GET', `/orders/${order.id}`)).body.complaintStatus).toBe('Open')

  const admin = await (await browser.newContext()).newPage()
  await login(admin, 'admin')
  await admin.goto(`/don-hang/${order.id}`)
  await admin.getByPlaceholder(/Đã đính lại nút/).fill('Đã tìm thấy áo, giao bổ sung')
  await admin.getByRole('button', { name: 'Xác nhận đã giải quyết' }).click()
  await expect.poll(async () => (await customer('GET', `/orders/${order.id}`)).body.complaintStatus).toBe('Resolved')
  await page.reload()
  await expect(page.getByText('Đã tìm thấy áo, giao bổ sung').first()).toBeVisible()
})

test('CAT-LISTS: tìm kiếm, lọc, phân trang ở Xử lý đơn, Nhật ký và Tài khoản', async ({ page }) => {
  await login(page, 'admin')
  await page.goto('/don-hang')
  await page.getByRole('button', { name: 'Sau' }).click()
  await expect(page.getByText(/Trang 2\//)).toBeVisible()
  await page.getByRole('button', { name: 'Trước' }).click()
  await expect(page.getByText(/Trang 1\//)).toBeVisible()
  await page.getByLabel('Tìm đơn').fill('GU11005')
  await expect(page.locator('tbody tr')).toHaveCount(1)
  await page.getByLabel('Lọc thanh toán').selectOption({ label: 'Chưa thanh toán' })
  await expect(page.getByText('Không có đơn khớp bộ lọc hiện tại.')).toBeVisible()

  await page.goto('/quan-tri/nhat-ky')
  await page.getByLabel('Tìm nhật ký').fill('Hoàn')
  await expect(page.locator('tbody tr').first()).toContainText(/Hoàn/)

  await page.goto('/quan-tri/tai-khoan')
  await page.getByLabel('Lọc vai trò').selectOption({ index: 2 })
  await page.getByLabel('Tìm tài khoản').fill('nhanvien@giatui.vn')
  await expect(page.locator('tbody tr')).toHaveCount(1)
})
