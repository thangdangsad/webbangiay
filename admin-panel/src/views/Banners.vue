<template>
  <ResourcePage endpoint="banners" title="Banner" subtitle="Ảnh và chữ trên trang chủ. Vị trí Đầu trang và Popup chỉ hiện 1 banner: cái có thứ tự nhỏ nhất đang bật." noun="banner" write-perm="marketing:manage"
    :columns="[{ key: 'image', label: 'Ảnh', type: 'img' }, { key: 'title', label: 'Nhãn' }, { key: 'position', label: 'Vị trí', format: (v) => POSITIONS[v] }, { key: 'sort_order', label: 'Thứ tự' }, { key: 'ends_at', label: 'Hết hạn', type: 'date' }, { key: 'is_active', label: 'Trạng thái', type: 'bool' }]"
    :fields="[{ key: 'position', label: 'Vị trí', type: 'select', options: Object.entries(POSITIONS) }, { key: 'title', label: 'Nhãn nhỏ *' },
      { key: 'heading', label: 'Tiêu đề lớn', type: 'textarea', full: true, help: 'Xuống dòng để ngắt tiêu đề. Để trống thì dùng chữ mặc định.' }, { key: 'description', label: 'Mô tả', type: 'textarea', full: true },
      { key: 'image_path', label: 'Ảnh (máy tính)', type: 'image', help: 'Nên dùng PNG/WebP nền trong suốt' }, { key: 'mobile_image_path', label: 'Ảnh (điện thoại, không bắt buộc)', type: 'image' },
      { key: 'link', label: 'Link khi bấm', placeholder: '/san-pham' }, { key: 'sort_order', label: 'Thứ tự', type: 'number' },
      { key: 'starts_at', label: 'Bắt đầu', type: 'datetime' }, { key: 'ends_at', label: 'Kết thúc', type: 'datetime' }, { key: 'is_active', label: 'Kích hoạt', type: 'bool' }]"
    :to-form="(base) => ({ ...base, image_path_url: base.image, mobile_image_path_url: base.mobile_image })"
    :defaults="{ position: 'hero', sort_order: 0, is_active: true }">
    <template #form-extra="{ form }">
      <div class="fld">
        <label>Xem trước</label>
        <div class="bn-prev" :class="form.position">
          <div class="bn-txt">
            <span class="bn-tag">{{ form.title || 'Nhãn nhỏ' }}</span>
            <h3>{{ form.heading || (form.position === 'hero' ? 'Bước đi tự tin,\ntừng nhịp chạy.' : form.title) }}</h3>
            <p v-if="form.description">{{ form.description }}</p>
            <span class="bn-btn">{{ form.position === 'hero' ? 'Mua ngay →' : 'Xem ngay' }}</span>
          </div>
          <div class="bn-img"><img v-if="form.image_path_url" :src="form.image_path_url" alt="" /><span v-else class="noimg">Chưa có ảnh</span></div>
        </div>
      </div>
    </template>
  </ResourcePage>
</template>
<script setup>
import ResourcePage from '../components/ResourcePage.vue'
const POSITIONS = { hero: 'Đầu trang chủ', promo: 'Giữa trang chủ', popup: 'Popup' }
</script>
<style scoped>
.bn-prev{display:grid;grid-template-columns:1.1fr 1fr;align-items:center;border-radius:14px;overflow:hidden;background:linear-gradient(120deg,#fde7e1,#f6efe9 55%,#e8eefc);color:#111827}
.bn-prev.promo,.bn-prev.popup{background:#1f2937;color:#fff}
.bn-txt{padding:20px}
.bn-txt h3{font-size:22px;line-height:1.15;margin:10px 0;white-space:pre-line}
.bn-txt p{font-size:12px;opacity:.75;margin-bottom:10px}
.bn-tag{background:#fff;color:#e8472b;border-radius:999px;padding:3px 10px;font-size:11px;font-weight:700}
.bn-btn{display:inline-block;background:#e8472b;color:#fff;border-radius:8px;padding:6px 12px;font-size:12px;font-weight:700}
.bn-img{height:180px;display:grid;place-items:center;font-size:90px;overflow:hidden}
.bn-img img{width:100%;height:180px;object-fit:contain}
.bn-img .noimg{font-size:13px;color:#6b7280}
</style>
