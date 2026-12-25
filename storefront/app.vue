<template>
  <NuxtLoadingIndicator color="var(--brand)" :height="3" />
  <NuxtLayout>
    <NuxtPage />
  </NuxtLayout>
  <div v-if="ui.toast" class="toast">{{ ui.toast }}</div>
</template>

<script setup lang="ts">
const ui = useUiStore()
useHead({ titleTemplate: (t) => (t ? `${t} · SoleHouse` : 'SoleHouse – Đồ thể thao chính hãng') })
</script>
