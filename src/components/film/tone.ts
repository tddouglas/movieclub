import type { FilmVM } from '@/types/film'

const HEX = /^#([0-9a-f]{6})$/i
const LIGHTNESS = 0.17
const MAX_SATURATION = 0.55

function hueAndSaturation(hex: string): [number, number] {
	const channels = [1, 3, 5].map(start => parseInt(hex.slice(start, start + 2), 16) / 255)
	const [r, g, b] = channels
	const max = Math.max(r, g, b)
	const min = Math.min(r, g, b)
	const delta = max - min
	if (delta === 0) return [0, 0]
	const lightness = (max + min) / 2
	const saturation = delta / (1 - Math.abs(2 * lightness - 1))
	const sector = max === r ? ((g - b) / delta) % 6 : max === g ? (b - r) / delta + 2 : (r - g) / delta + 4
	return [(sector * 60 + 360) % 360, saturation]
}

// A film with no usable still gets its own dominant color, darkened so the title in Print White stays AA.
// Colors that are not plain hex (or missing) fall back to the film's tone token, then to ink.
export function typeCardColor(film: FilmVM): string {
	const color = film.dominantColor
	if (color && HEX.test(color)) {
		const [hue, saturation] = hueAndSaturation(color)
		return `hsl(${hue.toFixed(1)} ${(Math.min(saturation, MAX_SATURATION) * 100).toFixed(1)}% ${LIGHTNESS * 100}%)`
	}
	return `var(--mc-tone-${film.tone ?? 'ink'})`
}
