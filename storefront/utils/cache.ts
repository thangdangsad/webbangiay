import type { NuxtApp } from '#app'

/**
 * getCachedData cho dữ liệu ít đổi (danh mục, thương hiệu, màu/size, thông tin cửa hàng):
 * đã tải một lần (SSR hoặc lần chuyển trang trước) thì dùng lại, không gọi API mỗi lần chuyển trang.
 * Mặc định Nuxt chỉ dùng lại khi hydrate, nên mỗi lần bấm menu đều chờ gọi lại các API này.
 */
export const keepCached = (key: string, nuxtApp: NuxtApp) => nuxtApp.payload.data[key] ?? nuxtApp.static.data[key]
