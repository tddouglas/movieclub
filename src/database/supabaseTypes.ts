// Can be downloaded from supabase dashboard `https://supabase.com/dashboard/project/pfzjqlnqszkkvaqonyge/api?page=tables-intro`
export type Json =
	| string
	| number
	| boolean
	| null
	| { [key: string]: Json | undefined }
	| Json[]

export type Database = {
	graphql_public: {
		Tables: {
			[_ in never]: never
		}
		Views: {
			[_ in never]: never
		}
		Functions: {
			graphql: {
				Args: {
					extensions?: Json
					operationName?: string
					query?: string
					variables?: Json
				}
				Returns: Json
			}
		}
		Enums: {
			[_ in never]: never
		}
		CompositeTypes: {
			[_ in never]: never
		}
	}
	public: {
		Tables: {
			club_members: {
				Row: {
					active: boolean
					club_id: string
					club_title: string | null
					joined_at: string
					removed_at: string | null
					role: string
					rotation_position: number | null
					user_id: string
				}
				Insert: {
					active?: boolean
					club_id: string
					club_title?: string | null
					joined_at?: string
					removed_at?: string | null
					role?: string
					rotation_position?: number | null
					user_id: string
				}
				Update: {
					active?: boolean
					club_id?: string
					club_title?: string | null
					joined_at?: string
					removed_at?: string | null
					role?: string
					rotation_position?: number | null
					user_id?: string
				}
				Relationships: [
					{
						foreignKeyName: "club_members_club_id_fkey"
						columns: ["club_id"]
						isOneToOne: false
						referencedRelation: "clubs"
						referencedColumns: ["id"]
					},
					{
						foreignKeyName: "club_members_user_id_fkey"
						columns: ["user_id"]
						isOneToOne: false
						referencedRelation: "users"
						referencedColumns: ["id"]
					},
				]
			}
			club_sessions: {
				Row: {
					club_id: string
					created_at: string | null
					date: string
					id: string
					location: string | null
					poll_id: string | null
					reel_number: number
					rsvp_reminder_sent_at: string | null
					screening_at: string | null
					season_id: string | null
					winning_movie_id: string | null
				}
				Insert: {
					club_id: string
					created_at?: string | null
					date: string
					id?: string
					location?: string | null
					poll_id?: string | null
					reel_number: number
					rsvp_reminder_sent_at?: string | null
					screening_at?: string | null
					season_id?: string | null
					winning_movie_id?: string | null
				}
				Update: {
					club_id?: string
					created_at?: string | null
					date?: string
					id?: string
					location?: string | null
					poll_id?: string | null
					reel_number?: number
					rsvp_reminder_sent_at?: string | null
					screening_at?: string | null
					season_id?: string | null
					winning_movie_id?: string | null
				}
				Relationships: [
					{
						foreignKeyName: "club_sessions_club_id_fkey"
						columns: ["club_id"]
						isOneToOne: false
						referencedRelation: "clubs"
						referencedColumns: ["id"]
					},
					{
						foreignKeyName: "fk_club_sessions_movie"
						columns: ["winning_movie_id"]
						isOneToOne: false
						referencedRelation: "movies"
						referencedColumns: ["id"]
					},
					{
						foreignKeyName: "fk_club_sessions_poll"
						columns: ["poll_id"]
						isOneToOne: true
						referencedRelation: "polls"
						referencedColumns: ["id"]
					},
					{
						foreignKeyName: "fk_club_sessions_season"
						columns: ["season_id"]
						isOneToOne: false
						referencedRelation: "seasons"
						referencedColumns: ["id"]
					},
				]
			}
			clubs: {
				Row: {
					created_at: string
					created_by: string | null
					default_location: string | null
					id: string
					invite_code: string
					name: string
					org_chart_path: string | null
					screening_time: string | null
					screening_weekday: number | null
					timezone: string
					voting_hours: number
				}
				Insert: {
					created_at?: string
					created_by?: string | null
					default_location?: string | null
					id?: string
					invite_code?: string
					name: string
					org_chart_path?: string | null
					screening_time?: string | null
					screening_weekday?: number | null
					timezone?: string
					voting_hours?: number
				}
				Update: {
					created_at?: string
					created_by?: string | null
					default_location?: string | null
					id?: string
					invite_code?: string
					name?: string
					org_chart_path?: string | null
					screening_time?: string | null
					screening_weekday?: number | null
					timezone?: string
					voting_hours?: number
				}
				Relationships: [
					{
						foreignKeyName: "clubs_created_by_fkey"
						columns: ["created_by"]
						isOneToOne: false
						referencedRelation: "users"
						referencedColumns: ["id"]
					},
				]
			}
			movies: {
				Row: {
					backdrop_path: string | null
					created_at: string
					director: string | null
					dominant_color: string | null
					id: string
					overview: string | null
					poster_path: string | null
					runtime_minutes: number | null
					title: string
					tmdb_id: number | null
					tone: string | null
					year: number | null
				}
				Insert: {
					backdrop_path?: string | null
					created_at?: string
					director?: string | null
					dominant_color?: string | null
					id?: string
					overview?: string | null
					poster_path?: string | null
					runtime_minutes?: number | null
					title: string
					tmdb_id?: number | null
					tone?: string | null
					year?: number | null
				}
				Update: {
					backdrop_path?: string | null
					created_at?: string
					director?: string | null
					dominant_color?: string | null
					id?: string
					overview?: string | null
					poster_path?: string | null
					runtime_minutes?: number | null
					title?: string
					tmdb_id?: number | null
					tone?: string | null
					year?: number | null
				}
				Relationships: []
			}
			notifications: {
				Row: {
					club_id: string | null
					created_at: string
					id: string
					kind: string
					payload: Json
					read_at: string | null
					user_id: string
				}
				Insert: {
					club_id?: string | null
					created_at?: string
					id?: string
					kind: string
					payload?: Json
					read_at?: string | null
					user_id: string
				}
				Update: {
					club_id?: string | null
					created_at?: string
					id?: string
					kind?: string
					payload?: Json
					read_at?: string | null
					user_id?: string
				}
				Relationships: [
					{
						foreignKeyName: "notifications_club_id_fkey"
						columns: ["club_id"]
						isOneToOne: false
						referencedRelation: "clubs"
						referencedColumns: ["id"]
					},
					{
						foreignKeyName: "notifications_user_id_fkey"
						columns: ["user_id"]
						isOneToOne: false
						referencedRelation: "users"
						referencedColumns: ["id"]
					},
				]
			}
			poll_options: {
				Row: {
					created_at: string | null
					id: string
					movie_id: string | null
					poll_id: string
					position: number
					text: string
				}
				Insert: {
					created_at?: string | null
					id?: string
					movie_id?: string | null
					poll_id: string
					position?: number
					text: string
				}
				Update: {
					created_at?: string | null
					id?: string
					movie_id?: string | null
					poll_id?: string
					position?: number
					text?: string
				}
				Relationships: [
					{
						foreignKeyName: "fk_poll_options_poll"
						columns: ["poll_id"]
						isOneToOne: false
						referencedRelation: "polls"
						referencedColumns: ["id"]
					},
					{
						foreignKeyName: "poll_options_movie_id_fkey"
						columns: ["movie_id"]
						isOneToOne: false
						referencedRelation: "movies"
						referencedColumns: ["id"]
					},
				]
			}
			poll_votes: {
				Row: {
					cast_at: string | null
					id: string
					poll_id: string
					poll_option_id: string
					user_id: string
				}
				Insert: {
					cast_at?: string | null
					id?: string
					poll_id: string
					poll_option_id: string
					user_id: string
				}
				Update: {
					cast_at?: string | null
					id?: string
					poll_id?: string
					poll_option_id?: string
					user_id?: string
				}
				Relationships: [
					{
						foreignKeyName: "fk_poll_votes_option"
						columns: ["poll_option_id"]
						isOneToOne: false
						referencedRelation: "poll_options"
						referencedColumns: ["id"]
					},
					{
						foreignKeyName: "fk_poll_votes_option"
						columns: ["poll_option_id"]
						isOneToOne: false
						referencedRelation: "vote_counts_by_option"
						referencedColumns: ["poll_option_id"]
					},
					{
						foreignKeyName: "fk_poll_votes_poll"
						columns: ["poll_id"]
						isOneToOne: false
						referencedRelation: "polls"
						referencedColumns: ["id"]
					},
					{
						foreignKeyName: "fk_poll_votes_user"
						columns: ["user_id"]
						isOneToOne: false
						referencedRelation: "users"
						referencedColumns: ["id"]
					},
				]
			}
			polls: {
				Row: {
					active: boolean | null
					closed_at: string | null
					closes_at: string | null
					closing_reminder_sent_at: string | null
					club_id: string
					created_at: string | null
					id: string
					nominator_id: string | null
					note: string | null
					question: string
					winning_option_id: string | null
				}
				Insert: {
					active?: boolean | null
					closed_at?: string | null
					closes_at?: string | null
					closing_reminder_sent_at?: string | null
					club_id: string
					created_at?: string | null
					id?: string
					nominator_id?: string | null
					note?: string | null
					question: string
					winning_option_id?: string | null
				}
				Update: {
					active?: boolean | null
					closed_at?: string | null
					closes_at?: string | null
					closing_reminder_sent_at?: string | null
					club_id?: string
					created_at?: string | null
					id?: string
					nominator_id?: string | null
					note?: string | null
					question?: string
					winning_option_id?: string | null
				}
				Relationships: [
					{
						foreignKeyName: "polls_club_id_fkey"
						columns: ["club_id"]
						isOneToOne: false
						referencedRelation: "clubs"
						referencedColumns: ["id"]
					},
					{
						foreignKeyName: "polls_nominator_id_fkey"
						columns: ["nominator_id"]
						isOneToOne: false
						referencedRelation: "users"
						referencedColumns: ["id"]
					},
					{
						foreignKeyName: "polls_winning_option_id_fkey"
						columns: ["winning_option_id"]
						isOneToOne: false
						referencedRelation: "poll_options"
						referencedColumns: ["id"]
					},
					{
						foreignKeyName: "polls_winning_option_id_fkey"
						columns: ["winning_option_id"]
						isOneToOne: false
						referencedRelation: "vote_counts_by_option"
						referencedColumns: ["poll_option_id"]
					},
				]
			}
			reviews: {
				Row: {
					body: string | null
					created_at: string
					id: string
					movie_id: string
					rating: number | null
					source: string
					source_url: string | null
					user_id: string
					watched_on: string | null
				}
				Insert: {
					body?: string | null
					created_at?: string
					id?: string
					movie_id: string
					rating?: number | null
					source?: string
					source_url?: string | null
					user_id?: string
					watched_on?: string | null
				}
				Update: {
					body?: string | null
					created_at?: string
					id?: string
					movie_id?: string
					rating?: number | null
					source?: string
					source_url?: string | null
					user_id?: string
					watched_on?: string | null
				}
				Relationships: [
					{
						foreignKeyName: "reviews_movie_id_fkey"
						columns: ["movie_id"]
						isOneToOne: false
						referencedRelation: "movies"
						referencedColumns: ["id"]
					},
					{
						foreignKeyName: "reviews_user_id_fkey"
						columns: ["user_id"]
						isOneToOne: false
						referencedRelation: "users"
						referencedColumns: ["id"]
					},
				]
			}
			rsvps: {
				Row: {
					session_id: string
					status: string
					updated_at: string
					user_id: string
				}
				Insert: {
					session_id: string
					status: string
					updated_at?: string
					user_id?: string
				}
				Update: {
					session_id?: string
					status?: string
					updated_at?: string
					user_id?: string
				}
				Relationships: [
					{
						foreignKeyName: "rsvps_session_id_fkey"
						columns: ["session_id"]
						isOneToOne: false
						referencedRelation: "club_sessions"
						referencedColumns: ["id"]
					},
					{
						foreignKeyName: "rsvps_session_id_fkey"
						columns: ["session_id"]
						isOneToOne: false
						referencedRelation: "session_attendance"
						referencedColumns: ["session_id"]
					},
					{
						foreignKeyName: "rsvps_user_id_fkey"
						columns: ["user_id"]
						isOneToOne: false
						referencedRelation: "users"
						referencedColumns: ["id"]
					},
				]
			}
			seasons: {
				Row: {
					attendance_tracked: boolean
					club_id: string
					end_date: string | null
					id: string
					name: string
					start_date: string | null
				}
				Insert: {
					attendance_tracked?: boolean
					club_id: string
					end_date?: string | null
					id?: string
					name: string
					start_date?: string | null
				}
				Update: {
					attendance_tracked?: boolean
					club_id?: string
					end_date?: string | null
					id?: string
					name?: string
					start_date?: string | null
				}
				Relationships: [
					{
						foreignKeyName: "seasons_club_id_fkey"
						columns: ["club_id"]
						isOneToOne: false
						referencedRelation: "clubs"
						referencedColumns: ["id"]
					},
				]
			}
			sleep_log: {
				Row: {
					created_at: string
					id: string
					logged_by: string | null
					session_id: string
					user_id: string
				}
				Insert: {
					created_at?: string
					id?: string
					logged_by?: string | null
					session_id: string
					user_id: string
				}
				Update: {
					created_at?: string
					id?: string
					logged_by?: string | null
					session_id?: string
					user_id?: string
				}
				Relationships: [
					{
						foreignKeyName: "sleep_log_logged_by_fkey"
						columns: ["logged_by"]
						isOneToOne: false
						referencedRelation: "users"
						referencedColumns: ["id"]
					},
					{
						foreignKeyName: "sleep_log_session_id_fkey"
						columns: ["session_id"]
						isOneToOne: false
						referencedRelation: "club_sessions"
						referencedColumns: ["id"]
					},
					{
						foreignKeyName: "sleep_log_session_id_fkey"
						columns: ["session_id"]
						isOneToOne: false
						referencedRelation: "session_attendance"
						referencedColumns: ["session_id"]
					},
					{
						foreignKeyName: "sleep_log_user_id_fkey"
						columns: ["user_id"]
						isOneToOne: false
						referencedRelation: "users"
						referencedColumns: ["id"]
					},
				]
			}
			users: {
				Row: {
					created_at: string
					display_name: string | null
					headshot_url: string | null
					id: string
					letterboxd_name: string | null
					letterboxd_username: string | null
					updated_at: string
				}
				Insert: {
					created_at?: string
					display_name?: string | null
					headshot_url?: string | null
					id?: string
					letterboxd_name?: string | null
					letterboxd_username?: string | null
					updated_at?: string
				}
				Update: {
					created_at?: string
					display_name?: string | null
					headshot_url?: string | null
					id?: string
					letterboxd_name?: string | null
					letterboxd_username?: string | null
					updated_at?: string
				}
				Relationships: []
			}
			watchlist_items: {
				Row: {
					added_on: string | null
					movie_id: string
					source: string
					user_id: string
				}
				Insert: {
					added_on?: string | null
					movie_id: string
					source?: string
					user_id?: string
				}
				Update: {
					added_on?: string | null
					movie_id?: string
					source?: string
					user_id?: string
				}
				Relationships: [
					{
						foreignKeyName: "watchlist_items_movie_id_fkey"
						columns: ["movie_id"]
						isOneToOne: false
						referencedRelation: "movies"
						referencedColumns: ["id"]
					},
					{
						foreignKeyName: "watchlist_items_user_id_fkey"
						columns: ["user_id"]
						isOneToOne: false
						referencedRelation: "users"
						referencedColumns: ["id"]
					},
				]
			}
		}
		Views: {
			session_attendance: {
				Row: {
					attended: boolean | null
					club_id: string | null
					date: string | null
					reel_number: number | null
					session_id: string | null
					source: string | null
					user_id: string | null
				}
				Relationships: [
					{
						foreignKeyName: "club_members_user_id_fkey"
						columns: ["user_id"]
						isOneToOne: false
						referencedRelation: "users"
						referencedColumns: ["id"]
					},
					{
						foreignKeyName: "club_sessions_club_id_fkey"
						columns: ["club_id"]
						isOneToOne: false
						referencedRelation: "clubs"
						referencedColumns: ["id"]
					},
				]
			}
			vote_counts_by_option: {
				Row: {
					count: number | null
					poll_id: string | null
					poll_option_id: string | null
				}
				Relationships: [
					{
						foreignKeyName: "fk_poll_options_poll"
						columns: ["poll_id"]
						isOneToOne: false
						referencedRelation: "polls"
						referencedColumns: ["id"]
					},
				]
			}
		}
		Functions: {
			ballot_defaults: {
				Args: { club_id: string }
				Returns: {
					closes_at: string
					location: string
					screening_at: string
				}[]
			}
			break_tie: {
				Args: { option_id: string; poll_id: string }
				Returns: {
					active: boolean | null
					closed_at: string | null
					closes_at: string | null
					closing_reminder_sent_at: string | null
					club_id: string
					created_at: string | null
					id: string
					nominator_id: string | null
					note: string | null
					question: string
					winning_option_id: string | null
				}
				SetofOptions: {
					from: "*"
					to: "polls"
					isOneToOne: true
					isSetofReturn: false
				}
			}
			cast_vote: {
				Args: { option_id: string; poll_id: string }
				Returns: {
					cast_at: string | null
					id: string
					poll_id: string
					poll_option_id: string
					user_id: string
				}
				SetofOptions: {
					from: "*"
					to: "poll_votes"
					isOneToOne: true
					isSetofReturn: false
				}
			}
			clear_my_headshot: { Args: never; Returns: string[] }
			close_ballot: {
				Args: { poll_id: string }
				Returns: {
					active: boolean | null
					closed_at: string | null
					closes_at: string | null
					closing_reminder_sent_at: string | null
					club_id: string
					created_at: string | null
					id: string
					nominator_id: string | null
					note: string | null
					question: string
					winning_option_id: string | null
				}
				SetofOptions: {
					from: "*"
					to: "polls"
					isOneToOne: true
					isSetofReturn: false
				}
			}
			close_due_ballots: { Args: never; Returns: number }
			club_invite_preview: {
				Args: { invite_code: string }
				Returns: {
					club_id: string
					is_member: boolean
					member_count: number
					name: string
				}[]
			}
			create_club: {
				Args: {
					default_location?: string
					name: string
					screening_time?: string
					screening_weekday?: number
					timezone?: string
				}
				Returns: {
					created_at: string
					created_by: string | null
					default_location: string | null
					id: string
					invite_code: string
					name: string
					org_chart_path: string | null
					screening_time: string | null
					screening_weekday: number | null
					timezone: string
					voting_hours: number
				}
				SetofOptions: {
					from: "*"
					to: "clubs"
					isOneToOne: true
					isSetofReturn: false
				}
			}
			current_nominator: { Args: { club_id: string }; Returns: string }
			is_club_admin: { Args: { club_id: string }; Returns: boolean }
			is_club_member: { Args: { club_id: string }; Returns: boolean }
			is_poll_member: { Args: { poll_id: string }; Returns: boolean }
			is_session_member: { Args: { session_id: string }; Returns: boolean }
			is_upcoming_session: { Args: { session_id: string }; Returns: boolean }
			join_club: {
				Args: { invite_code: string }
				Returns: {
					created_at: string
					created_by: string | null
					default_location: string | null
					id: string
					invite_code: string
					name: string
					org_chart_path: string | null
					screening_time: string | null
					screening_weekday: number | null
					timezone: string
					voting_hours: number
				}
				SetofOptions: {
					from: "*"
					to: "clubs"
					isOneToOne: true
					isSetofReturn: false
				}
			}
			mark_notifications_read: { Args: { ids?: string[] }; Returns: number }
			member_stats: {
				Args: { club_id: string; user_id: string }
				Returns: Json
			}
			regenerate_invite_code: { Args: { club_id: string }; Returns: string }
			send_ballot: {
				Args: {
					closes_at?: string
					club_id: string
					location?: string
					movie_ids: string[]
					nominator_id?: string
					note?: string
					screening_at?: string
				}
				Returns: {
					active: boolean | null
					closed_at: string | null
					closes_at: string | null
					closing_reminder_sent_at: string | null
					club_id: string
					created_at: string | null
					id: string
					nominator_id: string | null
					note: string | null
					question: string
					winning_option_id: string | null
				}
				SetofOptions: {
					from: "*"
					to: "polls"
					isOneToOne: true
					isSetofReturn: false
				}
			}
			set_my_headshot: { Args: { object_path: string }; Returns: string[] }
			set_rotation: {
				Args: { club_id: string; user_ids: string[] }
				Returns: {
					active: boolean
					club_id: string
					club_title: string | null
					joined_at: string
					removed_at: string | null
					role: string
					rotation_position: number | null
					user_id: string
				}[]
				SetofOptions: {
					from: "*"
					to: "club_members"
					isOneToOne: false
					isSetofReturn: true
				}
			}
			shares_active_club_with: { Args: { user_id: string }; Returns: boolean }
			shares_club_with: { Args: { user_id: string }; Returns: boolean }
			shuffle_rotation: {
				Args: { club_id: string }
				Returns: {
					active: boolean
					club_id: string
					club_title: string | null
					joined_at: string
					removed_at: string | null
					role: string
					rotation_position: number | null
					user_id: string
				}[]
				SetofOptions: {
					from: "*"
					to: "club_members"
					isOneToOne: false
					isSetofReturn: true
				}
			}
			update_club: {
				Args: {
					club_id: string
					default_location: string
					name: string
					screening_time: string
					screening_weekday: number
					timezone: string
					voting_hours: number
				}
				Returns: {
					created_at: string
					created_by: string | null
					default_location: string | null
					id: string
					invite_code: string
					name: string
					org_chart_path: string | null
					screening_time: string | null
					screening_weekday: number | null
					timezone: string
					voting_hours: number
				}
				SetofOptions: {
					from: "*"
					to: "clubs"
					isOneToOne: true
					isSetofReturn: false
				}
			}
			update_member: {
				Args: {
					active: boolean
					club_id: string
					club_title: string
					role: string
					user_id: string
				}
				Returns: {
					active: boolean
					club_id: string
					club_title: string | null
					joined_at: string
					removed_at: string | null
					role: string
					rotation_position: number | null
					user_id: string
				}
				SetofOptions: {
					from: "*"
					to: "club_members"
					isOneToOne: true
					isSetofReturn: false
				}
			}
		}
		Enums: {
			[_ in never]: never
		}
		CompositeTypes: {
			[_ in never]: never
		}
	}
}

type DatabaseWithoutInternals = Omit<Database, "__InternalSupabase">

type DefaultSchema = DatabaseWithoutInternals[Extract<keyof Database, "public">]

export type Tables<
	DefaultSchemaTableNameOrOptions extends
		| keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
		| { schema: keyof DatabaseWithoutInternals },
	TableName extends DefaultSchemaTableNameOrOptions extends {
		schema: keyof DatabaseWithoutInternals
	}
		? keyof (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
				DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])
		: never = never,
> = DefaultSchemaTableNameOrOptions extends {
	schema: keyof DatabaseWithoutInternals
}
	? (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
			DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])[TableName] extends {
			Row: infer R
		}
		? R
		: never
	: DefaultSchemaTableNameOrOptions extends keyof (DefaultSchema["Tables"] &
				DefaultSchema["Views"])
		? (DefaultSchema["Tables"] &
				DefaultSchema["Views"])[DefaultSchemaTableNameOrOptions] extends {
				Row: infer R
			}
			? R
			: never
		: never

export type TablesInsert<
	DefaultSchemaTableNameOrOptions extends
		| keyof DefaultSchema["Tables"]
		| { schema: keyof DatabaseWithoutInternals },
	TableName extends DefaultSchemaTableNameOrOptions extends {
		schema: keyof DatabaseWithoutInternals
	}
		? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
		: never = never,
> = DefaultSchemaTableNameOrOptions extends {
	schema: keyof DatabaseWithoutInternals
}
	? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
			Insert: infer I
		}
		? I
		: never
	: DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
		? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
				Insert: infer I
			}
			? I
			: never
		: never

export type TablesUpdate<
	DefaultSchemaTableNameOrOptions extends
		| keyof DefaultSchema["Tables"]
		| { schema: keyof DatabaseWithoutInternals },
	TableName extends DefaultSchemaTableNameOrOptions extends {
		schema: keyof DatabaseWithoutInternals
	}
		? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
		: never = never,
> = DefaultSchemaTableNameOrOptions extends {
	schema: keyof DatabaseWithoutInternals
}
	? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
			Update: infer U
		}
		? U
		: never
	: DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
		? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
				Update: infer U
			}
			? U
			: never
		: never

export type Enums<
	DefaultSchemaEnumNameOrOptions extends
		| keyof DefaultSchema["Enums"]
		| { schema: keyof DatabaseWithoutInternals },
	EnumName extends DefaultSchemaEnumNameOrOptions extends {
		schema: keyof DatabaseWithoutInternals
	}
		? keyof DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"]
		: never = never,
> = DefaultSchemaEnumNameOrOptions extends {
	schema: keyof DatabaseWithoutInternals
}
	? DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"][EnumName]
	: DefaultSchemaEnumNameOrOptions extends keyof DefaultSchema["Enums"]
		? DefaultSchema["Enums"][DefaultSchemaEnumNameOrOptions]
		: never

export type CompositeTypes<
	PublicCompositeTypeNameOrOptions extends
		| keyof DefaultSchema["CompositeTypes"]
		| { schema: keyof DatabaseWithoutInternals },
	CompositeTypeName extends PublicCompositeTypeNameOrOptions extends {
		schema: keyof DatabaseWithoutInternals
	}
		? keyof DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"]
		: never = never,
> = PublicCompositeTypeNameOrOptions extends {
	schema: keyof DatabaseWithoutInternals
}
	? DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"][CompositeTypeName]
	: PublicCompositeTypeNameOrOptions extends keyof DefaultSchema["CompositeTypes"]
		? DefaultSchema["CompositeTypes"][PublicCompositeTypeNameOrOptions]
		: never

export const Constants = {
	graphql_public: {
		Enums: {},
	},
	public: {
		Enums: {},
	},
} as const

