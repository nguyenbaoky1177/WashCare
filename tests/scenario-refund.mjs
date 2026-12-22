// Kịch bản 29: thu tiền mặt -> doanh thu tăng; hoàn tiền một phần -> doanh thu giảm; hoàn vượt bị chặn.
const B=(process.env.BASE||'http://localhost:5090')+'/api'  // CHỈ chạy trên backend kiểm thử: script tạo đơn và đổi giá tạm thời
const j=async(p,o={})=>{const r=await fetch(B+p,{method:o.method||'GET',headers:{'Content-Type':'application/json',...(o.t&&{Authorization:'Bearer '+o.t})},body:o.body&&JSON.stringify(o.body)});return [r.status,await r.json().catch(()=>null)]}
const login=async(e,p)=>(await j('/auth/login',{method:'POST',body:{email:e,password:p}}))[1].token
const [admin,staff,cust]=await Promise.all([login('admin@giatui.vn','Admin@123'),login('nhanvien@giatui.vn','Staff@123'),login('khach@giatui.vn','Khach@123')])
const at=(d,h)=>{const x=new Date();x.setDate(x.getDate()+d);x.setHours(h,0,0,0);return new Date(x-x.getTimezoneOffset()*6e4).toISOString().slice(0,19)}
const kg=(await j('/services'))[1].find(s=>s.unit==='kg'&&s.estimatedHours===24)
const [,o]=await j('/orders',{method:'POST',t:cust,body:{contactName:'KB',phone:'0912345678',address:'1 Test',pickupAt:at(1,9),deliveryAt:at(2,12),paymentMethod:'Cash',items:[{serviceId:kg.id,quantity:3}]}})
const s1=(await j('/admin/stats',{t:admin}))[1]
const log=async(n,p)=>{const [c,x]=await p;console.log(n,c,x?.status??'',x?.paymentStatus??'',x?.message??'');return x}
await log('Received',j(`/orders/${o.id}/status`,{method:'POST',t:staff,body:{status:'Received'}}))
await log('Cân',j(`/orders/${o.id}/items?itemCount=5`,{method:'PUT',t:staff,body:[{serviceId:kg.id,quantity:3}]}))
const [,qq]=await j('/orders/'+o.id,{t:cust}); if(qq.status==='Quoted') await log('Khách đồng ý',j(`/orders/${o.id}/decision`,{method:'POST',t:cust,body:{approve:true,amount:qq.total}}))
await log('Done',j(`/orders/${o.id}/status`,{method:'POST',t:staff,body:{status:'Done'}}))
await log('Delivering',j(`/orders/${o.id}/status`,{method:'POST',t:staff,body:{status:'Delivering'}}))
const done=await log('Thu tiền + hoàn thành',j(`/orders/${o.id}/complete-cash`,{method:'POST',t:staff,body:{amount:(await j('/orders/'+o.id,{t:staff}))[1].total}}))
const s2=(await j('/admin/stats',{t:admin}))[1]
await log('Hoàn 20.000',j(`/orders/${o.id}/refund`,{method:'POST',t:admin,body:{amount:20000,note:'Giặt chưa sạch. '.repeat(20).slice(0,300)}}))
const s3=(await j('/admin/stats',{t:admin}))[1]
await log('Hoàn vượt',j(`/orders/${o.id}/refund`,{method:'POST',t:admin,body:{amount:done?.total??60000,note:'Hoàn vượt'}}))
console.log('doanh thu sau thu tiền: +',s2.revenue-s1.revenue,'| sau hoàn: ',s3.revenue-s2.revenue,'| refundTotal +',s3.refundTotal-s2.refundTotal)
