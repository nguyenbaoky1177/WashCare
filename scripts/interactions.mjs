// Liệt kê điểm tương tác trong mã nguồn (Web + Mobile) để làm danh mục kiểm thử.
// Chạy: node scripts/interactions.mjs > docs/audit/interactions.csv
import { readdirSync, readFileSync, statSync } from 'node:fs'
import { join, relative } from 'node:path'

const root = new URL('..', import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, '$1')
const walk = (dir, ext) => readdirSync(dir).flatMap((f) => {
  const p = join(dir, f)
  return statSync(p).isDirectory() ? walk(p, ext) : p.endsWith(ext) ? [p] : []
})

// Web: phần tử người dùng bấm/nhập. Mobile: callback thao tác của widget.
const RULES = [
  { platform: 'Web', files: walk(join(root, 'frontend/src'), '.jsx'), re: /<(button|Link|NavLink|a|input|select|textarea)\b/g },
  { platform: 'Mobile', files: walk(join(root, 'mobile/lib'), '.dart'), re: /\b(onPressed|onTap|onChanged|onSubmitted|onRefresh|onSelected|onDestinationSelected)\s*:/g },
]

const label = (text, at) => {
  const near = text.slice(at, at + 600)
  const m = near.match(/aria-label=\{?[`'"]([^`'"]+)/) || near.match(/>\s*(?:<i[^>]*\/>\s*)?([^<>{}\n]{2,60})</)
    || near.match(/(?:Text|label:\s*(?:const\s+)?Text|tooltip:)\s*\(\s*['"]([^'"]{2,60})/) || near.match(/['"]([A-ZĐÀ-Ỹa-zà-ỹ][^'"]{2,50})['"]/)
  return (m?.[1] ?? '').replace(/\s+/g, ' ').trim()
}

console.log('id,platform,file,line,kind,label')
let n = 0
for (const { platform, files, re } of RULES) {
  for (const file of files.sort()) {
    const text = readFileSync(file, 'utf8')
    for (const m of text.matchAll(re)) {
      const line = text.slice(0, m.index).split('\n').length
      const id = `${platform === 'Web' ? 'W' : 'M'}${String(++n).padStart(3, '0')}`
      console.log([id, platform, relative(root, file).replaceAll('\\', '/'), line, m[1], `"${label(text, m.index).replaceAll('"', "'")}"`].join(','))
    }
  }
}
