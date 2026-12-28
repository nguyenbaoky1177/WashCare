export const money = (n) => Number(n).toLocaleString('vi-VN') + 'đ'
export const dateTime = (s) => new Date(s).toLocaleString('vi-VN', { hour: '2-digit', minute: '2-digit', day: '2-digit', month: '2-digit', year: 'numeric' })
/** Date -> chuỗi cho input datetime-local theo giờ máy. */
export const localInput = (d) => new Date(d.getTime() - d.getTimezoneOffset() * 60000).toISOString().slice(0, 16)

export const FLOW = ['Pending', 'Received', 'Quoted', 'Washing', 'Done', 'Delivering', 'Completed']
// Màu trạng thái dùng chung với Mobile (mobile/lib/models/order_model.dart → statusColor).
/** Đơn đã dừng (hủy hoặc trả lại đồ): không còn giá tạm tính hay thao tác thanh toán. */
export const ENDED = ['Cancelled', 'Returning', 'Returned']

export const STATUS = {
  Pending: ['Chờ lấy đồ', 'secondary', 'hourglass-split'],
  Received: ['Đã lấy đồ', 'info', 'bag-check'],
  Quoted: ['Chờ xác nhận giá', 'warning', 'receipt'],
  Washing: ['Đang giặt', 'primary', 'droplet'],
  Done: ['Đã giặt xong', 'teal', 'stars'],
  Delivering: ['Đang giao', 'dark', 'truck'],
  Completed: ['Hoàn thành', 'success', 'check2-circle'],
  Returning: ['Đang trả đồ', 'danger', 'arrow-return-left'],
  Returned: ['Đã trả đồ', 'secondary', 'arrow-return-left'],
  Cancelled: ['Đã hủy', 'danger', 'x-circle'],
}
export const PAYMENT = {
  Unpaid: ['Chưa thanh toán', 'secondary'],
  PendingConfirm: ['Chờ xác nhận tiền', 'warning'],
  Paid: ['Đã thanh toán', 'success'],
}
export const METHOD = { Cash: 'Tiền mặt', Transfer: 'Chuyển khoản' }
export const ROLE = { Customer: 'Khách hàng', Staff: 'Nhân viên', Admin: 'Quản trị' }
/** Mức giảm của mã theo tạm tính hiện tại (cùng công thức Pricing.VoucherAmount ở máy chủ); warn: lý do mã chưa giảm. */
export function voucherAmount(v, subtotal, shipping = 0) {
  if (!v || subtotal <= 0) return { discount: 0, warn: '' }
  if (subtotal < v.minOrderSubtotal) return { discount: 0, warn: `Cần đơn từ ${money(v.minOrderSubtotal)} để áp dụng ${v.code}.` }
  if (v.discountType === 'FreeShip') return { discount: shipping, warn: shipping > 0 ? '' : `Đơn đã được miễn phí giao nhận, không cần mã ${v.code}.` }
  let discount = v.discountType === 'Percent' ? Math.round((subtotal * v.value) / 100) : v.value
  if (v.discountType === 'Percent' && v.maxDiscount > 0) discount = Math.min(discount, v.maxDiscount)
  return { discount: Math.min(discount, subtotal + shipping), warn: '' }
}
export const quantityStep = (unit) => (unit === 'kg' ? 0.1 : 1)
