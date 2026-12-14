import { ref } from 'vue'
import type { ToastTone } from '@/types/film'

export interface ToastAction {
	label: string
	onClick: () => void
}

export interface ToastOptions {
	tone?: ToastTone
	action?: ToastAction
}

export interface ToastItem {
	id: string
	message: string
	tone: ToastTone
	action?: ToastAction
}

const MAX_VISIBLE = 2
const AUTO_DISMISS_MS = 4000

const queue = ref<ToastItem[]>([])
const timers = new Map<string, ReturnType<typeof setTimeout>>()

let seq = 0

function dismiss(id: string) {
	const timer = timers.get(id)
	if (timer) {
		clearTimeout(timer)
		timers.delete(id)
	}
	queue.value = queue.value.filter(t => t.id !== id)
}

function show(message: string, opts: ToastOptions = {}): string {
	const id = `mc-toast-${++seq}`
	const item: ToastItem = {
		id,
		message,
		tone: opts.tone ?? 'neutral',
		action: opts.action,
	}

	while (queue.value.length >= MAX_VISIBLE) {
		const oldest = queue.value[0]
		if (oldest) dismiss(oldest.id)
		else break
	}

	queue.value = [...queue.value, item]
	const timer = setTimeout(() => dismiss(id), AUTO_DISMISS_MS)
	timers.set(id, timer)
	return id
}

export const toast = {
	items: queue,
	show,
	dismiss,
}

export function useToast() {
	return toast
}
