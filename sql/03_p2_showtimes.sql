USE bookmyshow;

-- P2a: every show at a theatre on a date, one row per screening, with start and derived end time.
SELECT
  t.name                                         AS theatre,
  s.name                                         AS screen,
  m.title                                        AS movie,
  m.language,
  sc.show_date,
  TIME_FORMAT(sc.start_time, '%H:%i')            AS start_time,
  TIME_FORMAT(SEC_TO_TIME(MOD(TIME_TO_SEC(sc.start_time) + m.duration_minutes * 60, 86400)), '%H:%i') AS end_time
FROM screening sc
JOIN screen  s ON s.screen_id  = sc.screen_id
JOIN theatre t ON t.theatre_id = s.theatre_id
JOIN movie   m ON m.movie_id   = sc.movie_id
WHERE t.theatre_id = 1
  AND sc.show_date = '2026-12-01'
ORDER BY m.title, sc.start_time;

-- P2b: same filter, grouped per movie, matching the per-movie showtime list in the reference UI.
SELECT
  m.title                                                                    AS movie,
  m.language,
  GROUP_CONCAT(TIME_FORMAT(sc.start_time, '%H:%i') ORDER BY sc.start_time SEPARATOR ', ') AS show_timings
FROM screening sc
JOIN screen  s ON s.screen_id  = sc.screen_id
JOIN movie   m ON m.movie_id   = sc.movie_id
WHERE s.theatre_id = 1
  AND sc.show_date = '2026-12-01'
GROUP BY m.movie_id, m.title, m.language
ORDER BY m.title;
