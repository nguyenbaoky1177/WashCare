import { expect, test } from '@playwright/test'
import { login } from './helpers.js'

const WIDTHS = [360, 390, 768, 1024, 1366, 1920]
const PAGES = {
  admin: ['/quan-tri/thong-ke', '/quan-tri/dich-vu', '/quan-tri/tai-khoan', '/quan-tri/nhat-ky', '/don-hang', '/giao-nhan'],
  customer: ['/', '/dat-don', '/don-hang', '/tai-khoan'],
}

for (const [role, paths] of Object.entries(PAGES)) {
  test(`RESP-${role}: không tràn ngang ở ${WIDTHS.join('/')}px`, async ({ page }) => {
    test.setTimeout(240_000) // 6 chiều rộng × nhiều trang
    await login(page, role)
    const problems = []
    for (const width of WIDTHS) {
      await page.setViewportSize({ width, height: 900 })
      for (const path of paths) {
        await page.goto(path)
        await page.waitForLoadState('networkidle')
        const over = await page.evaluate(() => document.documentElement.scrollWidth - window.innerWidth)
        if (over > 1) problems.push(`${path} @${width}px tràn ${over}px`)
      }
    }
    expect(problems).toEqual([])
  })
}
