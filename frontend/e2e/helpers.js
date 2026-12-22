export const ACCOUNTS = {
  admin: ['admin@giatui.vn', 'Admin@123'],
  staff: ['nhanvien@giatui.vn', 'Staff@123'],
  customer: ['khach@giatui.vn', 'Khach@123'],
}

export async function login(page, role) {
  const [email, password] = ACCOUNTS[role]
  await page.goto('/dang-nhap')
  await page.getByPlaceholder('ban@email.com').fill(email)
  await page.getByPlaceholder('Nhập mật khẩu').fill(password)
  await page.getByRole('button', { name: 'Đăng nhập', exact: true }).click()
  await page.waitForURL((url) => !url.pathname.startsWith('/dang-nhap'))
}

export const stamp = () => Date.now().toString().slice(-7)
