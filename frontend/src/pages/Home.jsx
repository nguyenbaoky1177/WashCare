import { useEffect, useState } from 'react'
import { Link, useLocation } from 'react-router-dom'
import { api } from '../api.js'
import { useApp } from '../app-context.js'
import { dateTime, FLOW, money, STATUS } from '../format.js'
import { Empty, Field, Form, Loading, ServiceImage, StatusBadge } from '../ui.jsx'
import { useFetch } from '../useFetch.js'

const ITEM_TYPES = ['quần áo', 'sơ mi', 'vest', 'áo dài', 'đầm', 'áo khoác', 'giày', 'chăn mền', 'rèm', 'gấu bông']
const MATERIALS = ['cotton', 'jean', 'kaki', 'polyester', 'lụa', 'len', 'dạ', 'voan', 'nhung', 'vải', 'da', 'da lộn']

const HOW = [
  ['basket2', 'Chọn dịch vụ', 'Chọn gói giặt và cỡ túi ước chừng.'],
  ['calendar-check', 'Hẹn giờ, tiệm đến lấy', 'Mang về tiệm cân, kiểm tra, báo giá để bạn xác nhận.'],
  ['arrow-repeat', 'Theo dõi tiến độ', 'Đã nhận, đang giặt, đã xong, đang giao.'],
  ['house-check', 'Nhận đồ sạch', 'Thanh toán tiền mặt hoặc chuyển khoản.'],
]

function Hero({ services, shop, staff }) {
  const stats = [
    [services.length, 'dịch vụ giặt ủi'],
    services.length && [money(Math.min(...services.map((s) => s.price))), 'giá thấp nhất'],
    services.length && [`${Math.min(...services.map((s) => s.estimatedHours))} giờ`, 'xử lý nhanh nhất'],
  ].filter(Boolean)
  return (
    <section className="hero">
      <div className="hero-grid" />
      <div className="row g-5 align-items-center">
        <div className="col-lg-7">
          <span className="hero-tag mb-4"><i className="bi bi-truck" aria-hidden="true" />{shop?.freeShipFrom > 0 ? `Miễn phí giao nhận cho đơn từ ${money(shop.freeShipFrom)}` : 'Thu gom và giao trả tận nơi'}</span>
          <h1 className="mb-3">Giặt sạch, thơm lâu,<br /><span className="grad-text">giao tận cửa nhà.</span></h1>
          <p className="lead mb-4">Đặt online trong vài phút, hẹn giờ thu gom và giao trả, theo dõi từng bước xử lý đơn hàng.</p>
          <div className="d-flex flex-wrap gap-3">
            {staff
              ? <Link className="btn btn-accent btn-lg" to="/don-hang">Vào trang xử lý đơn<i className="bi bi-arrow-right" aria-hidden="true" /></Link>
              : <Link className="btn btn-accent btn-lg" to="/dat-don">Đặt đơn ngay<i className="bi bi-arrow-right" aria-hidden="true" /></Link>}
            <a className="btn btn-glass btn-lg" href="#bang-gia">Xem bảng giá</a>
            <a className="btn btn-link btn-lg link-light px-2" href="#goi-y"><i className="bi bi-stars" aria-hidden="true" />Gợi ý cho tôi</a>
          </div>
          <ul className="hero-stats">
            {stats.map(([value, label]) => <li key={label}><strong>{value}</strong><span>{label}</span></li>)}
          </ul>
        </div>
        <div className="col-lg-5 d-none d-lg-block" aria-hidden="true">
          <div className="position-relative px-3 py-4">
            <div className="glass demo-track">
              <div className="d-flex justify-content-between align-items-center">
                <strong>Theo dõi đơn hàng</strong>
              </div>
              <ol>
                {[['check-lg', 'Đã nhận đồ', 'done'], ['check-lg', 'Phân loại, kiểm tra vết bẩn', 'done'], ['droplet', 'Đang giặt', 'now'], ['stars', 'Đã xong', ''], ['truck', 'Đang giao đến bạn', '']].map(([icon, text, cls]) => <li key={text} className={cls}><i className={`bi bi-${icon}`} />{text}</li>)}
              </ol>
            </div>
            <div className="float-badge" style={{ right: -6, bottom: -6 }}><i className="bi bi-shield-check" />Xác nhận giá theo cân thực tế</div>
          </div>
        </div>
      </div>
    </section>
  )
}

function Chips({ label, list, value, onChange }) {
  return (
    <fieldset className="mb-3">
      <legend>{label}</legend>
      <div className="chip-row">
        {list.map((x) => <button type="button" className="chip" key={x} aria-pressed={value === x} onClick={() => onChange(value === x ? '' : x)}>{x}</button>)}
      </div>
    </fieldset>
  )
}

function Suggest({ services, add }) {
  const [form, setForm] = useState({ itemType: '', material: '', note: '', urgent: false })
  const [result, setResult] = useState(null)
  const set = (k) => (v) => setForm({ ...form, [k]: v })
  const submit = async () => {
    if (!form.itemType && !form.material && !form.note.trim()) throw new Error('Hãy chọn loại đồ, chất liệu hoặc mô tả.')
    setResult(await api('/suggest', { method: 'POST', body: form }))
  }
  return (
    <section id="goi-y" className="section reveal">
      <div className="suggest">
        <div className="suggest-side">
          <span className="spark"><i className="bi bi-stars" aria-hidden="true" /></span>
          <h2>Chưa biết chọn gói nào?</h2>
          <p>Cho tiệm biết loại đồ và chất liệu, hệ thống sẽ đề xuất gói giặt phù hợp kèm lý do.</p>
          <ul className="check-list">
            {['Phân tích theo loại đồ và chất liệu', 'Ưu tiên gói nhanh khi bạn cần gấp', 'Chọn ngay gói được đề xuất'].map((t) => <li key={t}><i className="bi bi-check-lg" aria-hidden="true" />{t}</li>)}
          </ul>
        </div>
        <div className="suggest-body">
          <Form onSubmit={submit} submit={<><i className="bi bi-magic" aria-hidden="true" />Gợi ý cho tôi</>} buttonClass="btn btn-primary btn-lg">
            <Chips label="Loại đồ" list={ITEM_TYPES} value={form.itemType} onChange={set('itemType')} />
            <Chips label="Chất liệu" list={MATERIALS} value={form.material} onChange={set('material')} />
            <Field label="Mô tả thêm" icon="chat-left-text" maxLength={300} placeholder="VD: đầm lụa dự tiệc bị dính nước ngọt" value={form.note} onChange={(e) => set('note')(e.target.value)} />
            <label className="form-check form-switch mb-3">
              <input type="checkbox" role="switch" className="form-check-input" checked={form.urgent} onChange={(e) => set('urgent')(e.target.checked)} />
              <span className="form-check-label">Tôi cần lấy gấp</span>
            </label>
          </Form>
          {result && (
            <div className="mt-4" aria-live="polite">
              <p className="mb-3"><span className="pill pill-primary me-2">{result.source === 'ai' ? 'AI tư vấn' : 'Gợi ý tự động'}</span>{result.tip}</p>
              <div className="d-grid gap-2">
                {result.suggestions.map(({ serviceId, reason }, i) => {
                  const s = services.find((x) => x.id === serviceId)
                  return s && (
                    <div key={serviceId} className={`result ${i === 0 ? 'best' : ''}`} style={{ animationDelay: `${i * 90}ms` }}>
                      <ServiceImage src={s.imageUrl} />
                      <div className="flex-grow-1" style={{ minWidth: 180 }}>
                        <strong>{s.name}</strong>{i === 0 && <span className="pill pill-success ms-2">Phù hợp nhất</span>}
                        <div className="small text-secondary">{money(s.price)}/{s.unit} · {reason}</div>
                      </div>
                      {add(s)}
                    </div>
                  )
                })}
              </div>
            </div>
          )}
        </div>
      </div>
    </section>
  )
}

function HowItWorks() {
  return (
    <section className="section" aria-labelledby="how">
      <div className="section-head reveal"><span className="eyebrow">Quy trình</span><h2 id="how">Quy trình đặt giặt</h2><p>Bốn bước đơn giản, bạn không cần ra khỏi nhà.</p></div>
      <ol className="row g-4 list-unstyled mb-0">
        {HOW.map(([icon, title, text], i) => (
          <li className="col-sm-6 col-lg-3 how-col reveal" key={title}>
            <div className="how-item">
              <span className="how-num">{i + 1}</span>
              <span className="icon-tile"><i className={`bi bi-${icon}`} aria-hidden="true" /></span>
              <h3 className="h6 mt-3">{title}</h3>
              <p className="small text-secondary mb-0">{text}</p>
            </div>
          </li>
        ))}
      </ol>
    </section>
  )
}

function Faq({ shop }) {
  const items = [
    ['Tôi có phải cân đồ trước không?', 'Không. Bạn chỉ cần chọn cỡ túi gần đúng để xem giá tạm tính. Nhân viên đến lấy đồ mang về, cân và kiểm tra tại tiệm, rồi báo khối lượng, ảnh mặt cân (nếu có) và giá chính xác cho bạn trên web trước khi giặt.'],
    ['Phí giao nhận là bao nhiêu?', shop ? `${money(shop.shippingFee)} mỗi đơn${shop.freeShipFrom > 0 ? `, miễn phí khi tiền dịch vụ từ ${money(shop.freeShipFrom)}` : ''}.` : 'Phí được hiển thị khi bạn đặt đơn.'],
    ['Tôi thanh toán khi nào?', 'Tiền mặt: trả cho nhân viên khi nhận lại đồ. Chuyển khoản: mã QR hiện ra sau khi bạn đồng ý báo giá, tiệm kiểm tra tài khoản rồi xác nhận.'],
    ['Tôi có hủy đơn được không?', 'Được, khi tiệm chưa đến lấy đồ. Sau khi cân, tiệm gửi báo giá: nếu không đồng ý, bạn bấm từ chối và tiệm mang trả lại đồ, không giặt.'],
  ]
  return (
    <section className="section" aria-labelledby="faq">
      <div className="row g-4">
        <div className="col-lg-4 reveal"><span className="eyebrow">Hỏi đáp</span><h2 id="faq" className="mt-2">Câu hỏi thường gặp</h2><p className="text-secondary">Cần hỗ trợ thêm? Gọi cho tiệm{shop?.shopPhone && <> qua số <a href={`tel:${shop.shopPhone}`}>{shop.shopPhone}</a></>}.</p></div>
        <div className="col-lg-8 faq reveal">
          {items.map(([q, a]) => <details key={q} name="faq"><summary>{q}<i className="bi bi-plus-lg" aria-hidden="true" /></summary><p>{a}</p></details>)}
        </div>
      </div>
    </section>
  )
}

/** Hiện trực quan tiến trình đơn đang xử lý và cảnh báo chờ xác nhận giá ngay khi khách đăng nhập. */
function ActiveOrdersBanner() {
  const { data: orders } = useFetch('/orders/active', 60000)
  if (!orders?.length) return null
  const quoted = orders.filter((o) => o.status === 'Quoted')
  return (
    <section className="mt-4" aria-label="Đơn hàng đang xử lý">
      {quoted.map((o) => (
        <div className="alert alert-warning d-flex flex-wrap align-items-center justify-content-between gap-3 rounded-4 border border-warning-subtle shadow-sm mb-3" key={`q-${o.id}`} role="alert">
          <div className="d-flex align-items-center gap-3">
            <span className="icon-tile" style={{ background: '#fff3cd', color: '#997404' }}><i className="bi bi-bell-fill" aria-hidden="true" /></span>
            <div>
              <strong className="d-block">Đơn {o.code} đã cân/đếm xong — Chờ bạn xác nhận báo giá!</strong>
              <span className="small">Giá thực tế: <strong>{money(o.total)}</strong> · {o.services}</span>
            </div>
          </div>
          <Link className="btn btn-warning fw-bold" to={`/don-hang/${o.id}`}>Xem & Xác nhận ngay<i className="bi bi-arrow-right" aria-hidden="true" /></Link>
        </div>
      ))}
      <div className="card">
        <div className="card-pad">
          <div className="d-flex flex-wrap justify-content-between align-items-center gap-2 mb-3">
            <div className="d-flex align-items-center gap-2">
              <span className="icon-tile"><i className="bi bi-activity" aria-hidden="true" /></span>
              <div>
                <h2 className="h6 mb-0">Đơn hàng đang xử lý của bạn ({orders.length})</h2>
                <small className="text-secondary">Tự động cập nhật tiến độ theo thời gian thực</small>
              </div>
            </div>
            <Link className="btn btn-soft btn-sm" to="/don-hang">Tất cả đơn của tôi<i className="bi bi-arrow-right" aria-hidden="true" /></Link>
          </div>
          <div className="d-grid gap-3">
            {orders.slice(0, 2).map((o) => {
              const step = FLOW.indexOf(o.status)
              const returning = o.status === 'Returning'
              return (
                <div className={`rounded-4 border p-3 ${o.status === 'Quoted' ? 'border-warning bg-warning bg-opacity-10' : 'bg-light bg-opacity-50'}`} key={o.id}>
                  <div className="d-flex flex-wrap justify-content-between align-items-center gap-2 mb-2">
                    <div className="d-flex flex-wrap align-items-center gap-2">
                      <Link className="code fs-6 text-decoration-none" to={`/don-hang/${o.id}`}>{o.code}</Link>
                      <StatusBadge value={o.status} />
                      {o.isOverdue && <span className="pill pill-danger">Quá hạn</span>}
                      <span className="small text-secondary">{o.services}</span>
                    </div>
                    <div className="d-flex align-items-center gap-2">
                      <strong className="tnum">{money(o.total)}</strong>
                      <Link className={`btn btn-sm ${o.status === 'Quoted' ? 'btn-warning' : 'btn-outline-primary'}`} to={`/don-hang/${o.id}`}>
                        {o.status === 'Quoted' ? 'Xác nhận giá' : 'Chi tiết'}<i className="bi bi-arrow-right" aria-hidden="true" />
                      </Link>
                    </div>
                  </div>
                  {returning ? (
                    <div className="small text-danger fw-semibold"><i className="bi bi-arrow-return-left me-1" aria-hidden="true" />Tiệm đang mang trả lại đồ (không thu tiền){o.returnAt && <> · Dự kiến lúc {dateTime(o.returnAt)}</>}.</div>
                  ) : (
                    <>
                      <div className="d-md-none">
                        <div className="d-flex justify-content-between small mb-1">
                          <span className="fw-semibold text-primary">Bước {Math.max(1, step + 1)}/{FLOW.length}: {STATUS[o.status][0]}</span>
                          <span className="text-secondary">{Math.round(((step + 1) / FLOW.length) * 100)}%</span>
                        </div>
                        <div className="progress-thin" aria-hidden="true"><span style={{ width: `${((step + 1) / FLOW.length) * 100}%` }} /></div>
                      </div>
                      <div className="d-none d-md-block overflow-auto">
                        <ol className="steps" style={{ minWidth: 520 }}>
                          {FLOW.map((s, i) => (
                            <li key={s} className={i <= step ? 'done' : ''} aria-current={i === step ? 'step' : undefined}>
                              <i className={`bi bi-${STATUS[s][2]}`} aria-hidden="true" />{STATUS[s][0]}
                            </li>
                          ))}
                        </ol>
                      </div>
                    </>
                  )}
                </div>
              )
            })}
          </div>
        </div>
      </div>
    </section>
  )
}

export default function Home() {
  const { data: services, error } = useFetch('/services')
  const { data: shop } = useFetch('/settings')
  const { user, cart, setQty, setCart } = useApp()
  const [category, setCategory] = useState('')
  const [q, setQ] = useState('')
  const { hash } = useLocation()
  // Bảng giá chỉ có trong DOM sau khi tải dịch vụ, nên tự cuộn tới "#bang-gia" khi đến từ trang khác.
  useEffect(() => { if (services && hash) document.getElementById(hash.slice(1))?.scrollIntoView() }, [services, hash])
  useEffect(() => {
    if (!services) return
    const valid = new Set(services.map((s) => String(s.id)))
    const stale = Object.keys(cart).filter((id) => !valid.has(id))
    if (stale.length > 0) setCart((c) => Object.fromEntries(Object.entries(c).filter(([id]) => valid.has(id))))
  }, [services, cart, setCart])
  if (!services) return <Loading error={error} />

  const staff = user && user.role !== 'Customer'
  const add = (s) => {
    if (staff) return null
    return s.id in cart
      ? <button type="button" className="btn btn-soft btn-sm" aria-label={`Bỏ chọn ${s.name}`} onClick={() => setQty(s.id, null)}><i className="bi bi-check-lg" aria-hidden="true" />Đã chọn</button>
      : <button type="button" className="btn btn-primary btn-sm" aria-label={`Chọn ${s.name}`} onClick={() => setQty(s.id, s.unit === 'kg' ? 3 : 1)}><i className="bi bi-plus-lg" aria-hidden="true" />Chọn</button>
  }
  const categories = [...new Set(services.map((s) => s.category))]
  const shown = services.filter((s) => (!category || s.category === category) && s.name.toLowerCase().includes(q.trim().toLowerCase()))
  const picked = services.filter((s) => s.id in cart)
  const estimate = picked.reduce((sum, s) => sum + Math.round(s.price * (Number(cart[s.id]) || 0)), 0)

  return (
    <>
      <Hero services={services} shop={shop} staff={staff} />
      {user?.role === 'Customer' && <ActiveOrdersBanner />}

      <section id="bang-gia" className="section" aria-labelledby="price">
        <div className="section-head reveal"><span className="eyebrow">Bảng giá</span><h2 id="price">Dịch vụ & bảng giá</h2><p>Giá niêm yết rõ ràng, tính theo cân nặng hoặc số lượng thực tế.</p></div>
        <div className="catalog-bar">
          <div className="chip-row" role="group" aria-label="Lọc theo danh mục">
            {['', ...categories].map((c) => <button type="button" key={c} className="chip" aria-pressed={category === c} onClick={() => setCategory(c)}>{c || 'Tất cả'}</button>)}
          </div>
          <div className="field-wrap"><i className="bi bi-search" aria-hidden="true" /><input className="form-control" placeholder="Tìm dịch vụ..." aria-label="Tìm dịch vụ" value={q} onChange={(e) => setQ(e.target.value)} /></div>
        </div>

        <div className="row g-3 g-lg-4">
          {shown.map((s) => (
            <div className="col-sm-6 col-lg-4 col-xl-3 reveal" key={s.id}>
              <article className={`card service-card h-100 ${s.id in cart && !staff ? 'selected' : ''}`}>
                <div className="svc-cover"><ServiceImage src={s.imageUrl} className="" /><span className="tag">{s.category}</span></div>
                <div className="card-pad d-flex flex-column flex-grow-1">
                  <h3 className="mb-1">{s.name}</h3>
                  <p className="text-secondary small service-desc mb-2">{s.description}</p>
                  <div className="small text-secondary mb-2 mt-auto"><i className="bi bi-clock me-1" aria-hidden="true" />~{s.estimatedHours} giờ{s.unit === 'kg' && <> · <span className="text-primary fw-semibold">không cần cân</span></>}</div>
                  <div className="d-flex flex-nowrap gap-2 justify-content-between align-items-center border-top pt-2">
                    <div className="price">{money(s.price)}<small>/{s.unit}</small></div>
                    {add(s)}
                  </div>
                </div>
              </article>
            </div>
          ))}
          {shown.length === 0 && <Empty icon="search" title="Không có dịch vụ phù hợp" text="Thử từ khóa khác hoặc chọn danh mục khác." />}
        </div>
      </section>

      <Suggest services={services} add={add} />

      {!staff && <>
        <HowItWorks />
        <Faq shop={shop} />
        <section className="section cta reveal">
          <div><h2 className="h3">Sẵn sàng để đồ sạch về nhà?</h2><p className="mb-0">Đặt đơn ngay, tiệm đến lấy đúng giờ bạn hẹn.</p></div>
          <Link className="btn btn-accent btn-lg" to="/dat-don">Đặt đơn ngay<i className="bi bi-arrow-right" aria-hidden="true" /></Link>
        </section>
      </>}

      {!staff && picked.length > 0 && (
        <div className="cart-bar">
          <div>
            <span><strong>{picked.length} dịch vụ</strong><small>Tạm tính {picked.some((s) => s.unit === 'kg') && '≈ '}{money(estimate)}</small></span>
            <Link className="btn btn-accent" to="/dat-don">Tiếp tục đặt đơn<i className="bi bi-arrow-right" aria-hidden="true" /></Link>
          </div>
        </div>
      )}
    </>
  )
}
