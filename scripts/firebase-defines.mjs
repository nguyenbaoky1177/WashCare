// Đọc google-services.json (tải từ Firebase console) và ghi file --dart-define-from-file cho Flutter.
// Dùng: node scripts/firebase-defines.mjs <google-services.json> <ra.json> [https://api.../api]
import { readFileSync, writeFileSync } from 'node:fs'
const [src, out, apiUrl] = process.argv.slice(2)
if (!src || !out) { console.error('Dùng: node scripts/firebase-defines.mjs <google-services.json> <ra.json> [API_URL]'); process.exit(1) }
const g = JSON.parse(readFileSync(src, 'utf8'))
const c = g.client.find(x => x.client_info.android_client_info.package_name === 'com.example.washcare')
if (!c) { console.error('google-services.json không có app Android com.example.washcare'); process.exit(1) }
const defs = {
  FIREBASE_API_KEY: c.api_key[0].current_key,
  FIREBASE_APP_ID: c.client_info.mobilesdk_app_id,
  FIREBASE_SENDER_ID: g.project_info.project_number,
  FIREBASE_PROJECT_ID: g.project_info.project_id,
  ...(apiUrl && { API_URL: apiUrl }),
}
writeFileSync(out, JSON.stringify(defs, null, 2))
console.log('Đã ghi', out, '- project', defs.FIREBASE_PROJECT_ID)
