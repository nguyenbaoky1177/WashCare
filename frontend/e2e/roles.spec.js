import { expect, test } from '@playwright/test'
import { login } from './helpers.js'

test('STF-SHIFT: nhân viên mở và đóng hộp Bàn giao ca', async ({ page }) => {
  await login(page, 'staff')
  await page.goto('/giao-nhan')
  await page.getByRole('button', { name: 'Bàn giao ca' }).click()
  const dialog = page.getByRole('dialog', { name: 'Bàn giao ca' })
  await expect(dialog).toContainText('Tiền mặt thu hôm nay')
  await dialog.getByRole('button', { name: 'Hủy' }).click()
  await expect(dialog).toBeHidden()
})

test('AUTH-GUARD: khách không vào được trang quản trị', async ({ page }) => {
  await login(page, 'customer')
  await page.goto('/quan-tri/dich-vu')
  await expect(page.getByRole('heading', { name: 'Dịch vụ & cấu hình tiệm' })).toHaveCount(0)
})

test('AUTH-BAD: sai mật khẩu báo lỗi rõ ràng, không đăng nhập', async ({ page }) => {
  await page.goto('/dang-nhap')
  await page.getByPlaceholder('ban@email.com').fill('khach@giatui.vn')
  await page.getByPlaceholder('Nhập mật khẩu').fill('sai-mat-khau')
  await page.getByRole('button', { name: 'Đăng nhập', exact: true }).click()
  await expect(page.getByText('Email hoặc mật khẩu không đúng.')).toBeVisible()
  await expect(page).toHaveURL(/dang-nhap/)
})

test('CUS-ORDER: khách chọn dịch vụ, đặt đơn qua giao diện, đơn hiện trong danh sách', async ({ page }) => {
  await login(page, 'customer')
  await page.goto('/')
  await page.getByRole('button', { name: /^Chọn Giặt sấy tiêu chuẩn/ }).first().click()
  await page.goto('/dat-don')
  await page.getByRole('textbox', { name: 'Địa chỉ' }).fill('99 Đường E2E, Quận 1')
  await page.getByRole('button', { name: /Xem lại & đặt đơn/ }).first().click()
  await page.getByRole('button', { name: /Xác nhận đặt đơn/ }).click()
  await expect(page).toHaveURL(/\/don-hang\/\d+/)
  const code = (await page.getByText(/GU\d{5}/).first().textContent()).match(/GU\d{5}/)[0]
  await page.goto('/don-hang')
  await expect(page.getByText(code).first()).toBeVisible()
})
