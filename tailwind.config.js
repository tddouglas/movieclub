import mcPreset from './tailwind.preset.js'

/** @type {import('tailwindcss').Config} */
export default {
	presets: [mcPreset],
	content: [
		"./index.html",
		"./src/**/*.{vue,js,ts,jsx,tsx}",
	],
	plugins: [],
}
