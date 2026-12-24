import { useEffect, useRef, useState } from 'react'
import jsQR from 'jsqr'
import { Modal } from '../ui.jsx'

/** Trích xuất ID đơn hàng từ URL /don-hang/123 hoặc mã GU00123 / 123. */
function parseOrderId(raw = '') {
  const s = raw.trim()
  if (!s) return null
  const urlMatch = s.match(/\/don-hang\/(\d+)/i)
  if (urlMatch) return Number(urlMatch[1])
  const codeMatch = s.match(/^GU0*(\d+)$/i)
  if (codeMatch) return Number(codeMatch[1])
  if (/^\d+$/.test(s)) return Number(s)
  return null
}

export function QrScannerModal({ onFound, onClose }) {
  const videoRef = useRef(null)
  const canvasRef = useRef(null)
  const [camError, setCamError] = useState('')
  const [manual, setManual] = useState('')
  const [msg, setMsg] = useState('')

  useEffect(() => {
    let stream = null
    let timer = null
    let stopped = false

    const start = async () => {
      if (!navigator.mediaDevices?.getUserMedia) {
        setCamError('Trình duyệt này không hỗ trợ mở camera trực tiếp. Bạn có thể chọn ảnh mã QR hoặc nhập mã đơn bên dưới.')
        return
      }
      try {
        stream = await navigator.mediaDevices.getUserMedia({ video: { facingMode: 'environment' } })
        if (stopped) { stream.getTracks().forEach((t) => t.stop()); return }
        const video = videoRef.current
        if (!video) return
        video.srcObject = stream
        await video.play()
        timer = setInterval(() => {
          const canvas = canvasRef.current
          if (!video || !canvas || video.readyState < 2) return
          canvas.width = video.videoWidth
          canvas.height = video.videoHeight
          const ctx = canvas.getContext('2d', { willReadFrequently: true })
          if (!ctx) return
          ctx.drawImage(video, 0, 0, canvas.width, canvas.height)
          const img = ctx.getImageData(0, 0, canvas.width, canvas.height)
          const decoded = jsQR(img.data, img.width, img.height)
          if (decoded?.data) {
            const id = parseOrderId(decoded.data)
            if (id) {
              clearInterval(timer)
              onFound(id)
            } else {
              setMsg(`Mã QR không phải đơn WashCare: "${decoded.data}"`)
            }
          }
        }, 250)
      } catch {
        setCamError('Không mở được camera (chưa cấp quyền hoặc máy không có webcam). Bạn có thể chọn ảnh tem QR hoặc gõ mã đơn.')
      }
    }

    start()
    return () => {
      stopped = true
      if (timer) clearInterval(timer)
      if (stream) stream.getTracks().forEach((t) => t.stop())
    }
  }, [onFound])

  const scanFile = async (e) => {
    const file = e.target.files?.[0]
    e.target.value = ''
    if (!file) return
    try {
      const bitmap = await createImageBitmap(file)
      const canvas = document.createElement('canvas')
      canvas.width = bitmap.width
      canvas.height = bitmap.height
      const ctx = canvas.getContext('2d')
      ctx.drawImage(bitmap, 0, 0)
      const img = ctx.getImageData(0, 0, canvas.width, canvas.height)
      const decoded = jsQR(img.data, img.width, img.height)
      const id = decoded?.data ? parseOrderId(decoded.data) : null
      if (id) onFound(id)
      else setMsg('Không đọc được mã đơn WashCare từ ảnh này.')
    } catch {
      setMsg('Không đọc được tệp ảnh.')
    }
  }

  const openManual = (e) => {
    e.preventDefault()
    const id = parseOrderId(manual)
    if (!id) return setMsg('Nhập đúng mã đơn dạng GU00050 hoặc số thứ tự đơn.')
    onFound(id)
  }

  return (
    <Modal title="Quét mã QR tem túi đồ" onClose={onClose}>
      <p className="small text-secondary mb-3">Đưa camera vào mã QR in trên tem túi đồ hoặc hóa đơn để mở thẳng trang xử lý đơn hàng.</p>
      {camError ? (
        <div className="alert alert-warning small py-2 mb-3">{camError}</div>
      ) : (
        <div className="qr-video-box mb-3">
          <video ref={videoRef} playsInline muted className="qr-video" />
          <div className="qr-frame" aria-hidden="true" />
          <canvas ref={canvasRef} className="d-none" />
        </div>
      )}
      {msg && <div className="alert alert-danger small py-2 mb-3">{msg}</div>}
      <div className="d-flex flex-wrap gap-2 mb-3">
        <label className="btn btn-soft btn-sm flex-fill">
          <i className="bi bi-image" aria-hidden="true" />Chọn ảnh chứa mã QR
          <input type="file" className="visually-hidden" accept="image/*" onChange={scanFile} />
        </label>
      </div>
      <form className="d-flex gap-2 border-top pt-3" onSubmit={openManual}>
        <input
          className="form-control form-control-sm"
          placeholder="Hoặc nhập mã đơn nhanh (VD: GU00050)"
          aria-label="Nhập mã đơn thủ công"
          value={manual}
          onChange={(e) => setManual(e.target.value.toUpperCase())}
        />
        <button type="submit" className="btn btn-primary btn-sm text-nowrap">Mở đơn</button>
      </form>
    </Modal>
  )
}
