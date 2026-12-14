-- Production public schema baseline for new databases.
-- Mark this migration as applied rather than running it on an existing production database.

CREATE SCHEMA IF NOT EXISTS "public";


ALTER SCHEMA "public" OWNER TO "pg_database_owner";


COMMENT ON SCHEMA "public" IS 'standard public schema';



CREATE OR REPLACE FUNCTION "public"."finalize_poll_close"("p_poll_id" "uuid", "p_movie_title" "text") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    AS $$
DECLARE
  v_movie_id  UUID;
  v_season_id UUID;
BEGIN
  INSERT INTO movies (title)
  VALUES (p_movie_title)
  RETURNING id INTO v_movie_id;

  UPDATE polls
  SET active = false, closed_at = NOW()
  WHERE id = p_poll_id;

  SELECT id INTO v_season_id
  FROM seasons
  WHERE end_date IS NULL
  LIMIT 1;

  IF v_season_id IS NULL THEN
    RAISE EXCEPTION 'No active season found — cannot close poll';
  END IF;

  INSERT INTO club_sessions (date, season_id, poll_id, winning_movie_id)
  VALUES (CURRENT_DATE, v_season_id, p_poll_id, v_movie_id);
END;
$$;


ALTER FUNCTION "public"."finalize_poll_close"("p_poll_id" "uuid", "p_movie_title" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."handle_new_user"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
BEGIN
  INSERT INTO public.users (id, display_name)
  VALUES (
    NEW.id,
    NEW.raw_user_meta_data ->> 'display_name'  -- or whatever key you use in raw_user_meta_data
  );

  RETURN NEW;
END;
$$;


ALTER FUNCTION "public"."handle_new_user"() OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."club_sessions" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "date" "date" NOT NULL,
    "season_id" "uuid",
    "poll_id" "uuid",
    "winning_movie_id" "uuid",
    "created_at" timestamp with time zone DEFAULT "now"()
);


ALTER TABLE "public"."club_sessions" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."movies" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "title" "text" NOT NULL,
    "year" integer,
    "director" "text",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."movies" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."poll_votes" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "poll_option_id" "uuid" NOT NULL,
    "user_id" "uuid" NOT NULL,
    "cast_at" timestamp with time zone DEFAULT "now"(),
    "poll_id" "uuid" NOT NULL
);


ALTER TABLE "public"."poll_votes" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."users" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "display_name" "text",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "letterboxd_name" "text",
    "headshot_url" "text",
    "club_title" "text",
    "active" boolean DEFAULT true NOT NULL,
    "admin" boolean DEFAULT false NOT NULL,
    "ordering" integer
);


ALTER TABLE "public"."users" OWNER TO "postgres";


COMMENT ON COLUMN "public"."users"."letterboxd_name" IS 'Name in Letterboxd. Should be used for authentication.';



COMMENT ON COLUMN "public"."users"."headshot_url" IS 'URL of headshot of person';



COMMENT ON COLUMN "public"."users"."club_title" IS 'The member''s movie club Title if the are apart of the founding comittee.';



COMMENT ON COLUMN "public"."users"."active" IS 'Is the user still active with Movie Club or not';



COMMENT ON COLUMN "public"."users"."admin" IS 'Is this user an amin or not';



CREATE OR REPLACE VIEW "public"."get_all_attendance" WITH ("security_invoker"='on') AS
 SELECT "cs"."season_id",
    "cs"."poll_id",
    "us"."display_name",
    "cs"."winning_movie_id",
    "m"."title"
   FROM ((("public"."poll_votes" "pv"
     JOIN "public"."club_sessions" "cs" ON (("pv"."poll_id" = "cs"."poll_id")))
     JOIN "public"."movies" "m" ON (("cs"."winning_movie_id" = "m"."id")))
     JOIN "public"."users" "us" ON (("pv"."user_id" = "us"."id")));


ALTER VIEW "public"."get_all_attendance" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."poll_options" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "poll_id" "uuid" NOT NULL,
    "text" "text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"()
);


ALTER TABLE "public"."poll_options" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."polls" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "question" "text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"(),
    "closed_at" timestamp with time zone,
    "active" boolean DEFAULT false,
    "nominator_id" "uuid"
);


ALTER TABLE "public"."polls" OWNER TO "postgres";


COMMENT ON COLUMN "public"."polls"."nominator_id" IS 'The user UUID who nominated the movies in the poll';



CREATE TABLE IF NOT EXISTS "public"."seasons" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "name" "text" NOT NULL,
    "start_date" "date",
    "end_date" "date",
    "attendance_tracked" boolean DEFAULT true NOT NULL
);


ALTER TABLE "public"."seasons" OWNER TO "postgres";


COMMENT ON COLUMN "public"."seasons"."attendance_tracked" IS 'Past movie club attendance was backfilled. As such votes from a season where attendance_tracked = False are likely to be error prone';



CREATE OR REPLACE VIEW "public"."get_vote_summary" WITH ("security_invoker"='on') AS
 SELECT "po"."text" AS "poll_option_text",
    "nom"."display_name" AS "nominator_name",
    "cs"."date",
    "s"."name" AS "season_name",
    "cs"."poll_id",
    "usr"."display_name" AS "user_name",
    "m"."title" AS "winning_movie_name"
   FROM ((((((("public"."poll_votes" "pv"
     JOIN "public"."club_sessions" "cs" ON (("pv"."poll_id" = "cs"."poll_id")))
     JOIN "public"."seasons" "s" ON (("cs"."season_id" = "s"."id")))
     JOIN "public"."movies" "m" ON (("cs"."winning_movie_id" = "m"."id")))
     LEFT JOIN "public"."users" "usr" ON (("pv"."user_id" = "usr"."id")))
     JOIN "public"."polls" "p" ON (("cs"."poll_id" = "p"."id")))
     LEFT JOIN "public"."users" "nom" ON (("p"."nominator_id" = "nom"."id")))
     LEFT JOIN "public"."poll_options" "po" ON (("pv"."poll_option_id" = "po"."id")))
  ORDER BY "cs"."date" DESC;


ALTER VIEW "public"."get_vote_summary" OWNER TO "postgres";


CREATE OR REPLACE VIEW "public"."vote_counts_by_option" AS
 SELECT "poll_id",
    "poll_option_id",
    ("count"(*))::integer AS "count"
   FROM "public"."poll_votes"
  GROUP BY "poll_id", "poll_option_id";


ALTER VIEW "public"."vote_counts_by_option" OWNER TO "postgres";


ALTER TABLE ONLY "public"."club_sessions"
    ADD CONSTRAINT "pk_club_sessions" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."movies"
    ADD CONSTRAINT "pk_movies" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."poll_options"
    ADD CONSTRAINT "pk_poll_options" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."poll_votes"
    ADD CONSTRAINT "pk_poll_votes" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."polls"
    ADD CONSTRAINT "pk_polls" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."seasons"
    ADD CONSTRAINT "pk_seasons" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."users"
    ADD CONSTRAINT "pk_users" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."poll_votes"
    ADD CONSTRAINT "unique_user_vote_per_poll" UNIQUE ("poll_id", "user_id");



ALTER TABLE ONLY "public"."club_sessions"
    ADD CONSTRAINT "fk_club_sessions_movie" FOREIGN KEY ("winning_movie_id") REFERENCES "public"."movies"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."club_sessions"
    ADD CONSTRAINT "fk_club_sessions_poll" FOREIGN KEY ("poll_id") REFERENCES "public"."polls"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."club_sessions"
    ADD CONSTRAINT "fk_club_sessions_season" FOREIGN KEY ("season_id") REFERENCES "public"."seasons"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."poll_options"
    ADD CONSTRAINT "fk_poll_options_poll" FOREIGN KEY ("poll_id") REFERENCES "public"."polls"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."poll_votes"
    ADD CONSTRAINT "fk_poll_votes_option" FOREIGN KEY ("poll_option_id") REFERENCES "public"."poll_options"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."poll_votes"
    ADD CONSTRAINT "fk_poll_votes_poll" FOREIGN KEY ("poll_id") REFERENCES "public"."polls"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."poll_votes"
    ADD CONSTRAINT "fk_poll_votes_user" FOREIGN KEY ("user_id") REFERENCES "public"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."polls"
    ADD CONSTRAINT "polls_nominator_id_fkey" FOREIGN KEY ("nominator_id") REFERENCES "public"."users"("id");



ALTER TABLE ONLY "public"."users"
    ADD CONSTRAINT "users_id_fkey" FOREIGN KEY ("id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE "public"."club_sessions" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "club_sessions_authenticated_all" ON "public"."club_sessions" TO "authenticated" USING (true);



ALTER TABLE "public"."movies" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "movies_authenticated_all" ON "public"."movies" TO "authenticated" USING (true);



ALTER TABLE "public"."poll_options" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "poll_options_authenticated_all" ON "public"."poll_options" TO "authenticated" USING (true);



ALTER TABLE "public"."poll_votes" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "poll_votes_authenticated_all" ON "public"."poll_votes" TO "authenticated" USING (true);



ALTER TABLE "public"."polls" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "polls_authenticated_all" ON "public"."polls" TO "authenticated" USING (true) WITH CHECK (true);



ALTER TABLE "public"."seasons" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "seasons_authenticated_all" ON "public"."seasons" TO "authenticated" USING (true);



ALTER TABLE "public"."users" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "users_authenticated_select" ON "public"."users" FOR SELECT TO "authenticated" USING (true);



GRANT USAGE ON SCHEMA "public" TO "postgres";
GRANT USAGE ON SCHEMA "public" TO "anon";
GRANT USAGE ON SCHEMA "public" TO "authenticated";
GRANT USAGE ON SCHEMA "public" TO "service_role";



GRANT ALL ON FUNCTION "public"."finalize_poll_close"("p_poll_id" "uuid", "p_movie_title" "text") TO "anon";
GRANT ALL ON FUNCTION "public"."finalize_poll_close"("p_poll_id" "uuid", "p_movie_title" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."finalize_poll_close"("p_poll_id" "uuid", "p_movie_title" "text") TO "service_role";



GRANT ALL ON FUNCTION "public"."handle_new_user"() TO "anon";
GRANT ALL ON FUNCTION "public"."handle_new_user"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."handle_new_user"() TO "service_role";



GRANT ALL ON TABLE "public"."club_sessions" TO "anon";
GRANT ALL ON TABLE "public"."club_sessions" TO "authenticated";
GRANT ALL ON TABLE "public"."club_sessions" TO "service_role";



GRANT ALL ON TABLE "public"."movies" TO "anon";
GRANT ALL ON TABLE "public"."movies" TO "authenticated";
GRANT ALL ON TABLE "public"."movies" TO "service_role";



GRANT ALL ON TABLE "public"."poll_votes" TO "anon";
GRANT ALL ON TABLE "public"."poll_votes" TO "authenticated";
GRANT ALL ON TABLE "public"."poll_votes" TO "service_role";



GRANT ALL ON TABLE "public"."users" TO "anon";
GRANT ALL ON TABLE "public"."users" TO "authenticated";
GRANT ALL ON TABLE "public"."users" TO "service_role";



GRANT ALL ON TABLE "public"."get_all_attendance" TO "anon";
GRANT ALL ON TABLE "public"."get_all_attendance" TO "authenticated";
GRANT ALL ON TABLE "public"."get_all_attendance" TO "service_role";



GRANT ALL ON TABLE "public"."poll_options" TO "anon";
GRANT ALL ON TABLE "public"."poll_options" TO "authenticated";
GRANT ALL ON TABLE "public"."poll_options" TO "service_role";



GRANT ALL ON TABLE "public"."polls" TO "anon";
GRANT ALL ON TABLE "public"."polls" TO "authenticated";
GRANT ALL ON TABLE "public"."polls" TO "service_role";



GRANT ALL ON TABLE "public"."seasons" TO "anon";
GRANT ALL ON TABLE "public"."seasons" TO "authenticated";
GRANT ALL ON TABLE "public"."seasons" TO "service_role";



GRANT ALL ON TABLE "public"."get_vote_summary" TO "anon";
GRANT ALL ON TABLE "public"."get_vote_summary" TO "authenticated";
GRANT ALL ON TABLE "public"."get_vote_summary" TO "service_role";



GRANT ALL ON TABLE "public"."vote_counts_by_option" TO "anon";
GRANT ALL ON TABLE "public"."vote_counts_by_option" TO "authenticated";
GRANT ALL ON TABLE "public"."vote_counts_by_option" TO "service_role";



ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "postgres";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "anon";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "authenticated";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "service_role";






ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "postgres";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "anon";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "authenticated";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "service_role";






ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "postgres";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "anon";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "authenticated";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "service_role";

-- Supabase-managed schemas and publication are not part of the public dump.
CREATE TRIGGER on_auth_user_created
AFTER INSERT ON auth.users
FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

INSERT INTO storage.buckets (id, name, public)
VALUES ('assets', 'assets', false), ('headshots', 'headshots', false);

CREATE POLICY "Authenticated users can view assets 1bqp9qb_0"
ON storage.objects FOR SELECT TO authenticated
USING (bucket_id = 'assets');

CREATE POLICY "Authenticated users can view headshots 1vpnil5_0"
ON storage.objects FOR SELECT TO authenticated
USING (bucket_id = 'headshots');

ALTER PUBLICATION supabase_realtime ADD TABLE ONLY public.poll_votes;
