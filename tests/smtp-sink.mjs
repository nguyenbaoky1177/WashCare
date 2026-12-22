// Máy chủ SMTP giả lập cục bộ để kiểm thử gửi OTP (thay cho Mailpit, không cần cài thêm).
// Chạy: node tests/smtp-sink.mjs  → SMTP ở cổng 2525, xem thư cuối qua http://localhost:2580/last?to=<email>
import net from 'node:net'
import http from 'node:http'

const SMTP_PORT = Number(process.env.SMTP_PORT ?? 2525)
const HTTP_PORT = Number(process.env.HTTP_PORT ?? 2580)
const mails = []

net.createServer((sock) => {
  let data = false, buf = '', mail = { to: [], body: '' }
  const say = (s) => sock.write(s + '\r\n')
  say('220 smtp-sink ready')
  sock.on('data', (chunk) => {
    buf += chunk.toString('utf8')
    let i
    while ((i = buf.indexOf('\r\n')) >= 0) {
      const line = buf.slice(0, i)
      buf = buf.slice(i + 2)
      if (data) {
        if (line === '.') { data = false; mails.push({ ...mail, at: new Date().toISOString() }); mail = { to: [], body: '' }; say('250 OK') }
        else mail.body += line.replace(/^\.\./, '.') + '\n'
        continue
      }
      const cmd = line.slice(0, 4).toUpperCase()
      if (cmd === 'EHLO' || cmd === 'HELO') say('250 smtp-sink')
      else if (cmd === 'RCPT') { mail.to.push(line.match(/<(.+)>/)?.[1]?.toLowerCase()); say('250 OK') }
      else if (cmd === 'DATA') { data = true; say('354 End with .') }
      else if (cmd === 'QUIT') { say('221 Bye'); sock.end() }
      else say('250 OK')
    }
  })
  sock.on('error', () => {})
}).listen(SMTP_PORT)

http.createServer((req, res) => {
  const url = new URL(req.url, 'http://x')
  const to = url.searchParams.get('to')?.toLowerCase()
  const found = [...mails].reverse().find((m) => !to || m.to.includes(to))
  res.writeHead(found ? 200 : 404, { 'content-type': 'application/json' })
  res.end(JSON.stringify(found ?? { message: 'no mail' }))
}).listen(HTTP_PORT)

console.log(`smtp-sink: SMTP :${SMTP_PORT}, HTTP :${HTTP_PORT}`)
