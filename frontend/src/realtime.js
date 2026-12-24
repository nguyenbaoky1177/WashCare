import { HubConnectionBuilder, LogLevel } from '@microsoft/signalr'
import { getToken } from './api.js'

// Kết nối SignalR dùng chung. Sự kiện chỉ là "gợi ý có thay đổi": trang nhận được thì tải lại từ API,
// nên mất sự kiện hay đến sai thứ tự không làm sai dữ liệu. Kết nối lại xong phát "resync" để tải lại toàn bộ.
const bus = new EventTarget()
let conn = null

export function on(event, handler) {
  const fn = (e) => handler(e.detail)
  bus.addEventListener(event, fn)
  return () => bus.removeEventListener(event, fn)
}
const emit = (event, detail) => bus.dispatchEvent(new CustomEvent(event, { detail }))

export function connect() {
  if (conn || !getToken()) return
  const c = new HubConnectionBuilder()
    .withUrl('/hubs/notify', { accessTokenFactory: () => getToken() ?? '' })
    .withAutomaticReconnect([0, 2000, 5000, 10000, 30000, 60000])
    .configureLogging(LogLevel.None)
    .build()
  for (const ev of ['order', 'chat', 'notification', 'notifications-read']) c.on(ev, (data) => emit(ev, data))
  c.onreconnected(() => emit('resync'))
  // Hết lượt thử lại tự động (mất mạng lâu): thử lại theo chu kỳ.
  c.onclose(() => { if (conn === c) setTimeout(() => conn === c && start(c), 30000) })
  conn = c
  start(c)
}

function start(c) {
  c.start().then(() => emit('resync')).catch(() => { if (conn === c) setTimeout(() => conn === c && start(c), 15000) })
}

export function disconnect() {
  const c = conn
  conn = null
  c?.stop()
}
