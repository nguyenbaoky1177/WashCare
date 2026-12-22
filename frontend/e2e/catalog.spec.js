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

test('CAT-NAV: liên kết đầu/cuối trang, đăng nhập ↔ đăng ký ↔ quên mật khẩu, 404, menu màn hẹp', async ({ page }) => {
  await page.goto('/')
  await page.getByRole('link', { name: 'Đăng ký' }).first().click()
  await expect(page).toHaveURL(/\/dang-ky$/)
  await page.getByRole('main').getByRole('link', { name: 'Đăng nhập' }).click()
  await expect(page).toHaveURL(/\/dang-nhap$/)
  await page.getByRole('button', { name: 'Quên mật khẩu?' }).click()
  await page.getByRole('button', { name: '← Quay lại đăng nhập' }).click()
  await page.getByRole('main').getByRole('link', { name: 'Đăng ký' }).click()
  await expect(page).toHaveURL(/\/dang-ky$/)

  await page.goto('/')
  await page.getByRole('link', { name: 'Xem bảng giá' }).click()
  await expect(page).toHaveURL(/#bang-gia$/)
  const footer = page.getByRole('navigation', { name: 'Liên kết cuối trang' })
  // Chưa đăng nhập: vào đặt đơn thì được đưa tới đăng nhập
  await footer.getByRole('link', { name: 'Đặt đơn' }).click()
  await expect(page).toHaveURL(/\/dang-nhap$/)
  await footer.getByRole('link', { name: 'Dịch vụ & bảng giá' }).click()
  await expect(page).toHaveURL(/\/$/)

  await page.goto('/khong-ton-tai')
  await expect(page.getByText('404 · Không tìm thấy trang')).toBeVisible()
  await page.getByRole('link', { name: 'Về trang chủ' }).click()
  await expect(page).toHaveURL(/\/$/)

  // Màn hẹp: khách mở menu gập; quản trị mở và đóng thanh bên
  await page.setViewportSize({ width: 390, height: 844 })
  await page.getByRole('button', { name: 'Mở menu' }).click()
  await page.getByRole('link', { name: 'Dịch vụ', exact: true }).first().click()
  await expect(page).toHaveURL(/\/$/)
  await login(page, 'admin')
  await page.getByRole('button', { name: 'Mở menu' }).click()
  await page.getByRole('link', { name: 'Thống kê' }).click()
  await expect(page).toHaveURL(/\/quan-tri\/thong-ke$/)
  await page.getByRole('button', { name: 'Mở menu' }).click()
  // Chạm vào phần nền mờ lộ ra bên phải thanh bên
  await page.getByRole('button', { name: 'Đóng menu' }).click({ position: { x: 370, y: 400 } })
  await expect(page.getByRole('button', { name: 'Đóng menu' })).toHaveCount(0)
})

const PNG = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==', 'base64')

test('CAT-CHECKOUT: lọc/tìm dịch vụ, giỏ hàng, chỉnh số lượng, xem lại rồi quay lại sửa', async ({ page }) => {
  await login(page, 'customer')
  await page.goto('/')
  await page.getByRole('button', { name: 'Đồ gia dụng', exact: true }).click()
  await expect(page.getByRole('button', { name: 'Chọn Giặt sấy tiêu chuẩn' })).toHaveCount(0)
  await page.getByRole('button', { name: 'Tất cả', exact: true }).click()
  await page.getByLabel('Tìm dịch vụ').fill('gấu')
  await expect(page.getByRole('button', { name: 'Chọn Giặt gấu bông' })).toBeVisible()
  await page.getByRole('button', { name: 'Chọn Giặt gấu bông' }).click()
  await page.getByRole('button', { name: 'Bỏ chọn Giặt gấu bông' }).click()
  await page.getByLabel('Tìm dịch vụ').fill('')
  await page.getByRole('button', { name: 'Chọn Giặt sấy tiêu chuẩn' }).click()
  await page.getByRole('link', { name: 'Tiếp tục đặt đơn' }).click()
  await expect(page).toHaveURL(/\/dat-don$/)

  const qty = page.getByLabel('Số lượng Giặt sấy tiêu chuẩn')
  await page.locator('button.bag').nth(1).click()
  const bag = await qty.inputValue()
  await page.getByRole('button', { name: 'Tăng Giặt sấy tiêu chuẩn' }).click()
  await expect(qty).not.toHaveValue(bag)
  await page.getByRole('button', { name: 'Giảm Giặt sấy tiêu chuẩn' }).click()
  await expect(qty).toHaveValue(bag)
  await qty.fill('4')
  // Ô "lưu vào sổ" chỉ hiện khi địa chỉ chưa có trong sổ
  await page.getByRole('textbox', { name: 'Địa chỉ' }).fill('3 Đường Xem Lại, Quận 10')
  await page.locator('#save-addr').uncheck()
  await page.getByRole('radio').nth(1).check()
  await page.getByRole('button', { name: /Xem lại & đặt đơn/ }).first().click()
  await expect(page.getByText('3 Đường Xem Lại, Quận 10').first()).toBeVisible()
  await page.getByRole('button', { name: 'Quay lại sửa' }).click()
  await expect(qty).toHaveValue('4')
  await page.getByRole('button', { name: 'Bỏ Giặt sấy tiêu chuẩn' }).click()
  await expect(page.getByText('Bạn chưa chọn dịch vụ nào')).toBeVisible()
})

test('CAT-CUSTOMER-ORDERS: lọc đơn, làm mới, mở chi tiết, quay lại, đặt lại đơn cũ', async ({ page }) => {
  await login(page, 'customer')
  await page.goto('/don-hang')
  await page.getByRole('button', { name: /^Hoàn thành/ }).click()
  await page.getByRole('button', { name: 'Làm mới' }).click()
  await page.getByRole('link', { name: /Chi tiết/ }).first().click()
  await expect(page).toHaveURL(/\/don-hang\/\d+$/)
  await page.getByRole('button', { name: 'Đặt lại đơn này' }).click()
  await expect(page).toHaveURL(/\/dat-don$/)
  await expect(page.getByText('Dịch vụ đã chọn').first()).toBeVisible()
  await page.goto('/don-hang')
  await page.getByRole('link', { name: 'Đặt đơn mới' }).click()
  await expect(page).toHaveURL(/\/#bang-gia$/)
  await page.goBack()
  await page.getByRole('link', { name: /Chi tiết/ }).first().click()
  await page.getByRole('link', { name: 'Danh sách đơn' }).click()
  await expect(page).toHaveURL(/\/don-hang$/)
})

test('CAT-ADMIN-TOOLS: bộ lọc giao nhận, khoảng ngày thống kê, phân trang nhật ký, ảnh dịch vụ, chuông', async ({ page }) => {
  await login(page, 'admin')
  await page.goto('/giao-nhan')
  await page.getByRole('tab', { name: /Cân & báo giá/ }).click()
  await page.getByRole('tab', { name: /Đi lấy/ }).click()
  await page.getByRole('button', { name: 'Của tôi' }).click()
  await page.getByRole('button', { name: 'Của tôi' }).click()
  await page.getByRole('button', { name: /Quá hạn/ }).click()
  await page.getByLabel('Lọc theo khu vực').selectOption({ index: 1 })
  await page.getByRole('button', { name: 'Gom tuyến' }).click()
  await expect(page.getByRole('button', { name: 'Bỏ chọn' })).toBeVisible()
  await page.getByRole('button', { name: 'Bỏ chọn' }).click()
  await page.getByRole('button', { name: 'Làm mới' }).click()

  await page.goto('/quan-tri/thong-ke')
  await page.getByLabel('Từ ngày').fill('2026-12-01')
  await page.getByLabel('Đến ngày').fill('2026-12-22')
  await expect(page.getByText('Doanh thu theo ngày')).toBeVisible()
  await page.getByLabel('Ngày đối soát').fill('2026-12-21')
  await expect(page.getByRole('heading', { name: 'Đối soát tiền trong ngày' })).toBeVisible()

  await page.goto('/quan-tri/nhat-ky')
  await page.getByRole('button', { name: 'Sau' }).click()
  await expect(page.getByText(/Trang 2\//)).toBeVisible()
  await page.getByRole('button', { name: 'Trước' }).click()

  await page.goto('/quan-tri/dich-vu')
  await page.getByRole('tab', { name: /Cấu hình tiệm/ }).click()
  await page.getByRole('tab', { name: /Bảng giá dịch vụ/ }).click()
  await page.getByRole('button', { name: 'Thêm dịch vụ' }).click()
  const dialog = page.getByRole('dialog')
  await dialog.locator('input[type=file]').setInputFiles({ name: 'dv.png', mimeType: 'image/png', buffer: PNG })
  await expect(dialog.locator('img')).toBeVisible()
  await dialog.getByRole('button', { name: 'Bỏ ảnh' }).click()
  await expect(dialog.getByRole('button', { name: 'Bỏ ảnh' })).toHaveCount(0)
  await dialog.getByLabel('Đang cung cấp').uncheck()
  await dialog.getByRole('button', { name: 'Đóng' }).click()
  await expect(dialog).toHaveCount(0)

  await page.getByRole('button', { name: /^Thông báo/ }).click()
  await page.getByRole('button', { name: 'Xem thêm' }).click()
  // Thông báo gắn với đơn thì mở đúng đơn đó
  await page.locator('.bell-item').filter({ hasText: /GU\d{5}/ }).first().click()
  await expect(page).toHaveURL(/\/don-hang\/\d+$/)
})
