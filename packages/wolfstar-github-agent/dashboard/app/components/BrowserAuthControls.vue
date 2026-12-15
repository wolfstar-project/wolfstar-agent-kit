<script setup lang="ts">
defineOptions({ inheritAttrs: false })
/** In the sidebar the control is a labelled row, elsewhere an icon. */
const { labelled = false } = defineProps<{ labelled?: boolean }>()
const auth = useBrowserAuth()
const open = ref(false)
const error = ref('')
function confirmSignOut() {
  error.value = ''
  open.value = true
}
async function signOut() {
  error.value = ''
  await auth.logout()
  error.value = auth.error.value
  if (!auth.error.value) open.value = false
}
</script>
<template>
  <div v-bind="$attrs">
    <UButton
      aria-label="Sign out"
      title="Sign out"
      icon="i-octicon-sign-out-16"
      color="neutral"
      variant="ghost"
      :label="labelled ? 'Sign out' : undefined"
      :class="
        labelled
          ? 'h-9 w-full justify-start gap-3 rounded-md px-2.5 text-sm font-medium text-muted hover:bg-accented/50 hover:text-highlighted'
          : 'size-9 justify-center rounded-md'
      "
      :disabled="auth.pending.value !== null"
      @click="confirmSignOut"
    />
  </div>
  <ConfirmModal
    v-model:open="open"
    title="Sign out?"
    consequence="End your dashboard session on this browser?"
    confirm-label="Yes, sign out"
    :pending="auth.pending.value === 'logout'"
    :error="error || null"
    @confirm="signOut"
  />
</template>
