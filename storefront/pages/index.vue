<template>
  <div class="container">
    <section class="hero">
      <div class="txt">
        <span class="tag">{{ hero?.title || 'BỘ SƯU TẬP THU ĐÔNG 2026' }}</span>
        <h1>{{ hero?.heading || 'Bước đi tự tin,\ntừng nhịp chạy.' }}</h1>
        <p>{{ hero?.description || 'Hàng nghìn sản phẩm thể thao chính hãng từ Nike, Adidas, Under Armour, Vans… giảm đến 40% cho khách hàng mới.' }}</p>
        <NuxtLink class="btn brand" :to="hero?.link || '/san-pham'">Mua ngay →</NuxtLink>
        <NuxtLink class="btn ghost" to="/khuyen-mai" style="margin-left:8px">Xem khuyến mãi</NuxtLink>
      </div>
      <div class="shoe">
        <picture v-if="hero?.image">
          <source v-if="hero.mobile_image" media="(max-width:900px)" :srcset="hero.mobile_image" />
          <img :src="hero.image" :alt="hero.title" />
        </picture>
        <!-- Banner chưa có ảnh → dùng ảnh thật của sản phẩm mới về (từ dữ liệu crawl), không dùng hình minh họa -->
        <NuxtLink v-else-if="heroProduct" :to="`/san-pham/${heroProduct.slug}`" class="hero-prod"><img :src="heroProduct.image.url" :alt="heroProduct.name" /></NuxtLink>
      </div>
    </section>

    <div class="perks">
      <div class="perk"><b>🚚 Giao nhanh 2-4 ngày</b>Toàn quốc, kiểm tra hàng khi nhận</div>
      <div class="perk"><b>🔄 Đổi size miễn phí</b>Trong 7 ngày kể từ khi nhận</div>
      <div class="perk"><b>✅ Chính hãng 100%</b>Hoàn tiền 200% nếu phát hiện hàng giả</div>
      <div class="perk"><b>💳 Thanh toán linh hoạt</b>COD hoặc ví MoMo</div>
    </div>

    <section class="sec">
      <div class="sec-h"><h2>Danh mục nổi bật</h2><NuxtLink to="/san-pham">Xem tất cả</NuxtLink></div>
      <div class="cats"><NuxtLink v-for="c in home?.categories" :key="c.id" class="cat" :to="`/danh-muc/${c.slug}`">{{ c.name }}<img v-if="c.image" :src="c.image.sm" :alt="c.name" loading="lazy" decoding="async" /></NuxtLink></div>
    </section>

    <section class="sec">
      <div class="sec-h"><h2>Hàng mới về</h2><NuxtLink to="/san-pham?sort=newest">Xem thêm</NuxtLink></div>
      <ProductGrid :items="home?.new_arrivals ?? []" />
    </section>

    <template v-if="promos.length">
      <section v-for="b in promos" :key="b.id" class="promo sec">
        <div><h2>{{ b.heading || b.title }}</h2><p v-if="b.description">{{ b.description }}</p><NuxtLink class="btn brand" :to="b.link || '/san-pham'">Xem ngay</NuxtLink></div>
        <picture v-if="b.image">
          <source v-if="b.mobile_image" media="(max-width:900px)" :srcset="b.mobile_image" />
          <img :src="b.image" :alt="b.title" />
        </picture>
      </section>
    </template>
    <section v-else-if="home?.flash_sale" class="promo">
      <div><h2>{{ home.flash_sale.name }}</h2><p>Giảm {{ home.flash_sale.type === 'percent' ? home.flash_sale.value + '%' : money(home.flash_sale.value) }} · Số lượng có hạn</p></div>
      <NuxtLink class="btn brand" to="/khuyen-mai">Săn sale ngay</NuxtLink>
    </section>

    <section class="sec">
      <div class="sec-h"><h2>Bán chạy nhất</h2><NuxtLink to="/san-pham?sort=best_seller">Xem thêm</NuxtLink></div>
      <ProductGrid :items="home?.best_sellers ?? []" />
    </section>

    <section class="sec">
      <div class="sec-h"><h2>Thương hiệu</h2></div>
      <div class="cats"><NuxtLink v-for="b in (home?.brands ?? []).slice(0, 8)" :key="b.id" class="cat" :to="`/san-pham?brand=${b.slug}`">{{ b.name.toUpperCase() }}</NuxtLink></div>
    </section>

    <section class="promo" style="background:#e8472b">
      <div><h2>Nhận ngay voucher 100.000đ</h2><p style="color:#ffe0d9">Đăng ký email để nhận ưu đãi và tin hàng mới.</p></div>
      <form class="nl" @submit.prevent="subscribe"><input v-model="email" type="email" required placeholder="Email của bạn" /><button class="btn" type="submit">Đăng ký</button></form>
    </section>
    <div v-if="msg" class="okmsg" style="margin-top:12px">{{ msg }}</div>

    <div v-if="popup" class="popup" @click.self="popup = null">
      <div class="box">
        <button class="x" aria-label="Đóng" @click="popup = null">✕</button>
        <picture v-if="popup.image">
          <source v-if="popup.mobile_image" media="(max-width:900px)" :srcset="popup.mobile_image" />
          <img :src="popup.image" :alt="popup.title" />
        </picture>
        <h2>{{ popup.heading || popup.title }}</h2>
        <p v-if="popup.description">{{ popup.description }}</p>
        <NuxtLink class="btn brand" :to="popup.link || '/san-pham'">Xem ngay</NuxtLink>
      </div>
    </div>
  </div>
</template>

<script setup lang="ts">
const { $api } = useNuxtApp()
const { data: home } = await useAsyncData('home', async () => (await $api('/home')).data)
const hero = computed(() => home.value?.banners?.find((b: any) => b.position === 'hero'))
const heroProduct = computed(() => (home.value?.new_arrivals ?? []).find((p: any) => p.image?.url))
const promos = computed(() => home.value?.banners?.filter((b: any) => b.position === 'promo') ?? [])
// popup chỉ hiện 1 lần cho mỗi phiên trình duyệt
const popup = ref<any>(null)
onMounted(() => {
  const banner = home.value?.banners?.find((b: any) => b.position === 'popup')
  if (!banner || sessionStorage.getItem('popup-seen') === String(banner.id)) return
  popup.value = banner
  sessionStorage.setItem('popup-seen', String(banner.id))
})
const email = ref(''); const msg = ref('')
async function subscribe() {
  await $api('/newsletter', { method: 'POST', body: { email: email.value } })
  msg.value = 'Cảm ơn bạn! Voucher sẽ được gửi qua email.'; email.value = ''
}
useSeoMeta({ title: 'Đồ thể thao chính hãng', ogTitle: 'SoleHouse – Đồ thể thao chính hãng' })
</script>
