/** Trang quay về sau đăng nhập/đăng ký. Chỉ nhận đường dẫn nội bộ để tránh bị chuyển sang site khác. */
export const backTo = (v: unknown): string => (typeof v === 'string' && /^\/(?![/\\])/.test(v) ? v : '/')
