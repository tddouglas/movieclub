export type FilmTone = 'red' | 'gold' | 'teal' | 'ink'

export interface FilmVM {
	id: string
	title: string
	year?: number | null
	director?: string | null
	runtimeMinutes?: number | null
	backdropPath?: string | null
	posterPath?: string | null
	tone?: FilmTone | null
	dominantColor?: string | null
}

export interface MemberVM {
	id: string
	name: string
	headshotUrl?: string | null
}

export interface FilmStripFrame {
	film?: FilmVM
	missed?: boolean
	label?: string
}

export interface StatHero {
	value: string | number
	sentence: string
	subsentence?: string
}

export interface StatItem {
	value: string | number
	caption: string
}

export type BallotCellState = 'default' | 'selected' | 'feature' | 'closed'
export type RsvpStatus = 'going' | 'maybe' | 'cant'
export type ChipTone = 'going' | 'spotlight' | 'action' | 'neutral'
export type ToastTone = 'neutral' | 'going' | 'danger'
