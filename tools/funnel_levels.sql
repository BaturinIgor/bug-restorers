-- funnel_levels.sql
-- Level funnel for Bug Restorers from the Firebase Analytics -> BigQuery daily export.
--
-- For every level N:
--   users_started        players who sent level_start with level = N
--   users_completed      of them, players who sent level_complete for N
--   win_rate_first_try   share of starters who won N on attempt 1
--   median_attempts_win  median `attempt` of the first level_complete of N
--   users_next_3d        starters of N who also started N+1 within 3 days
--   churn_3d             1 - users_next_3d / users_started  (main "where do they leave" number)
--   churn_vs_neighbors   churn_3d / average churn of levels N-1 and N+1
--   flag                 'CHECK' when churn is more than 2x the neighbors (raise slack via level_overrides)
--
-- How to run: BigQuery console > paste > replace YOUR_PROJECT and analytics_XXXXXXXXX with your
-- dataset (Firebase > Project settings > Integrations > BigQuery shows it) > set the dates > Run.
-- Players whose first start of a level is in the last 3 days of the range are excluded from
-- churn (we cannot know yet whether they continue).

DECLARE start_date STRING DEFAULT '20270201';   -- yyyymmdd, inclusive
DECLARE end_date   STRING DEFAULT '20270228';   -- yyyymmdd, inclusive
DECLARE max_level  INT64  DEFAULT 200;
DECLARE game_id    STRING DEFAULT 'bugs';       -- common param `game`

WITH raw AS (
  SELECT
    user_pseudo_id,
    event_name,
    TIMESTAMP_MICROS(event_timestamp) AS ts,
    (SELECT COALESCE(p.value.int_value, CAST(p.value.double_value AS INT64), SAFE_CAST(p.value.string_value AS INT64))
       FROM UNNEST(event_params) AS p WHERE p.key = 'level') AS level,
    (SELECT COALESCE(p.value.int_value, CAST(p.value.double_value AS INT64), SAFE_CAST(p.value.string_value AS INT64))
       FROM UNNEST(event_params) AS p WHERE p.key = 'attempt') AS attempt,
    (SELECT COALESCE(p.value.int_value, CAST(p.value.double_value AS INT64))
       FROM UNNEST(event_params) AS p WHERE p.key = 'duration_sec') AS duration_sec,
    (SELECT p.value.string_value FROM UNNEST(event_params) AS p WHERE p.key = 'game') AS game
  FROM `YOUR_PROJECT.analytics_XXXXXXXXX.events_*`
  WHERE _TABLE_SUFFIX BETWEEN start_date AND end_date
    AND event_name IN ('level_start', 'level_complete', 'level_fail')
),

events AS (
  SELECT * FROM raw
  WHERE level BETWEEN 1 AND max_level
    AND (game IS NULL OR game = game_id)
),

starts AS (
  SELECT level, user_pseudo_id, MIN(ts) AS first_start, COUNT(*) AS start_events
  FROM events
  WHERE event_name = 'level_start'
  GROUP BY level, user_pseudo_id
),

completes AS (
  -- First win of each player on each level.
  SELECT level, user_pseudo_id,
         ARRAY_AGG(STRUCT(ts, attempt, duration_sec) ORDER BY ts LIMIT 1)[OFFSET(0)] AS first_win
  FROM events
  WHERE event_name = 'level_complete'
  GROUP BY level, user_pseudo_id
),

fails AS (
  SELECT level, COUNT(*) AS fail_events
  FROM events
  WHERE event_name = 'level_fail'
  GROUP BY level
),

per_level AS (
  SELECT
    s.level,
    COUNT(DISTINCT s.user_pseudo_id) AS users_started,
    SUM(s.start_events) AS start_events,
    COUNT(DISTINCT c.user_pseudo_id) AS users_completed,
    COUNTIF(c.first_win.attempt = 1) AS users_won_first_try,
    APPROX_QUANTILES(c.first_win.attempt, 2 IGNORE NULLS)[SAFE_OFFSET(1)] AS median_attempts_win,
    APPROX_QUANTILES(c.first_win.duration_sec, 2 IGNORE NULLS)[SAFE_OFFSET(1)] AS median_win_duration_sec,
    -- Churn is measured only on players observable for 3 full days.
    COUNTIF(s.first_start <= TIMESTAMP_SUB(TIMESTAMP(PARSE_DATE('%Y%m%d', end_date)), INTERVAL 2 DAY)) AS users_observable,
    COUNTIF(s.first_start <= TIMESTAMP_SUB(TIMESTAMP(PARSE_DATE('%Y%m%d', end_date)), INTERVAL 2 DAY)
            AND n.first_start IS NOT NULL
            AND n.first_start <= TIMESTAMP_ADD(s.first_start, INTERVAL 3 DAY)) AS users_next_3d
  FROM starts AS s
  LEFT JOIN completes AS c
    ON c.level = s.level AND c.user_pseudo_id = s.user_pseudo_id
  LEFT JOIN starts AS n
    ON n.level = s.level + 1 AND n.user_pseudo_id = s.user_pseudo_id
  GROUP BY s.level
),

with_rates AS (
  SELECT
    p.*,
    COALESCE(f.fail_events, 0) AS fail_events,
    SAFE_DIVIDE(p.users_completed, p.users_started) AS completion_rate,
    SAFE_DIVIDE(p.users_won_first_try, p.users_started) AS win_rate_first_try,
    1 - SAFE_DIVIDE(p.users_next_3d, p.users_observable) AS churn_3d,
    SAFE_DIVIDE(p.users_started, FIRST_VALUE(p.users_started) OVER (ORDER BY p.level)) AS share_of_level1
  FROM per_level AS p
  LEFT JOIN fails AS f USING (level)
),

with_neighbors AS (
  SELECT
    *,
    (LAG(churn_3d) OVER (ORDER BY level) + LEAD(churn_3d) OVER (ORDER BY level)) / 2 AS neighbors_churn
  FROM with_rates
)

SELECT
  level,
  CASE WHEN MOD(level, 20) = 0 THEN 'very_hard' WHEN MOD(level, 5) = 0 THEN 'hard' ELSE 'normal' END AS difficulty_label,
  users_started,
  ROUND(share_of_level1, 4)          AS share_of_level1,
  users_completed,
  ROUND(completion_rate, 4)          AS completion_rate,
  ROUND(win_rate_first_try, 4)       AS win_rate_first_try,
  median_attempts_win,
  median_win_duration_sec,
  start_events,
  fail_events,
  users_observable,
  users_next_3d,
  ROUND(churn_3d, 4)                 AS churn_3d,
  ROUND(SAFE_DIVIDE(churn_3d, neighbors_churn), 2) AS churn_vs_neighbors,
  IF(SAFE_DIVIDE(churn_3d, neighbors_churn) > 2, 'CHECK', '') AS flag
FROM with_neighbors
ORDER BY level;
