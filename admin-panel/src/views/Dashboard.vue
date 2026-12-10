<template>
  <div class="dash">
    <div v-if="modes.length > 1" class="seg mode-seg" role="group" aria-label="Chế độ xem">
      <button v-for="t in modes" :key="t[0]" type="button" :class="{ on: mode === t[0] }" :aria-pressed="mode === t[0]" @click="mode = t[0]">{{ t[1] }}</button>
    </div>

    <Reports v-if="mode === 'report'" />

    <template v-else>
      <div class="ph">
        <div><h1>Bảng điều khiển</h1><p>Tổng quan hoạt động cửa hàng · {{ RANGES[range][1] }}</p></div>
        <div class="seg" role="group" aria-label="Khoảng thời gian">
          <button v-for="(r, key) in RANGES" :key="key" type="button" :class="{ on: range === key }" :aria-pressed="range === key" @click="pick(key)">{{ r[0] }}</button>
        </div>
      </div>

      <div v-if="error" class="errmsg" role="alert">{{ error }} <button type="button" class="btn sm" @click="load">Thử lại</button></div>

      <div v-if="!d && !error" aria-busy="true" aria-label="Đang tải">
        <div class="kpis"><div v-for="n in 4" :key="n" class="skel" style="height:112px"></div></div>
        <div class="cols"><div class="skel" style="height:330px"></div><div class="skel" style="height:330px"></div></div>
      </div>

      <div v-else-if="d" :class="{ stale: loading }">
        <div class="kpis">
          <component :is="k.to ? 'router-link' : 'div'" v-for="k in kpis" :key="k.label" :to="k.to" class="stat" :class="k.tone">
            <span class="stat-ic"><Icon :name="k.icon" /></span>
            <small>{{ k.label }}</small>
            <b>{{ k.value }}</b>
            <em>{{ k.sub }}</em>
          </component>
        </div>

        <div class="cols">
          <section class="card">
            <h3>Doanh thu theo ngày <small v-if="peak" class="muted">Cao nhất {{ money(peak) }}</small></h3>
            <RevenueChart :series="d.series" />
          </section>
          <section class="card">
            <h3>Sản phẩm bán chạy <button v-if="auth.can('report:read')" type="button" class="link" @click="mode = 'report'">Xem báo cáo</button></h3>
            <div v-if="!d.top_products.length" class="empty">Chưa có dữ liệu bán hàng.</div>
            <ol v-else class="list">
              <li v-for="(p, i) in d.top_products" :key="i" class="top-p">
                <span class="idx">{{ i + 1 }}</span>
                <div class="main"><span class="clip" :title="p.product_name">{{ p.product_name }}</span><div class="meter"><i :style="{ width: (p.qty / topMax) * 100 + '%' }"></i></div></div>
                <div class="end"><strong>{{ p.qty }} đôi</strong><small>{{ money(Number(p.revenue)) }}</small></div>
              </li>
            </ol>
          </section>
        </div>

        <div class="cols eq">
          <section class="card">
            <h3>Sắp hết hàng <router-link v-if="auth.can('inventory:read')" to="/inventory">Xem kho</router-link></h3>
            <div v-if="!d.low_stock.length" class="empty">Tồn kho ổn, không có cảnh báo.</div>
            <ul v-else class="list">
              <li v-for="l in d.low_stock" :key="l.sku">
                <div class="main"><span class="clip" :title="l.name">{{ l.name }}</span><small>Size {{ l.size }} · {{ l.sku }}</small></div>
                <span class="pill" :class="l.available <= 0 ? 'p-red' : 'p-yellow'">{{ l.available <= 0 ? 'Hết hàng' : `Còn ${l.available}` }}</span>
              </li>
            </ul>
          </section>
          <section class="card">
            <h3>Đơn hàng mới nhất <router-link v-if="auth.can('order:read')" to="/orders">Tất cả</router-link></h3>
            <div v-if="!d.latest_orders.length" class="empty">Chưa có đơn hàng nào.</div>
            <ul v-else class="list">
              <li v-for="o in d.latest_orders" :key="o.id">
                <div class="main"><router-link class="code" :to="`/orders/${o.id}`">{{ o.code }}</router-link><small class="clip">{{ o.customer_name }} · {{ dt(o.placed_at) }}</small></div>
                <div class="end"><strong>{{ money(o.grand_total) }}</strong><Pill :map="ORDER_STATUS" :value="o.status" /></div>
              </li>
            </ul>
          </section>
        </div>
      </div>
    </template>
  </div>
</template>

<script setup>
import { computed, onMounted, ref } from 'vue'
import { useRoute } from 'vue-router'
import api, { dt, money, ORDER_STATUS } from '../api'
import { useAuthStore } from '../stores/auth'
import Icon from '../components/Icon.vue'
import Pill from '../components/Pill.vue'
import RevenueChart from '../components/RevenueChart.vue'
import Reports from './Reports.vue'

const RANGES = { today: ['Hôm nay', 'hôm nay'], '7d': ['7 ngày', '7 ngày qua'], '30d': ['30 ngày', '30 ngày qua'], '90d': ['90 ngày', '90 ngày qua'] }
const route = useRoute()
const auth = useAuthStore()
const d = ref(null)
const range = ref('7d')
const loading = ref(false)
const error = ref('')
const modes = [['overview', 'Tổng quan'], ...(auth.can('report:read') ? [['report', 'Báo cáo chi tiết']] : [])]
const mode = ref(route.query.tab === 'report' && auth.can('report:read') ? 'report' : 'overview')

const peak = computed(() => Math.max(0, ...(d.value?.series || []).map((s) => s.revenue)))
const topMax = computed(() => Math.max(1, ...(d.value?.top_products || []).map((p) => Number(p.qty))))
const kpis = computed(() => {
  const { kpi, series } = d.value
  const label = RANGES[range.value][1]
  return [
    { icon: 'money', label: 'Doanh thu', value: money(kpi.revenue), sub: `Trung bình ${money(Math.round(kpi.revenue / Math.max(1, series.length)))}/ngày` },
    { icon: 'orders', label: 'Số đơn hàng', value: kpi.orders, sub: `Giá trị TB ${money(kpi.orders ? Math.round(kpi.revenue / kpi.orders) : 0)}/đơn` },
    { icon: 'clock', label: 'Đơn chờ xác nhận', value: kpi.pending_orders, sub: kpi.pending_orders ? 'Xử lý ngay →' : 'Không còn đơn tồn', tone: kpi.pending_orders ? 'warn' : '', to: auth.can('order:read') ? '/orders' : undefined },
    { icon: 'userPlus', label: 'Khách hàng mới', value: kpi.new_customers, sub: `Đăng ký ${label}` },
  ]
})

let seq = 0
async function load() {
  const mine = ++seq // bỏ qua phản hồi cũ khi đổi khoảng thời gian liên tiếp
  loading.value = true
  error.value = ''
  try {
    const res = await api.get('/admin/dashboard/summary', { params: { range: range.value } })
    if (mine === seq) d.value = res.data.data
  } catch (e) {
    if (mine === seq) { d.value = null; error.value = e.message }
  } finally {
    if (mine === seq) loading.value = false
  }
}
function pick(key) { range.value = key; load() }
onMounted(load)
</script>
