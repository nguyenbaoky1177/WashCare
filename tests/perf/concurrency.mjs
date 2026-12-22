// Tải đồng thời có kiểm soát + tranh chấp trên cùng một đơn (backend kiểm thử, DB GiatUiDb_Audit).
const B=(process.env.BASE||'http://localhost:5090')+'/api'  // CHỈ chạy trên backend kiểm thử: script tạo đơn và đổi giá tạm thời
const j=async(p,o={})=>{const r=await fetch(B+p,{method:o.method||'GET',headers:{'Content-Type':'application/json',...(o.t&&{Authorization:'Bearer '+o.t}),...o.h},body:o.body&&JSON.stringify(o.body)});return [r.status,await r.json().catch(()=>null)]}
const login=async(e,p)=>(await j('/auth/login',{method:'POST',body:{email:e,password:p}}))[1].token
const [admin,staff,cust]=await Promise.all([login('admin@giatui.vn','Admin@123'),login('nhanvien@giatui.vn','Staff@123'),login('khach@giatui.vn','Khach@123')])
// 1) 60 người dùng đồng thời đọc danh sách / chi tiết / thống kê
let s=performance.now()
const reads=await Promise.all(Array.from({length:60},(_,i)=>j(['/orders?page=1','/orders/attention','/orders/145','/admin/stats'][i%4],{t:admin})))
console.log('60 đọc đồng thời:',Math.round(performance.now()-s),'ms, lỗi:',reads.filter(r=>r[0]!==200).length)
// 2) Khách bấm "Đặt đơn" 8 lần liên tiếp với cùng Idempotency-Key -> chỉ 1 đơn
const svc=(await j('/services'))[1].find(x=>x.unit==='kg')
const at=(d,h)=>{const x=new Date();x.setDate(x.getDate()+d);x.setHours(h,0,0,0);return new Date(x-x.getTimezoneOffset()*6e4).toISOString().slice(0,19)}
const body={contactName:'Tải đồng thời',phone:'0912345678',address:'1 Test',pickupAt:at(1,10),deliveryAt:at(3,10),paymentMethod:'Cash',items:[{serviceId:svc.id,quantity:3}]}
const key='conc-'+Date.now()
const places=await Promise.all(Array.from({length:8},()=>j('/orders',{method:'POST',t:cust,body,h:{'Idempotency-Key':key}})))
const ids=new Set(places.filter(r=>r[0]<300).map(r=>r[1].id))
console.log('8 lần đặt cùng key:',places.map(r=>r[0]).join(','),'-> số đơn khác nhau:',ids.size)
const id=[...ids][0]
// 3) Nhân viên và admin cùng cập nhật trạng thái một đơn cùng lúc (cùng RowVersion)
const [,o]=await j('/orders/'+id,{t:staff})
const race=await Promise.all([staff,admin,staff,admin].map(t=>j(`/orders/${id}/status`,{method:'POST',t,body:{status:'Received'},h:{'If-Match':o.rowVersion}})))
console.log('4 người cùng xác nhận lấy đồ:',race.map(r=>r[0]).join(','))
const [,h]=await j('/orders/'+id,{t:admin}); console.log('Số dòng lịch sử "Received":',h.history.filter(x=>x.status==='Received').length)
// 4) Khách đồng ý + từ chối báo giá cùng lúc
await j(`/orders/${id}/items?itemCount=5`,{method:'PUT',t:staff,body:h.items.map(i=>({serviceId:i.serviceId,quantity:5}))})
const [,q]=await j('/orders/'+id,{t:cust})
const dec=await Promise.all([true,false,true].map(a=>j(`/orders/${id}/decision`,{method:'POST',t:cust,body:{approve:a,amount:q.total}})))
const [,f]=await j('/orders/'+id,{t:cust})
console.log('Đồng ý/từ chối đồng thời:',dec.map(r=>r[0]).join(','),'-> trạng thái cuối:',f.status)
