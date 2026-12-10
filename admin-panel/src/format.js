export const money = (n) => (n == null ? '' : new Intl.NumberFormat('vi-VN').format(n) + 'đ')
export const dt = (s) => (s ? new Date(s).toLocaleString('vi-VN', { timeZone: 'Asia/Ho_Chi_Minh', hour12: false, day: '2-digit', month: '2-digit', year: 'numeric', hour: '2-digit', minute: '2-digit' }) : '—')
export const dOnly = (s) => (s ? new Date(s).toLocaleDateString('vi-VN', { timeZone: 'Asia/Ho_Chi_Minh' }) : '—')
export const toInputDt = (s) => (s ? new Date(new Date(s).getTime() + 7 * 3600e3).toISOString().slice(0, 16) : '')
export const fromInputDt = (s) => (s ? new Date(s + ':00+07:00').toISOString() : null)

export const ORDER_STATUS = {
  pending: ['Chờ xác nhận', 'p-yellow'], confirmed: ['Đã xác nhận', 'p-blue'], packing: ['Đang đóng gói', 'p-blue'], shipping: ['Đang giao', 'p-purple'],
  completed: ['Hoàn thành', 'p-green'], cancelled: ['Đã hủy', 'p-red'], returned: ['Đổi trả', 'p-gray'],
}
export const PAY_STATUS = { unpaid: ['Chưa thanh toán', 'p-gray'], pending: ['Chờ thanh toán', 'p-yellow'], paid: ['Đã thanh toán', 'p-green'], refunded: ['Đã hoàn tiền', 'p-gray'], partial_refund: ['Hoàn một phần', 'p-gray'] }
export const payMethod = (m) => (m === 'momo' ? 'MoMo' : 'COD')

/** Rút gọn cho nhãn trục: 1500000 → "1,5tr" */
export const shortMoney = (n) => {
  const [div, unit] = n >= 1e9 ? [1e9, 'tỷ'] : n >= 1e6 ? [1e6, 'tr'] : n >= 1e3 ? [1e3, 'k'] : [1, '']
  return new Intl.NumberFormat('vi-VN', { maximumFractionDigits: 2 }).format(n / div) + unit
}
/** Làm tròn lên mốc "đẹp" để trục chia 4 phần ra số chẵn */
export const niceMax = (v) => {
  if (v <= 0) return 4
  const p = 10 ** Math.floor(Math.log10(v))
  return [1, 2, 4, 6, 8, 10].find((m) => m * p >= v) * p
}
