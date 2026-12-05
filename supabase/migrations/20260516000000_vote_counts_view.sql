-- View: vote_counts_by_option
-- Aggregates vote counts per poll option at the DB level,
-- eliminating the need for client-side reduction in PollCRUD.
CREATE OR REPLACE VIEW vote_counts_by_option AS
SELECT
  poll_id,
  poll_option_id,
  COUNT(*)::int AS count
FROM poll_votes
GROUP BY poll_id, poll_option_id;
