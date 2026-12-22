// Đo thời gian phản hồi (p50/p95, ms) của các API nặng trên backend kiểm thử.
const B=(process.env.BASE||'http://localhost:5090')+'/api'  // CHỈ chạy trên backend kiểm thử: script tạo đơn và đổi giá tạm thời, N=+process.argv[2]||15
const login=async(e,p)=>(await (await fetch(B+'/auth/login',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({email:e,password:p})})).json()).token
const admin=await login('admin@giatui.vn','Admin@123'), cust=await login('khach@giatui.vn','Khach@123')
const cases=[['Danh sách đơn (trang 1)','/orders?page=1',admin],['Tìm theo mã','/orders?q=GU0001',admin],['Lọc trạng thái Washing','/orders?status=Washing',admin],
 ['Bảng cần xử lý','/orders/attention',admin],['Lọc "quá hạn"','/orders?need=overdue',admin],['Thống kê 30 ngày','/admin/stats',admin],['Thống kê 1 năm','/admin/stats?from=2026-01-01&to=2026-12-22',admin],
 ['Khách hàng/nhân viên','/admin/users',admin],['Nhật ký thao tác','/admin/audit',admin],['Thông báo admin','/notifications?limit=30',admin],
 ['Chi tiết đơn','/orders/145',admin],['Khách: đơn đang chạy','/orders/active',cust],['Khách: lịch sử đơn','/orders?page=1',cust]]
const out=[]
for(const [name,p,t] of cases){const ms=[];let size=0,code=0
 for(let i=0;i<N;i++){const s=performance.now();const r=await fetch(B+p,{headers:{Authorization:'Bearer '+t}});const b=await r.arrayBuffer();ms.push(performance.now()-s);size=b.byteLength;code=r.status}
 ms.sort((a,b)=>a-b);out.push({name,code,p50:Math.round(ms[N>>1]),p95:Math.round(ms[Math.floor(N*.95)]),kb:+(size/1024).toFixed(1)})}
console.table(out)
