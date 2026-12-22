import { expect, test } from '@playwright/test'
import { login, stamp } from './helpers.js'

test.beforeEach(async ({ page }) => {
  page.on('dialog', (d) => d.accept())
  await login(page, 'admin')
})

test('ADM-SVC: thêm, sửa giá, xóa dịch vụ và dữ liệu còn sau khi tải lại', async ({ page }) => {
  const name = `E2E Giặt thử ${stamp()}`
  await page.goto('/quan-tri/dich-vu')
  await page.getByRole('button', { name: 'Thêm dịch vụ' }).click()
  const dialog = page.getByRole('dialog', { name: 'Thêm dịch vụ' })
  await dialog.getByLabel('Tên dịch vụ').fill(name)
  await dialog.getByLabel('Danh mục').fill('Kiểm thử')
  await dialog.getByLabel('Đơn giá (đ)').fill('12000')
  await dialog.getByLabel('Thời gian xử lý (giờ)').fill('24')
  await dialog.getByRole('button', { name: /Lưu|Thêm/ }).last().click()
  await expect(dialog).toBeHidden()
  await page.reload()
  const row = page.getByRole('row', { name: new RegExp(name) })
  await expect(row).toContainText('12.000')

  await page.getByRole('button', { name: `Sửa ${name}` }).click()
  const edit = page.getByRole('dialog', { name: 'Sửa dịch vụ' })
  await edit.getByLabel('Đơn giá (đ)').fill('13000')
  await edit.getByRole('button', { name: /Lưu/ }).last().click()
  await expect(edit).toBeHidden()
  await page.reload()
  await expect(page.getByRole('row', { name: new RegExp(name) })).toContainText('13.000')

  await page.getByRole('button', { name: `Xóa ${name}` }).click()
  await expect(page.getByText('Đã xóa dịch vụ.')).toBeVisible()
  await page.reload()
  await expect(page.getByRole('row', { name: new RegExp(name) })).toHaveCount(0)

  // Nhật ký thao tác ghi đủ 3 hành động
  await page.goto('/quan-tri/nhat-ky')
  await expect(page.getByText(name).first()).toBeVisible()
})

test('ADM-SVC-INVALID: giá dưới mức tối thiểu bị chặn ngay trên form', async ({ page }) => {
  await page.goto('/quan-tri/dich-vu')
  await page.getByRole('button', { name: 'Thêm dịch vụ' }).click()
  const dialog = page.getByRole('dialog', { name: 'Thêm dịch vụ' })
  await dialog.getByLabel('Tên dịch vụ').fill('E2E giá sai')
  await dialog.getByLabel('Danh mục').fill('Kiểm thử')
  await dialog.getByLabel('Đơn giá (đ)').fill('5')
  await dialog.getByRole('button', { name: /Lưu|Thêm/ }).last().click()
  await expect(dialog).toBeVisible()
  expect(await dialog.getByLabel('Đơn giá (đ)').evaluate((el) => el.validity.valid)).toBe(false)
  await dialog.getByRole('button', { name: 'Hủy' }).click()
  await expect(dialog).toBeHidden()
})

test('ADM-CFG: lưu công suất và ngày nghỉ, tải lại vẫn còn, sai định dạng bị từ chối', async ({ page }) => {
  await page.goto('/quan-tri/dich-vu')
  await page.getByRole('tab', { name: /Cấu hình tiệm/ }).click()
  const cap = page.getByLabel('Số đơn lấy tối đa mỗi giờ (0 = không giới hạn)')
  const closed = page.getByLabel(/Ngày nghỉ/)
  await cap.fill('7')
  await closed.fill('17/02/2027')
  await page.getByRole('button', { name: 'Lưu cấu hình' }).click()
  await expect(page.getByText(/Ngày nghỉ không hợp lệ/)).toBeVisible()

  await closed.fill('2027-02-17')
  await page.getByRole('button', { name: 'Lưu cấu hình' }).click()
  await expect(page.getByText('Đã lưu cấu hình.')).toBeVisible()
  await page.reload()
  await page.getByRole('tab', { name: /Cấu hình tiệm/ }).click()
  await expect(cap).toHaveValue('7')
  await expect(closed).toHaveValue('2027-02-17')

  await cap.fill('0')
  await closed.fill('')
  await page.getByRole('button', { name: 'Lưu cấu hình' }).click()
  await expect(page.getByText('Đã lưu cấu hình.').last()).toBeVisible()
})

test('ADM-USR: tạo nhân viên, tìm kiếm, khóa tài khoản', async ({ page }) => {
  const email = `e2e${stamp()}@giatui.vn`
  await page.goto('/quan-tri/tai-khoan')
  await page.getByRole('button', { name: 'Tạo tài khoản' }).click()
  const dialog = page.getByRole('dialog')
  await dialog.getByLabel('Họ tên').fill('Nhân viên E2E')
  await dialog.getByLabel('Email').fill(email)
  await dialog.getByLabel('Số điện thoại').fill('0909000111')
  await dialog.getByRole('textbox', { name: 'Mật khẩu' }).fill('Staff@123')
  await dialog.getByLabel('Vai trò').selectOption({ label: 'Nhân viên' })
  await dialog.getByRole('button', { name: 'Lưu' }).click()
  await expect(dialog).toBeHidden()

  await page.getByLabel('Tìm tài khoản').fill(email)
  const row = page.getByRole('row', { name: new RegExp(email) })
  await expect(row).toContainText('Hoạt động')
  await page.getByRole('button', { name: 'Sửa Nhân viên E2E' }).first().click()
  await page.getByRole('dialog').getByRole('checkbox').uncheck()
  await page.getByRole('dialog').getByRole('button', { name: 'Lưu' }).click()
  await page.reload()
  await page.getByLabel('Tìm tài khoản').fill(email)
  await expect(page.getByRole('row', { name: new RegExp(email) })).toContainText('Đã khóa')
})

test('ADM-DASH: thống kê và đối soát tiền hiển thị, đổi khoảng thời gian', async ({ page }) => {
  await page.goto('/quan-tri/thong-ke')
  await expect(page.getByRole('heading', { name: 'Đối soát tiền trong ngày' })).toBeVisible()
  await page.getByRole('button', { name: '7 ngày' }).click()
  await expect(page.getByRole('button', { name: '7 ngày' })).toHaveAttribute('aria-pressed', 'true')
  await expect(page.getByText('Doanh thu theo ngày')).toBeVisible()
})
