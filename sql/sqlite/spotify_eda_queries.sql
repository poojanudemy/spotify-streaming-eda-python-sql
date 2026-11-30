-- =====================================================================
-- Spotify Artist Streaming (2020-2025) - SQL EDA
-- Table  : streams  (loaded from data/spotify_artist_streaming_2020_2025.csv)
-- Dialect: SQLite (runs in MySQL / PostgreSQL with tiny syntax changes)
-- Skills : SELECT, WHERE, GROUP BY, HAVING, CASE WHEN, CTE, window functions
--          (LAG, SUM OVER, ROW_NUMBER), aggregate functions
-- Each query starts with "-- name:" so the notebook can run them one by one.
-- =====================================================================


-- name: q01_dataset_overview
-- Business question: How big is the dataset and what does it cover?
SELECT
    COUNT(*)                         AS total_tracks,
    COUNT(DISTINCT artist_name)      AS unique_artists,
    COUNT(DISTINCT genre)            AS unique_genres,
    COUNT(DISTINCT label)            AS unique_labels,
    COUNT(DISTINCT country)          AS unique_countries,
    MIN(release_date)                AS first_release,
    MAX(release_date)                AS last_release,
    SUM(stream_count)                AS total_streams
FROM streams;


-- name: q02_data_quality_check
-- Business question: Are there missing values or duplicate tracks?
SELECT
    COUNT(*) - COUNT(DISTINCT track_id)                     AS duplicate_track_ids,
    SUM(CASE WHEN track_name   IS NULL THEN 1 ELSE 0 END)   AS null_track_name,
    SUM(CASE WHEN genre        IS NULL THEN 1 ELSE 0 END)   AS null_genre,
    SUM(CASE WHEN stream_count IS NULL THEN 1 ELSE 0 END)   AS null_stream_count,
    SUM(CASE WHEN popularity   IS NULL THEN 1 ELSE 0 END)   AS null_popularity,
    SUM(CASE WHEN stream_count <= 0    THEN 1 ELSE 0 END)   AS non_positive_streams
FROM streams;


-- name: q03_streams_by_year
-- Business question: How did streams change year over year?
-- Uses a CTE + LAG() window function to calculate YoY growth.
WITH yearly AS (
    SELECT
        release_year,
        COUNT(*)                     AS tracks_released,
        SUM(stream_count)            AS total_streams,
        ROUND(AVG(stream_count), 0)  AS avg_streams_per_track
    FROM streams
    GROUP BY release_year
)
SELECT
    release_year,
    tracks_released,
    total_streams,
    avg_streams_per_track,
    ROUND(100.0 * (total_streams - LAG(total_streams) OVER (ORDER BY release_year))
          / LAG(total_streams) OVER (ORDER BY release_year), 1) AS yoy_growth_pct
FROM yearly
ORDER BY release_year;


-- name: q04_genre_performance
-- Business question: Which genres drive the most streams, and what is their share?
SELECT
    genre,
    COUNT(*)                                            AS tracks,
    SUM(stream_count)                                   AS total_streams,
    ROUND(100.0 * SUM(stream_count) / SUM(SUM(stream_count)) OVER (), 1) AS stream_share_pct,
    ROUND(AVG(stream_count), 0)                         AS avg_streams_per_track,
    ROUND(AVG(popularity), 1)                           AS avg_popularity
FROM streams
GROUP BY genre
ORDER BY total_streams DESC
LIMIT 10;


-- name: q05_top_10_artists
-- Business question: Who are the top artists by total streams?
SELECT
    artist_name,
    COUNT(*)                         AS tracks,
    SUM(stream_count)                AS total_streams,
    ROUND(AVG(stream_count), 0)      AS avg_streams_per_track,
    ROUND(AVG(popularity), 1)        AS avg_popularity
FROM streams
GROUP BY artist_name
ORDER BY total_streams DESC
LIMIT 10;


-- name: q06_artist_concentration
-- Business question: How concentrated are streams among a few artists?
-- Running total (cumulative share) with SUM() OVER.
WITH artist_totals AS (
    SELECT artist_name, SUM(stream_count) AS total_streams
    FROM streams
    GROUP BY artist_name
),
ranked AS (
    SELECT
        artist_name,
        total_streams,
        ROW_NUMBER() OVER (ORDER BY total_streams DESC) AS artist_rank,
        100.0 * SUM(total_streams) OVER (ORDER BY total_streams DESC)
              / SUM(total_streams) OVER ()                AS cumulative_share_pct
    FROM artist_totals
)
SELECT artist_rank, artist_name, total_streams, ROUND(cumulative_share_pct, 1) AS cumulative_share_pct
FROM ranked
WHERE artist_rank IN (1, 5, 10, 25, 50, 100);


-- name: q07_major_vs_indie_labels
-- Business question: Do major labels outperform independent labels?
-- CASE WHEN groups 12 major labels vs the rest.
SELECT
    CASE WHEN label IN ('Sony Music Entertainment','Warner Music Group','Columbia Records',
                        'RCA Records','Def Jam Recordings','Atlantic Records','Epic Records',
                        'Republic Records','Island Records','Interscope Records',
                        'Capitol Records','Universal Music Group')
         THEN 'Major' ELSE 'Indie' END                  AS label_tier,
    COUNT(*)                                            AS tracks,
    SUM(stream_count)                                   AS total_streams,
    ROUND(100.0 * SUM(stream_count) / SUM(SUM(stream_count)) OVER (), 1) AS stream_share_pct,
    ROUND(AVG(stream_count), 0)                         AS avg_streams_per_track,
    ROUND(AVG(popularity), 1)                           AS avg_popularity
FROM streams
GROUP BY label_tier;


-- name: q08_top_countries
-- Business question: Which countries generate the most streams?
SELECT
    country,
    COUNT(*)                                            AS tracks,
    SUM(stream_count)                                   AS total_streams,
    ROUND(100.0 * SUM(stream_count) / SUM(SUM(stream_count)) OVER (), 1) AS stream_share_pct
FROM streams
GROUP BY country
ORDER BY total_streams DESC
LIMIT 10;


-- name: q09_explicit_vs_clean
-- Business question: Do explicit tracks get more streams than clean tracks?
-- (In SQLite the boolean column is stored as 'True' / 'False' text after loading from CSV.)
SELECT
    CASE WHEN explicit IN ('True', 1) THEN 'Explicit' ELSE 'Clean' END AS content_type,
    COUNT(*)                         AS tracks,
    ROUND(AVG(stream_count), 0)      AS avg_streams,
    ROUND(AVG(popularity), 1)        AS avg_popularity
FROM streams
GROUP BY content_type;


-- name: q10_release_day_effect
-- Business question: Does the day of the week a track is released matter?
SELECT
    release_day_of_week,
    COUNT(*)                         AS tracks,
    ROUND(AVG(stream_count), 0)      AS avg_streams
FROM streams
GROUP BY release_day_of_week
ORDER BY avg_streams DESC;


-- name: q11_popularity_bands
-- Business question: How do streams change across popularity bands?
SELECT
    popularity_category,
    COUNT(*)                         AS tracks,
    ROUND(AVG(stream_count), 0)      AS avg_streams,
    MIN(stream_count)                AS min_streams,
    MAX(stream_count)                AS max_streams
FROM streams
GROUP BY popularity_category
ORDER BY avg_streams;


-- name: q12_danceability_bands
-- Business question: Do more danceable tracks get more streams?
SELECT
    CASE WHEN danceability < 0.5  THEN '1. Low (<0.5)'
         WHEN danceability < 0.75 THEN '2. Medium (0.5-0.75)'
         ELSE '3. High (>=0.75)' END    AS danceability_band,
    COUNT(*)                         AS tracks,
    ROUND(AVG(stream_count), 0)      AS avg_streams,
    ROUND(AVG(popularity), 1)        AS avg_popularity
FROM streams
GROUP BY danceability_band
ORDER BY danceability_band;


-- name: q13_top_track_per_genre
-- Business question: What is the #1 most-streamed track in each genre?
-- ROW_NUMBER() with PARTITION BY inside a CTE.
WITH ranked AS (
    SELECT
        genre, track_name, artist_name, stream_count,
        ROW_NUMBER() OVER (PARTITION BY genre ORDER BY stream_count DESC) AS rn
    FROM streams
)
SELECT genre, track_name, artist_name, stream_count
FROM ranked
WHERE rn = 1
ORDER BY stream_count DESC
LIMIT 10;


-- name: q14_prolific_artists_with_high_avg
-- Business question: Among artists with 50+ tracks, who has the best streams per track?
-- Uses HAVING to filter after aggregation.
SELECT
    artist_name,
    COUNT(*)                         AS tracks,
    ROUND(AVG(stream_count), 0)      AS avg_streams_per_track
FROM streams
GROUP BY artist_name
HAVING COUNT(*) >= 50
ORDER BY avg_streams_per_track DESC
LIMIT 10;
