import { expect, test } from '@playwright/test'
import { login } from './helpers.js'

// Luồng đầy đủ qua giao diện, mỗi vai trò một phiên trình duyệt riêng (như hai người dùng thật).
test.describe.configure({ timeout: 120_000 }) // 3 phiên trình duyệt, ~15 bước mỗi luồng
test('FLOW-01: khách đặt → NV lấy, cân, báo giá → khách đồng ý → NV giặt, giao, thu tiền → đối soát', async ({ browser }) => {
  const customer = await (await browser.newContext()).newPage()
  const staff = await (await browser.newContext()).newPage()
  for (const p of [customer, staff]) p.on('dialog', (d) => d.accept())

  await login(customer, 'customer')
  await customer.goto('/')
  await customer.getByRole('button', { name: /^Chọn Giặt sấy tiêu chuẩn/ }).first().click()
  await customer.goto('/dat-don')
  await customer.getByRole('textbox', { name: 'Địa chỉ' }).fill('12 Đường Luồng Đầy Đủ, Quận 3')
  await customer.getByRole('button', { name: /Xem lại & đặt đơn/ }).first().click()
  await customer.getByRole('button', { name: /Xác nhận đặt đơn/ }).click()
  await customer.waitForURL(/\/don-hang\/\d+/)
  const orderUrl = new URL(customer.url()).pathname

  await login(staff, 'staff')
  await staff.goto(orderUrl)
  const confirmStep = async (label) => {
    await staff.getByRole('button', { name: label }).first().click()
    await staff.getByRole('dialog').getByRole('button', { name: label }).click()
    await expect(staff.getByRole('dialog')).toBeHidden()
  }
  await confirmStep('Đã lấy đồ')
  await staff.getByPlaceholder('Số trên cân').fill('5')
  await staff.getByRole('button', { name: /Gửi báo giá cho khách/ }).click()
  await expect(staff.getByText('Đã gửi báo giá, khách đã được thông báo.')).toBeVisible()

  // Khách thấy báo giá mới (5 kg) và đồng ý
  await customer.reload()
  await customer.getByRole('button', { name: /Đồng ý, tiến hành giặt/ }).click()
  await expect(customer.getByText('Đang giặt').first()).toBeVisible()

  await staff.reload()
  await confirmStep('Đã giặt xong')
  await confirmStep('Bắt đầu đi giao')
  await staff.getByRole('button', { name: /Đã giao & thu tiền mặt/ }).click()
  await staff.getByRole('dialog').getByRole('button', { name: 'Đã giao & thu đủ tiền' }).click()
  await expect(staff.getByText('Hoàn thành').first()).toBeVisible()

  await customer.reload()
  await expect(customer.getByText('Hoàn thành').first()).toBeVisible()
  const code = (await customer.getByText(/GU\d{5}/).first().textContent()).match(/GU\d{5}/)[0]

  // Chủ tiệm thấy khoản thu tiền mặt của nhân viên trong sổ quỹ hôm nay
  const admin = await (await browser.newContext()).newPage()
  await login(admin, 'admin')
  await admin.goto('/quan-tri/thong-ke')
  await admin.getByText(/Chi tiết \d+ khoản thu/).click()
  await expect(admin.getByText(new RegExp(`${code} · Tiền mặt · Nhân viên`))).toBeVisible()
})

test('FLOW-02: khách từ chối báo giá → tiệm trả lại đồ, không thu tiền', async ({ browser }) => {
  const customer = await (await browser.newContext()).newPage()
  const staff = await (await browser.newContext()).newPage()
  for (const p of [customer, staff]) p.on('dialog', (d) => d.accept())
  await login(customer, 'customer')
  await customer.goto('/')
  await customer.getByRole('button', { name: /^Chọn Giặt sấy tiêu chuẩn/ }).first().click()
  await customer.goto('/dat-don')
  await customer.getByRole('textbox', { name: 'Địa chỉ' }).fill('5 Đường Từ Chối, Quận 5')
  await customer.getByRole('button', { name: /Xem lại & đặt đơn/ }).first().click()
  await customer.getByRole('button', { name: /Xác nhận đặt đơn/ }).click()
  await customer.waitForURL(/\/don-hang\/\d+/)

  await login(staff, 'staff')
  await staff.goto(new URL(customer.url()).pathname)
  await staff.getByRole('button', { name: 'Đã lấy đồ' }).first().click()
  await staff.getByRole('dialog').getByRole('button', { name: 'Đã lấy đồ' }).click()
  await staff.getByPlaceholder('Số trên cân').fill('9')
  await staff.getByRole('button', { name: /Gửi báo giá cho khách/ }).click()
  await expect(staff.getByText('Đã gửi báo giá, khách đã được thông báo.')).toBeVisible()

  await customer.reload()
  await customer.getByRole('button', { name: 'Không đồng ý, trả lại đồ' }).click()
  await customer.getByRole('button', { name: 'Xác nhận trả lại đồ' }).click()
  await expect(customer.getByText(/trả lại đồ/i).first()).toBeVisible()

  await staff.reload()
  await staff.getByRole('button', { name: 'Đã trả lại đồ cho khách' }).first().click()
  await staff.getByRole('dialog').getByRole('button', { name: 'Đã trả lại đồ cho khách' }).click()
  await customer.reload()
  await expect(customer.getByText('Đơn đã trả lại đồ cho khách (không giặt, không thu tiền).')).toBeVisible()
})
