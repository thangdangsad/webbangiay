<template>
  <div v-if="!hasData" class="empty chart-empty">Chưa có doanh thu trong khoảng thời gian này.</div>
  <figure v-else class="rc">
    <div class="rc-y" aria-hidden="true"><span v-for="t in ticks" :key="t" :style="{ bottom: (t / top) * 100 + '%' }">{{ shortMoney(t) }}</span></div>
    <div class="rc-plot" tabindex="0" role="group" aria-label="Biểu đồ doanh thu theo ngày. Dùng phím mũi tên trái, phải để xem từng ngày." @keydown.left.prevent="step(-1)" @keydown.right.prevent="step(1)" @mouseleave="active = null" @blur="active = null">
      <i v-for="t in ticks" :key="t" class="rc-grid" :style="{ bottom: (t / top) * 100 + '%' }"></i>
      <div v-for="(s, i) in series" :key="s.date" class="rc-col" :class="{ on: active === i }" @mouseenter="active = i" @click="active = i">
        <b :style="{ height: (s.revenue / top) * 100 + '%' }"></b>
        <span v-if="i % every === 0" class="rc-x">{{ day(s.date) }}</span>
      </div>
      <div v-if="current" class="rc-tip" :style="tipStyle" aria-live="polite"><small>{{ day(current.date) }}</small><strong>{{ money(current.revenue) }}</strong><small>{{ current.orders }} đơn</small></div>
    </div>
    <table class="sr-only"><caption>Doanh thu theo ngày</caption><thead><tr><th>Ngày</th><th>Số đơn</th><th>Doanh thu</th></tr></thead><tbody><tr v-for="s in series" :key="s.date"><td>{{ day(s.date) }}</td><td>{{ s.orders }}</td><td>{{ money(s.revenue) }}</td></tr></tbody></table>
  </figure>
</template>

<script setup>
import { computed, ref, watch } from 'vue'
import { money, shortMoney, niceMax } from '../format'
const props = defineProps({ series: { type: Array, default: () => [] } })
const active = ref(null)
watch(() => props.series, () => (active.value = null))
const hasData = computed(() => props.series.some((s) => s.revenue > 0))
const top = computed(() => niceMax(Math.max(0, ...props.series.map((s) => s.revenue))))
const ticks = computed(() => [0, 1, 2, 3, 4].map((i) => (top.value / 4) * i))
const every = computed(() => Math.max(1, Math.ceil(props.series.length / 8)))
const current = computed(() => (active.value === null ? null : props.series[active.value]))
// Tooltip dịch dần theo vị trí cột để không tràn ra ngoài hai mép biểu đồ
const tipStyle = computed(() => { const p = ((active.value + 0.5) / props.series.length) * 100; return { left: p + '%', transform: `translateX(-${p}%)` } })
const day = (d) => `${d.slice(8)}/${d.slice(5, 7)}`
const step = (n) => { const last = props.series.length - 1; active.value = active.value === null ? (n > 0 ? 0 : last) : Math.min(last, Math.max(0, active.value + n)) }
</script>
