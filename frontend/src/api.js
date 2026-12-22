export const getToken = () => localStorage.getItem('token')

export async function api(path, { method = 'GET', body, headers: extra } = {}) {
  const token = getToken()
  const form = body instanceof FormData
  let res
  try {
    res = await fetch('/api' + path, {
      method,
      // FormData: để trình duyệt tự đặt Content-Type kèm boundary.
      headers: { ...(!form && { 'Content-Type': 'application/json' }), ...(token && { Authorization: `Bearer ${token}` }), ...extra },
      body: form ? body : body && JSON.stringify(body),
    })
  } catch {
    throw new Error('Không kết nối được WashCare. Hãy kiểm tra mạng rồi thử lại.')
  }
  const data = await res.json().catch(() => null)
  if (res.ok) return data
  if (res.status === 401 && token) window.dispatchEvent(new Event('session-expired'))
  const fallback = {
    401: 'Phiên đăng nhập đã hết, vui lòng đăng nhập lại.',
    403: 'Bạn không có quyền thực hiện thao tác này.',
    429: 'Bạn thao tác quá nhanh, hãy thử lại sau một phút.',
  }[res.status] ?? (res.status >= 500 ? 'Máy chủ WashCare đang gặp sự cố, vui lòng thử lại sau ít phút.' : null)
  throw new Error(data?.message ?? (data?.errors && Object.values(data.errors).flat()[0]) ?? fallback ?? `Lỗi ${res.status}`)
}

/** Thu nhỏ ảnh (ảnh chụp điện thoại thường rất nặng) rồi tải lên. */
export async function uploadImage(path, file) {
  const bitmap = await createImageBitmap(file).catch(() => { throw new Error('File này không phải ảnh đọc được.') })
  const scale = Math.min(1, 1200 / Math.max(bitmap.width, bitmap.height))
  const canvas = Object.assign(document.createElement('canvas'), { width: Math.round(bitmap.width * scale), height: Math.round(bitmap.height * scale) })
  const ctx = canvas.getContext('2d')
  ctx.fillStyle = '#fff' // ảnh PNG trong suốt không bị thành nền đen
  ctx.fillRect(0, 0, canvas.width, canvas.height)
  ctx.drawImage(bitmap, 0, 0, canvas.width, canvas.height)
  const blob = await new Promise((done) => canvas.toBlob(done, 'image/jpeg', 0.85))
  const body = new FormData()
  body.append('file', blob, 'anh.jpg')
  return api(path, { method: 'POST', body })
}
