// Kịch bản nghiệp vụ bổ sung (backend kiểm thử, GiatUiDb_Audit). In ra kết quả thực tế từng kịch bản.
const B=(process.env.BASE||'http://localhost:5090')+'/api'  // CHỈ chạy trên backend kiểm thử: script tạo đơn và đổi giá tạm thời
const j=async(p,o={})=>{const r=await fetch(B+p,{method:o.method||'GET',headers:{'Content-Type':'application/json',...(o.t&&{Authorization:'Bearer '+o.t})},body:o.body&&JSON.stringify(o.body)});return [r.status,await r.json().catch(()=>null)]}
const login=async(e,p)=>(await j('/auth/login',{method:'POST',body:{email:e,password:p}}))[1].token
const [admin,staff,cust]=await Promise.all([login('admin@giatui.vn','Admin@123'),login('nhanvien@giatui.vn','Staff@123'),login('khach@giatui.vn','Khach@123')])
const at=(d,h,m=0)=>{const x=new Date();x.setDate(x.getDate()+d);x.setHours(h,m,0,0);return new Date(x-x.getTimezoneOffset()*6e4).toISOString().slice(0,19)}
const svcs=(await j('/services'))[1]; const kg=svcs.find(s=>s.unit==='kg'&&s.estimatedHours===24); const fast=[...svcs].sort((a,b)=>a.estimatedHours-b.estimatedHours)[0]
const place=async(items,d=1,h=10,dd=3,dh=10)=>j('/orders',{method:'POST',t:cust,body:{contactName:'KB',phone:'0912345678',address:'1 Test',pickupAt:at(d,h),deliveryAt:at(dd,dh),paymentMethod:'Cash',items}})
const R=(id,...x)=>console.log(id.padEnd(4),...x)
// S06: khối lượng thực tế nhỏ hơn dự kiến
let [,o]=await place([{serviceId:kg.id,quantity:5}]); await j(`/orders/${o.id}/status`,{method:'POST',t:staff,body:{status:'Received'}})
let [c,q]=await j(`/orders/${o.id}/items?itemCount=8`,{method:'PUT',t:staff,body:[{serviceId:kg.id,quantity:2}]}); R('S06',`đặt 5kg ${o.total}đ -> cân 2kg:`,c,q.status,q.total+'đ')
// S13: đơn hỏa tốc: dịch vụ nhanh nhất cho giao sớm theo giờ xử lý
;[c,o]=await place([{serviceId:fast.id,quantity:1}],1,9,1,9+Math.max(fast.estimatedHours,1)); R('S13',`dịch vụ ${fast.name} (${fast.estimatedHours}h), giao cùng ngày:`,c,o.code??o.message)
;[c,o]=await place([{serviceId:kg.id,quantity:3}],1,9,1,12); R('S13b','dịch vụ 24h mà đòi giao sau 3h:',c,o.message)
// S14: gần giờ đóng cửa / ngoài giờ
;[c,o]=await place([{serviceId:kg.id,quantity:3}],1,21,3,10); R('S14','lấy đồ đúng 21:00:',c,o.code??o.message)
;[c,o]=await place([{serviceId:kg.id,quantity:3}],1,21,3,10); const [c2,o2]=await j('/orders',{method:'POST',t:cust,body:{contactName:'KB',phone:'0912345678',address:'1 Test',pickupAt:at(1,21,30),deliveryAt:at(3,10),paymentMethod:'Cash',items:[{serviceId:kg.id,quantity:3}]}}); R('S14b','lấy đồ 21:30:',c2,o2.message)
// S15: nhân viên lấy đồ thất bại, hẹn lại
;[,o]=await place([{serviceId:kg.id,quantity:3}]); [c,q]=await j(`/orders/${o.id}/pickup-failed`,{method:'POST',t:staff,body:{note:'Khách không nghe máy',nextAt:at(2,15)}}); R('S15','lấy đồ thất bại + hẹn lại:',c,q.status,'lần thất bại',q.pickupFailCount,'giờ lấy mới',q.pickupAt)
const [,notes]=await j('/notifications?limit=5',{t:cust}); R('    ','khách nhận:',notes.items.find(n=>n.orderId===o.id)?.title)
// S26: đổi giá dịch vụ khi đang có đơn -> đơn cũ giữ giá lúc đặt
const svc=(await j('/services/all',{t:admin}))[1].find(s=>s.id===kg.id)
;[,o]=await place([{serviceId:kg.id,quantity:3}]); await j(`/services/${kg.id}`,{method:'PUT',t:admin,body:{...svc,price:svc.price+5000}})
;[,q]=await j('/orders/'+o.id,{t:cust}); R('S26',`giá dịch vụ ${svc.price}->${svc.price+5000}; đơn đã đặt vẫn tính:`,q.items[0].unitPrice,'tổng',q.total)
await j(`/services/${kg.id}`,{method:'PUT',t:admin,body:svc})
// S27: ngừng dịch vụ đang có trong đơn
const tmp=(await j('/services',{method:'POST',t:admin,body:{name:'DV tạm '+Date.now(),category:'Thử',unit:'kg',price:20000,estimatedHours:24,isActive:true}}))[1]
;[,o]=await place([{serviceId:tmp.id,quantity:3}]); [c]=await j(`/services/${tmp.id}`,{method:'DELETE',t:admin})
const [,tmpAfter]=await j('/services/all',{t:admin}); const still=tmpAfter.find(s=>s.id===tmp.id)
;[,q]=await j('/orders/'+o.id,{t:cust}); R('S27','xóa dịch vụ đang dùng:',c,still?`-> dịch vụ còn, isActive=${still.isActive}`:'-> đã xóa hẳn','; đơn vẫn hiện:',q.items[0].serviceName)
;[c,q]=await place([{serviceId:tmp.id,quantity:3}]); R('    ','đặt đơn mới với dịch vụ đã ngừng:',c,q.message)
// S28: mã giảm giá tính lại theo cân thực tế; hủy đơn trả lại lượt dùng
const must=(ok,m)=>{if(!ok){process.exitCode=1;R('LỖI',m)}}
const vc=async(b)=>(await j('/vouchers',{method:'POST',t:admin,body:{code:'KB'+Math.random().toString(36).slice(2,8).toUpperCase(),description:'Kịch bản',value:0,minOrderSubtotal:0,maxDiscount:0,maxUses:1,isActive:true,...b}}))[1]
const used=async(v)=>(await j('/vouchers',{t:admin}))[1].find(x=>x.id===v.id).usedCount
const withV=(v,n)=>j('/orders',{method:'POST',t:cust,body:{contactName:'KB',phone:'0912345678',address:'1 Test',pickupAt:at(1,10),deliveryAt:at(3,10),paymentMethod:'Cash',voucherCode:v.code,items:[{serviceId:kg.id,quantity:n}]}})
const weigh=async(o,n)=>{await j(`/orders/${o.id}/status`,{method:'POST',t:staff,body:{status:'Received'}});return (await j(`/orders/${o.id}/items?itemCount=5`,{method:'PUT',t:staff,body:[{serviceId:kg.id,quantity:n}]}))[1]}
const vs=[await vc({discountType:'Fixed',value:50000,minOrderSubtotal:kg.price*7}),await vc({discountType:'Percent',value:50}),await vc({discountType:'FreeShip'})]
for(const [v,a,b,want] of [[vs[0],8,2,0],[vs[1],4,3,kg.price*1.5],[vs[2],3,30,0]]){
  const [c1,x]=await withV(v,a),y=c1===200?await weigh(x,b):x; R('S28',`${v.discountType}: ${a}kg giảm ${x.voucherDiscount} -> cân ${b}kg giảm`,y.voucherDiscount,'tổng',y.total)
  must(y.voucherDiscount===want,`mong đợi giảm ${want}`)
  if(v===vs[0]){const z=(await j(`/orders/${x.id}/items?itemCount=5`,{method:'PUT',t:staff,body:[{serviceId:kg.id,quantity:8}]}))[1]; must(z.voucherDiscount===50000,'cân lại 8kg phải được giảm lại 50000')}
}
const once=await vc({discountType:'Fixed',value:10000}); const [,h1]=await withV(once,3); must(await used(once)===1,'đặt đơn phải trừ 1 lượt')
;[c]=await withV(once,3); must(c===400,'mã 1 lượt không được dùng lần 2')
await Promise.all([1,2,3].map(()=>j(`/orders/${h1.id}/cancel`,{method:'POST',t:cust}))); R('    ','hủy đơn (bấm 3 lần cùng lúc), lượt đã dùng còn:',await used(once)); must(await used(once)===0,'hủy phải trả đúng 1 lượt')
const ov=(s)=>j(`/orders/${h1.id}/override`,{method:'POST',t:admin,body:{status:s,reason:'Kịch bản'}})
await ov('Pending'); must(await used(once)===1,'khôi phục đơn hủy phải tính lại lượt'); await ov('Cancelled'); must(await used(once)===0,'hủy lại phải trả lượt')
;[c]=await withV(once,3); must(c===200,'mã phải dùng lại được sau khi hủy')
