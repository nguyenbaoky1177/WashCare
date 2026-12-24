import { useEffect, useState } from 'react'
import QRCode from 'qrcode'
import { dateTime, METHOD, money, PAYMENT } from '../../format.js'
import { Modal } from '../../ui.jsx'
import { useFetch } from '../../useFetch.js'

function esc(s = '') {
  return String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;')
}

export function PrintTicket({ order, onClose }) {
  const { data: shop } = useFetch('/settings')
  const [mode, setMode] = useState('invoice') // 'invoice' | 'tag'
  const [qrUrl, setQrUrl] = useState('')
  const orderLink = `${window.location.origin}/don-hang/${order.id}`

  useEffect(() => {
    QRCode.toDataURL(orderLink, { width: 180, margin: 1 })
      .then(setQrUrl)
      .catch(() => {})
  }, [orderLink])

  const shopName = shop?.shopName || 'WashCare'
  const shopPhone = shop?.shopPhone || ''
  const shopAddr = shop?.shopAddress || ''
  const totalKg = order.items.filter((i) => i.unit === 'kg').reduce((s, i) => s + i.quantity, 0)
  const totalPcs = order.itemCount || order.items.filter((i) => i.unit !== 'kg').reduce((s, i) => s + i.quantity, 0)

  const doPrint = () => {
    const w = window.open('', '_blank', 'width=440,height=720')
    if (!w) return window.print()
    const qrImg = qrUrl ? `<img src="${qrUrl}" alt="QR ${esc(order.code)}" style="width:128px;height:128px;display:block;margin:8px auto;" />` : ''
    const bodyHtml = mode === 'tag'
      ? `
        <div class="tag">
          <div class="shop">${esc(shopName)} · TEM TÚI ĐỒ</div>
          <div class="code">${esc(order.code)}</div>
          ${qrImg}
          <div class="hint">Quét mã để mở đơn hàng</div>
          <hr />
          <div class="row"><span>Khách hàng:</span><strong>${esc(order.contactName)}</strong></div>
          <div class="row"><span>Điện thoại:</span><strong>${esc(order.phone)}</strong></div>
          <div class="row"><span>Hẹn giao:</span><strong>${esc(dateTime(order.deliveryAt))}</strong></div>
          <div class="row"><span>Khối lượng:</span><strong>${totalKg > 0 ? `${totalKg} kg` : ''}${totalKg > 0 && totalPcs > 0 ? ' · ' : ''}${totalPcs > 0 ? `${totalPcs} món` : 'Chờ đếm'}</strong></div>
          <div class="svcs">${order.items.map((i) => `${esc(i.serviceName)} (${i.quantity} ${esc(i.unit)})`).join(' · ')}</div>
          ${order.note ? `<div class="note"><strong>Lưu ý:</strong> ${esc(order.note)}</div>` : ''}
        </div>`
      : `
        <div class="inv">
          <div class="center">
            <div class="brand">${esc(shopName)}</div>
            ${shopAddr ? `<div class="muted">${esc(shopAddr)}</div>` : ''}
            ${shopPhone ? `<div class="muted">Hotline: ${esc(shopPhone)}</div>` : ''}
            <h2>HÓA ĐƠN DỊCH VỤ</h2>
            <div class="code-sm">${esc(order.code)} · ${esc(dateTime(order.createdAt))}</div>
          </div>
          <hr />
          <div class="row"><span>Khách hàng:</span><strong>${esc(order.contactName)}</strong></div>
          <div class="row"><span>SĐT:</span><span>${esc(order.phone)}</span></div>
          <div class="row"><span>Địa chỉ:</span><span>${esc(order.address)}</span></div>
          <div class="row"><span>Hẹn giao:</span><span>${esc(dateTime(order.deliveryAt))}</span></div>
          <hr />
          <table>
            <thead><tr><th>Dịch vụ</th><th class="r">SL</th><th class="r">Tiền</th></tr></thead>
            <tbody>
              ${order.items.map((i) => `<tr><td>${esc(i.serviceName)}</td><td class="r">${i.quantity} ${esc(i.unit)}</td><td class="r">${esc(money(Math.round(i.unitPrice * i.quantity)))}</td></tr>`).join('')}
            </tbody>
          </table>
          <hr />
          <div class="row"><span>Tiền dịch vụ:</span><span>${esc(money(order.subtotal))}</span></div>
          <div class="row"><span>Phí giao nhận:</span><span>${esc(money(order.shippingFee))}</span></div>
          ${order.loyaltyDiscount > 0 ? `<div class="row"><span>Ưu đãi thân thiết:</span><span>-${esc(money(order.loyaltyDiscount))}</span></div>` : ''}
          ${order.voucherDiscount > 0 ? `<div class="row"><span>Mã giảm (${esc(order.voucherCode)}):</span><span>-${esc(money(order.voucherDiscount))}</span></div>` : ''}
          <div class="row total"><span>TỔNG CỘNG:</span><span>${esc(money(order.total))}</span></div>
          <div class="row"><span>Thanh toán:</span><span>${esc(METHOD[order.paymentMethod] ?? order.paymentMethod)} · ${esc(PAYMENT[order.paymentStatus]?.[0] ?? order.paymentStatus)}</span></div>
          <hr />
          <div class="center">
            ${qrImg}
            <div class="muted">Quét QR để theo dõi tiến độ đơn hàng</div>
            <div class="muted" style="margin-top:4px;">Cảm ơn quý khách đã tin dùng ${esc(shopName)}!</div>
          </div>
        </div>`

    w.document.write(`<!doctype html><html lang="vi"><head><meta charset="utf-8" /><title>${mode === 'tag' ? 'Tem túi đồ' : 'Hóa đơn'} ${esc(order.code)}</title>
      <style>
        body { font-family: 'Segoe UI', Arial, sans-serif; color: #111; margin: 0; padding: 14px; font-size: 13px; }
        .inv, .tag { max-width: 320px; margin: 0 auto; }
        .center { text-align: center; }
        .brand { font-size: 18px; font-weight: 800; }
        .shop { text-align: center; font-size: 11px; font-weight: 700; letter-spacing: .08em; text-transform: uppercase; }
        .code { text-align: center; font-size: 32px; font-weight: 900; letter-spacing: .04em; margin: 4px 0; }
        .code-sm { font-weight: 700; margin-top: 2px; }
        h2 { font-size: 15px; margin: 8px 0 2px; }
        .muted, .hint { font-size: 11px; color: #555; text-align: center; }
        hr { border: 0; border-top: 1px dashed #999; margin: 10px 0; }
        .row { display: flex; justify-content: space-between; gap: 8px; margin: 3px 0; }
        .row.total { font-size: 16px; font-weight: 800; margin-top: 6px; }
        table { width: 100%; border-collapse: collapse; }
        th, td { text-align: left; padding: 4px 2px; font-size: 12px; }
        .r { text-align: right; white-space: nowrap; }
        .svcs { margin-top: 8px; padding: 6px; background: #f3f4f6; border-radius: 6px; font-size: 12px; font-weight: 600; }
        .note { margin-top: 8px; padding: 6px; border: 1px solid #d97706; border-radius: 6px; font-size: 12px; }
        @media print { body { padding: 0; } }
      </style></head><body>${bodyHtml}</body></html>`)
    w.document.close()
    w.focus()
    setTimeout(() => w.print(), 250)
  }

  return (
    <Modal title={`In phiếu & tem QR · ${order.code}`} onClose={onClose}>
      <div className="chip-row mb-3" role="tablist" aria-label="Loại phiếu in">
        <button type="button" role="tab" aria-selected={mode === 'invoice'} aria-pressed={mode === 'invoice'} className="chip" onClick={() => setMode('invoice')}>
          <i className="bi bi-receipt me-1" aria-hidden="true" />Hóa đơn thanh toán
        </button>
        <button type="button" role="tab" aria-selected={mode === 'tag'} aria-pressed={mode === 'tag'} className="chip" onClick={() => setMode('tag')}>
          <i className="bi bi-qr-code me-1" aria-hidden="true" />Tem dán túi đồ (QR)
        </button>
      </div>

      <div className="print-preview mb-3">
        {mode === 'tag' ? (
          <div className="text-center">
            <div className="small text-uppercase fw-bold text-secondary">{shopName} · Tem dán túi đồ</div>
            <div className="display-6 fw-bold my-1 code">{order.code}</div>
            {qrUrl && <img src={qrUrl} alt={`QR ${order.code}`} className="print-qr my-2" />}
            <div className="small text-secondary mb-2">Quét QR bằng camera điện thoại để mở đơn ngay</div>
            <div className="text-start small border-top pt-2 d-grid gap-1">
              <div className="d-flex justify-content-between"><span className="text-secondary">Khách hàng</span><strong>{order.contactName} · {order.phone}</strong></div>
              <div className="d-flex justify-content-between"><span className="text-secondary">Hẹn giao</span><strong>{dateTime(order.deliveryAt)}</strong></div>
              <div className="d-flex justify-content-between"><span className="text-secondary">Khối lượng</span><strong>{totalKg > 0 ? `${totalKg} kg` : ''}{totalKg > 0 && totalPcs > 0 ? ' · ' : ''}{totalPcs > 0 ? `${totalPcs} món` : 'Chờ đếm'}</strong></div>
              <div className="mt-1 p-2 rounded-3 bg-light">{order.items.map((i) => `${i.serviceName} (${i.quantity} ${i.unit})`).join(' · ')}</div>
              {order.note && <div className="p-2 rounded-3 bg-warning bg-opacity-10 border border-warning-subtle"><strong>Ghi chú:</strong> {order.note}</div>}
            </div>
          </div>
        ) : (
          <div className="small">
            <div className="text-center mb-2">
              <strong className="fs-5 d-block">{shopName}</strong>
              {shopAddr && <div className="text-secondary">{shopAddr}</div>}
              {shopPhone && <div className="text-secondary">Hotline: {shopPhone}</div>}
              <div className="fw-bold mt-2">HÓA ĐƠN DỊCH VỤ · {order.code}</div>
            </div>
            <div className="border-top border-bottom py-2 my-2 d-grid gap-1">
              <div className="d-flex justify-content-between"><span className="text-secondary">Khách</span><strong>{order.contactName} ({order.phone})</strong></div>
              <div className="d-flex justify-content-between"><span className="text-secondary">Địa chỉ</span><span className="text-end">{order.address}</span></div>
            </div>
            <table className="table table-sm mb-2">
              <thead><tr><th>Dịch vụ</th><th className="text-end">SL</th><th className="text-end">Tiền</th></tr></thead>
              <tbody>
                {order.items.map((i) => (
                  <tr key={i.id}><td>{i.serviceName}</td><td className="text-end text-nowrap">{i.quantity} {i.unit}</td><td className="text-end tnum">{money(Math.round(i.unitPrice * i.quantity))}</td></tr>
                ))}
              </tbody>
            </table>
            <div className="d-grid gap-1 border-top pt-2">
              <div className="d-flex justify-content-between"><span className="text-secondary">Phí giao nhận</span><span className="tnum">{money(order.shippingFee)}</span></div>
              {order.loyaltyDiscount > 0 && <div className="d-flex justify-content-between text-success"><span>Ưu đãi thân thiết</span><span className="tnum">-{money(order.loyaltyDiscount)}</span></div>}
              {order.voucherDiscount > 0 && <div className="d-flex justify-content-between text-success"><span>Mã giảm ({order.voucherCode})</span><span className="tnum">-{money(order.voucherDiscount)}</span></div>}
              <div className="d-flex justify-content-between fw-bold fs-6 pt-1 border-top"><span>Tổng cộng</span><span className="tnum">{money(order.total)}</span></div>
            </div>
            {qrUrl && (
              <div className="text-center mt-2 pt-2 border-top">
                <img src={qrUrl} alt={`QR ${order.code}`} className="print-qr" />
                <div className="text-secondary mt-1">Quét QR để theo dõi đơn hàng</div>
              </div>
            )}
          </div>
        )}
      </div>

      <div className="d-flex justify-content-end gap-2">
        <button type="button" className="btn btn-ghost" onClick={onClose}>Đóng</button>
        <button type="button" className="btn btn-primary" onClick={doPrint}>
          <i className="bi bi-printer" aria-hidden="true" />In ngay ({mode === 'tag' ? 'Tem túi QR' : 'Hóa đơn'})
        </button>
      </div>
    </Modal>
  )
}
