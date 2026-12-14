-- Function: finalize_poll_close
-- Wraps all poll-close writes in a single transaction.
-- Replaces the 4 sequential client-side DB calls in PollCRUD.vue.
CREATE OR REPLACE FUNCTION finalize_poll_close(
  p_poll_id    UUID,
  p_movie_title TEXT
) RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_movie_id  UUID;
  v_season_id UUID;
BEGIN
  -- Insert the winning movie and capture its new ID
  INSERT INTO movies (title)
  VALUES (p_movie_title)
  RETURNING id INTO v_movie_id;

  -- Mark the poll as closed
  UPDATE polls
  SET active = false, closed_at = NOW()
  WHERE id = p_poll_id;

  -- Find the currently active season (no end_date)
  SELECT id INTO v_season_id
  FROM seasons
  WHERE end_date IS NULL
  LIMIT 1;

  IF v_season_id IS NULL THEN
    RAISE EXCEPTION 'No active season found — cannot close poll';
  END IF;

  -- Record the club session
  INSERT INTO club_sessions (date, season_id, poll_id, winning_movie_id)
  VALUES (CURRENT_DATE, v_season_id, p_poll_id, v_movie_id);
END;
$$;
