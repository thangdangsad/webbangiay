// Server ảnh tĩnh cho chế độ demo (.\dev.cmd -Demo): phục vụ api/storage/app/public tại http://127.0.0.1:8001/storage/...
// Lý do: `php artisan serve` trên Windows chỉ xử lý 1 request/lần → hàng chục ảnh mỗi trang xếp hàng chung với request API.
// Node phục vụ song song, kèm Cache-Control/ETag để trình duyệt không tải lại. Không cần cài thêm gói nào.
import { createServer } from 'node:http'
import { createReadStream, statSync } from 'node:fs'
import { join, normalize, extname, sep } from 'node:path'
import { fileURLToPath } from 'node:url'

const ROOT = join(fileURLToPath(new URL('.', import.meta.url)), 'api', 'storage', 'app', 'public')
const PORT = Number(process.env.STORAGE_PORT || 8001)
const TYPES = { '.webp': 'image/webp', '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg', '.png': 'image/png', '.gif': 'image/gif', '.svg': 'image/svg+xml', '.avif': 'image/avif', '.pdf': 'application/pdf' }

createServer((req, res) => {
  const url = new URL(req.url, 'http://x')
  if (!url.pathname.startsWith('/storage/') || !['GET', 'HEAD'].includes(req.method)) { res.writeHead(404).end(); return }
  // chặn ../ thoát ra ngoài thư mục storage
  const file = normalize(join(ROOT, decodeURIComponent(url.pathname.slice('/storage/'.length))))
  if (!file.startsWith(ROOT + sep)) { res.writeHead(403).end(); return }
  let st
  try { st = statSync(file); if (!st.isFile()) throw 0 } catch { res.writeHead(404).end(); return }
  const etag = `"${st.size.toString(16)}-${Math.floor(st.mtimeMs).toString(16)}"`
  const headers = {
    'Content-Type': TYPES[extname(file).toLowerCase()] || 'application/octet-stream',
    'Cache-Control': 'public, max-age=86400',
    ETag: etag,
    'Last-Modified': st.mtime.toUTCString(),
    'Access-Control-Allow-Origin': '*',
  }
  if (req.headers['if-none-match'] === etag) { res.writeHead(304, headers).end(); return }
  res.writeHead(200, { ...headers, 'Content-Length': st.size })
  if (req.method === 'HEAD') { res.end(); return }
  createReadStream(file).pipe(res)
}).listen(PORT, '127.0.0.1', () => console.log(`Ảnh tĩnh: http://127.0.0.1:${PORT}/storage → ${ROOT}`))
