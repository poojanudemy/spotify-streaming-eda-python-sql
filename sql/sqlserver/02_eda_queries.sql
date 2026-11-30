/* =====================================================================
   Spotify Artist Streaming (2020-2025) - EDA queries for SQL Server (SSMS)
   Database : SpotifyEDA    Table: dbo.streams  (created by 01_create_database_and_load.sql)
   Skills   : SELECT, TOP, WHERE, GROUP BY, HAVING, CASE WHEN, CTE,
              window functions (LAG, ROW_NUMBER, SUM OVER, PERCENTILE_CONT),
              type casting
   How to run: highlight ONE query and press F5 to run only that query.

   T-SQL notes (differences from MySQL / SQLite)
     * TOP (n) is used instead of LIMIT n.
     * AVG() of an integer column returns an INTEGER in SQL Server (the
       decimals are cut off). So averages use  AVG(col * 1.0)  to force decimals.
     * You cannot GROUP BY a column alias, so computed groups (label tier,
       danceability band) are created first in a CTE.
     * The "Expected" comments show the values I got when I checked the same
       logic in Python, so you can confirm that your results match.
   ===================================================================== */

USE SpotifyEDA;
GO


/* ---------------------------------------------------------------------
   Q1. Dataset overview
   Business question: How big is the dataset and what does it cover?
   Expected: 50000 tracks | 500 artists | 20 genres | 30 labels | 30 countries
             | 2020-01-01 to 2025-12-31 | 5,918,946,214 total streams
   --------------------------------------------------------------------- */
SELECT
    COUNT(*)                        AS total_tracks,
    COUNT(DISTINCT artist_name)     AS unique_artists,
    COUNT(DISTINCT genre)           AS unique_genres,
    COUNT(DISTINCT label)           AS unique_labels,
    COUNT(DISTINCT country)         AS unique_countries,
    MIN(release_date)               AS first_release,
    MAX(release_date)               AS last_release,
    SUM(stream_count)               AS total_streams
FROM dbo.streams;


/* ---------------------------------------------------------------------
   Q2. Data quality check
   Business question: Are there missing values or duplicate tracks?
   Expected: every column = 0
   --------------------------------------------------------------------- */
SELECT
    COUNT(*) - COUNT(DISTINCT track_id)                    AS duplicate_track_ids,
    SUM(CASE WHEN track_name   IS NULL THEN 1 ELSE 0 END)  AS null_track_name,
    SUM(CASE WHEN genre        IS NULL THEN 1 ELSE 0 END)  AS null_genre,
    SUM(CASE WHEN stream_count IS NULL THEN 1 ELSE 0 END)  AS null_stream_count,
    SUM(CASE WHEN popularity   IS NULL THEN 1 ELSE 0 END)  AS null_popularity,
    SUM(CASE WHEN stream_count <= 0    THEN 1 ELSE 0 END)  AS non_positive_streams
FROM dbo.streams;


/* ---------------------------------------------------------------------
   Q3. Streams by release year (CTE + LAG window function)
   Business question: How did streams change year over year?
   Expected: 2020 = 954,150,849 streams; 2023 YoY = +9.4%; 2024 YoY = +5.5%
   --------------------------------------------------------------------- */
WITH yearly AS (
    SELECT
        release_year,
        COUNT(*)                                             AS tracks_released,
        SUM(stream_count)                                    AS total_streams,
        CAST(AVG(stream_count * 1.0) AS DECIMAL(18,0))       AS avg_streams_per_track
    FROM dbo.streams
    GROUP BY release_year
)
SELECT
    release_year,
    tracks_released,
    total_streams,
    avg_streams_per_track,
    CAST(100.0 * (total_streams - LAG(total_streams) OVER (ORDER BY release_year))
         / LAG(total_streams) OVER (ORDER BY release_year) AS DECIMAL(5,1)) AS yoy_growth_pct
FROM yearly
ORDER BY release_year;


/* ---------------------------------------------------------------------
   Q4. Genre performance (TOP + SUM() OVER () for the percentage share)
   Business question: Which genres drive the most streams, and what is their share?
   Expected: Pop 27.9% (12,915 tracks), R&B 24.6% (13,273 tracks), Hip-Hop 7.4%
   --------------------------------------------------------------------- */
SELECT TOP (10)
    genre,
    COUNT(*)                                                          AS tracks,
    SUM(stream_count)                                                 AS total_streams,
    CAST(100.0 * SUM(stream_count) / SUM(SUM(stream_count)) OVER () AS DECIMAL(5,1)) AS stream_share_pct,
    CAST(AVG(stream_count * 1.0) AS DECIMAL(18,0))                    AS avg_streams_per_track,
    CAST(AVG(popularity * 1.0)   AS DECIMAL(5,1))                     AS avg_popularity
FROM dbo.streams
GROUP BY genre
ORDER BY total_streams DESC;


/* ---------------------------------------------------------------------
   Q5. Top 10 artists
   Business question: Who are the top artists by total streams?
   Expected: #1 Knot Hart (12,111 tracks, 1,303,217,036 streams)
   --------------------------------------------------------------------- */
SELECT TOP (10)
    artist_name,
    COUNT(*)                                        AS tracks,
    SUM(stream_count)                               AS total_streams,
    CAST(AVG(stream_count * 1.0) AS DECIMAL(18,0))  AS avg_streams_per_track,
    CAST(AVG(popularity * 1.0)   AS DECIMAL(5,1))   AS avg_popularity
FROM dbo.streams
GROUP BY artist_name
ORDER BY total_streams DESC;


/* ---------------------------------------------------------------------
   Q6. Artist concentration (ROW_NUMBER + running total with SUM() OVER)
   Business question: How concentrated are streams among a few artists?
   Expected cumulative share: rank 1 = 22.0% | 5 = 48.5% | 10 = 59.3%
                              | 25 = 72.5% | 50 = 81.3% | 100 = 89.2%
   --------------------------------------------------------------------- */
WITH artist_totals AS (
    SELECT artist_name, SUM(stream_count) AS total_streams
    FROM dbo.streams
    GROUP BY artist_name
),
ranked AS (
    SELECT
        artist_name,
        total_streams,
        ROW_NUMBER() OVER (ORDER BY total_streams DESC) AS artist_rank,
        100.0 * SUM(total_streams) OVER (ORDER BY total_streams DESC
                                         ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)
              / SUM(total_streams) OVER ()                AS cumulative_share_pct
    FROM artist_totals
)
SELECT
    artist_rank,
    artist_name,
    total_streams,
    CAST(cumulative_share_pct AS DECIMAL(5,1)) AS cumulative_share_pct
FROM ranked
WHERE artist_rank IN (1, 5, 10, 25, 50, 100)
ORDER BY artist_rank;


/* ---------------------------------------------------------------------
   Q7. Major vs independent labels (CASE WHEN inside a CTE)
   Business question: Do major labels outperform independent labels?
   Expected: Major = 16,596 tracks, 69.0% of streams, avg popularity 33.7
             Indie = 33,404 tracks, 31.0% of streams, avg popularity 25.4
   --------------------------------------------------------------------- */
WITH tiered AS (
    SELECT
        stream_count,
        popularity,
        CASE WHEN label IN ('Sony Music Entertainment', 'Warner Music Group', 'Columbia Records',
                            'RCA Records', 'Def Jam Recordings', 'Atlantic Records', 'Epic Records',
                            'Republic Records', 'Island Records', 'Interscope Records',
                            'Capitol Records', 'Universal Music Group')
             THEN 'Major' ELSE 'Indie' END AS label_tier
    FROM dbo.streams
)
SELECT
    label_tier,
    COUNT(*)                                                          AS tracks,
    SUM(stream_count)                                                 AS total_streams,
    CAST(100.0 * SUM(stream_count) / SUM(SUM(stream_count)) OVER () AS DECIMAL(5,1)) AS stream_share_pct,
    CAST(AVG(stream_count * 1.0) AS DECIMAL(18,0))                    AS avg_streams_per_track,
    CAST(AVG(popularity * 1.0)   AS DECIMAL(5,1))                     AS avg_popularity
FROM tiered
GROUP BY label_tier;


/* ---------------------------------------------------------------------
   Q8. Top countries
   Business question: Which countries generate the most streams?
   Expected: US 19.1% | GB 7.9% | BR 6.1% | MX 5.6% | IN 5.1%
   --------------------------------------------------------------------- */
SELECT TOP (10)
    country,
    COUNT(*)                                                          AS tracks,
    SUM(stream_count)                                                 AS total_streams,
    CAST(100.0 * SUM(stream_count) / SUM(SUM(stream_count)) OVER () AS DECIMAL(5,1)) AS stream_share_pct
FROM dbo.streams
GROUP BY country
ORDER BY total_streams DESC;


/* ---------------------------------------------------------------------
   Q9. Explicit vs clean
   Business question: Do explicit tracks get more streams than clean tracks?
   Expected: Clean 37,576 tracks, avg 119,100 | Explicit 12,424 tracks, avg 116,197
   --------------------------------------------------------------------- */
SELECT
    CASE WHEN explicit = 1 THEN 'Explicit' ELSE 'Clean' END AS content_type,
    COUNT(*)                                                AS tracks,
    CAST(AVG(stream_count * 1.0) AS DECIMAL(18,0))          AS avg_streams,
    CAST(AVG(popularity * 1.0)   AS DECIMAL(5,1))           AS avg_popularity
FROM dbo.streams
GROUP BY explicit;


/* ---------------------------------------------------------------------
   Q10. Release day of the week (AVERAGES: see Q16 for why this misleads)
   Business question: Does the day of the week a track is released matter?
   Expected: Wednesday ~129,095 ... Friday ~103,129 (large differences in the mean)
   --------------------------------------------------------------------- */
SELECT
    release_day_of_week,
    COUNT(*)                                        AS tracks,
    CAST(AVG(stream_count * 1.0) AS DECIMAL(18,0))  AS avg_streams
FROM dbo.streams
GROUP BY release_day_of_week
ORDER BY avg_streams DESC;


/* ---------------------------------------------------------------------
   Q11. Popularity bands
   Business question: How do streams change across popularity bands?
   Expected: Low avg 7,836 | Medium 67,846 | High 624,632 | Very High 4,271,218
   --------------------------------------------------------------------- */
SELECT
    popularity_category,
    COUNT(*)                                        AS tracks,
    CAST(AVG(stream_count * 1.0) AS DECIMAL(18,0))  AS avg_streams,
    MIN(stream_count)                               AS min_streams,
    MAX(stream_count)                               AS max_streams
FROM dbo.streams
GROUP BY popularity_category
ORDER BY avg_streams;


/* ---------------------------------------------------------------------
   Q12. Danceability bands (the band is created in a CTE, then grouped)
   Business question: Do more danceable tracks get more streams?
   Expected: avg streams are about the same in all 3 bands (115K - 120K)
   --------------------------------------------------------------------- */
WITH banded AS (
    SELECT
        stream_count,
        popularity,
        CASE WHEN danceability < 0.5  THEN '1. Low (<0.5)'
             WHEN danceability < 0.75 THEN '2. Medium (0.5-0.75)'
             ELSE '3. High (>=0.75)' END AS danceability_band
    FROM dbo.streams
)
SELECT
    danceability_band,
    COUNT(*)                                        AS tracks,
    CAST(AVG(stream_count * 1.0) AS DECIMAL(18,0))  AS avg_streams,
    CAST(AVG(popularity * 1.0)   AS DECIMAL(5,1))   AS avg_popularity
FROM banded
GROUP BY danceability_band
ORDER BY danceability_band;


/* ---------------------------------------------------------------------
   Q13. #1 track in each genre (ROW_NUMBER + PARTITION BY)
   Business question: What is the most-streamed track in each genre?
   Expected: #1 overall = "The Roses" (Alternative) with 43,345,015 streams
   --------------------------------------------------------------------- */
WITH ranked AS (
    SELECT
        genre, track_name, artist_name, stream_count,
        ROW_NUMBER() OVER (PARTITION BY genre ORDER BY stream_count DESC) AS rn
    FROM dbo.streams
)
SELECT TOP (10)
    genre, track_name, artist_name, stream_count
FROM ranked
WHERE rn = 1
ORDER BY stream_count DESC;


/* ---------------------------------------------------------------------
   Q14. Prolific artists with the best streams per track (HAVING)
   Business question: Among artists with 50+ tracks, who has the best streams per track?
   Expected: #1 Prism Hart (58 tracks, ~576,658 avg streams per track)
   --------------------------------------------------------------------- */
SELECT TOP (10)
    artist_name,
    COUNT(*)                                        AS tracks,
    CAST(AVG(stream_count * 1.0) AS DECIMAL(18,0))  AS avg_streams_per_track
FROM dbo.streams
GROUP BY artist_name
HAVING COUNT(*) >= 50
ORDER BY avg_streams_per_track DESC;


/* =====================================================================
   BONUS (SQL Server only): MEDIANS with PERCENTILE_CONT
   Streams are heavily skewed (a few mega-hits), so the median describes
   a "typical" track better than the average.
   PERCENTILE_CONT is a window function in SQL Server, so we add DISTINCT
   to get one row per group.
   ===================================================================== */

/* ---------------------------------------------------------------------
   Q15. Median streams: major vs indie labels
   Expected: Major median = 28,832 | Indie median = 12,475  (about 2.3x)
   --------------------------------------------------------------------- */
WITH tiered AS (
    SELECT
        stream_count,
        CASE WHEN label IN ('Sony Music Entertainment', 'Warner Music Group', 'Columbia Records',
                            'RCA Records', 'Def Jam Recordings', 'Atlantic Records', 'Epic Records',
                            'Republic Records', 'Island Records', 'Interscope Records',
                            'Capitol Records', 'Universal Music Group')
             THEN 'Major' ELSE 'Indie' END AS label_tier
    FROM dbo.streams
)
SELECT DISTINCT
    label_tier,
    CAST(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY stream_count)
         OVER (PARTITION BY label_tier) AS DECIMAL(18,0)) AS median_streams
FROM tiered;


/* ---------------------------------------------------------------------
   Q16. Mean vs median streams by release day
   Expected: the mean swings from ~103K to ~129K, but the median stays
             between ~15.3K and ~16.5K -> the "best release day" in Q10 is
             just a few mega-hits, not a real effect.
   --------------------------------------------------------------------- */
SELECT DISTINCT
    release_day_of_week,
    CAST(AVG(stream_count * 1.0) OVER (PARTITION BY release_day_of_week) AS DECIMAL(18,0)) AS mean_streams,
    CAST(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY stream_count)
         OVER (PARTITION BY release_day_of_week) AS DECIMAL(18,0))                          AS median_streams
FROM dbo.streams
ORDER BY median_streams DESC;
