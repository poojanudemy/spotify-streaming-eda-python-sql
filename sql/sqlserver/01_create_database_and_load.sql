/* =====================================================================
   Spotify Artist Streaming EDA - SQL Server setup (run in SSMS)
   ---------------------------------------------------------------------
   What this script does
     1. Creates a database called SpotifyEDA
     2. Creates a STAGING table where every column is text (so the import
        can never fail because of a data-type problem)
     3. Loads the CSV into the staging table with BULK INSERT
     4. Creates the final, properly typed table dbo.streams and fills it
        (this is the "cleaning" step: text -> INT / DECIMAL / DATE / BIT)
     5. Validates the load

   Before you run it
     a) Copy spotify_artist_streaming_2020_2025.csv to a simple folder on
        the machine where SQL Server runs, e.g.  C:\SQLData\
        (BULK INSERT is read by the SQL Server service, so avoid Desktop /
         Downloads / OneDrive folders: you will get
         "Operating system error code 5 (Access is denied)".)
     b) Edit @csv_path in STEP 3 if you used a different folder.
     c) Select all (Ctrl+A) and press Execute (F5).

   If BULK INSERT still fails (permissions), use the wizard instead:
     right-click SpotifyEDA -> Tasks -> Import Flat File...
     -> table name: stg_streams (schema dbo), and in "Modify Columns" set
        EVERY column to varchar(100) / allow nulls. Then skip STEP 3.

   Important data-type notes
     * stream_count is BIGINT on purpose. Total streams are ~5.9 billion,
       which is bigger than the INT maximum (2.1 billion); SUM() on an INT
       column would crash with an arithmetic overflow error.
     * [key] and [mode] are written in square brackets because KEY is a
       reserved word in T-SQL.
     * is_explicit_bool is not carried over: it is identical to explicit.
   ===================================================================== */


/* ---------- STEP 1: create the database ---------- */
IF DB_ID('SpotifyEDA') IS NULL
    CREATE DATABASE SpotifyEDA;
GO

USE SpotifyEDA;
GO


/* ---------- STEP 2: staging table (all text) ---------- */
DROP TABLE IF EXISTS dbo.stg_streams;
GO

CREATE TABLE dbo.stg_streams (
    track_id            VARCHAR(100),
    track_name          VARCHAR(100),
    artist_name         VARCHAR(100),
    album_name          VARCHAR(100),
    release_date        VARCHAR(100),
    genre               VARCHAR(100),
    duration_ms         VARCHAR(100),
    popularity          VARCHAR(100),
    danceability        VARCHAR(100),
    energy              VARCHAR(100),
    [key]               VARCHAR(100),
    loudness            VARCHAR(100),
    [mode]              VARCHAR(100),
    instrumentalness    VARCHAR(100),
    tempo               VARCHAR(100),
    stream_count        VARCHAR(100),
    country             VARCHAR(100),
    explicit            VARCHAR(100),
    label               VARCHAR(100),
    release_year        VARCHAR(100),
    release_month       VARCHAR(100),
    release_day_of_week VARCHAR(100),
    duration_minutes    VARCHAR(100),
    popularity_category VARCHAR(100),
    loudness_category   VARCHAR(100),
    key_name            VARCHAR(100),
    mode_name           VARCHAR(100),
    is_explicit_bool    VARCHAR(100),
    release_quarter     VARCHAR(100),
    is_weekend_release  VARCHAR(100),
    log_stream_count    VARCHAR(100),
    upbeat_score        VARCHAR(100),
    artist_track_count  VARCHAR(100)
);
GO


/* ---------- STEP 3: load the CSV into the staging table ---------- */
DECLARE @csv_path NVARCHAR(400) = N'C:\SQLData\spotify_artist_streaming_2020_2025.csv';   -- <== EDIT IF NEEDED

DECLARE @sql NVARCHAR(MAX) = N'
BULK INSERT dbo.stg_streams
FROM ''' + @csv_path + N'''
WITH (
    FIRSTROW        = 2,        -- row 1 is the header
    FIELDTERMINATOR = '','',
    ROWTERMINATOR   = ''0x0a'', -- this file uses Unix (LF) line endings
    TABLOCK
);';

EXEC sys.sp_executesql @sql;
GO

-- Check: should return 50000
SELECT COUNT(*) AS staged_rows FROM dbo.stg_streams;
GO


/* ---------- STEP 4: final typed table ---------- */
DROP TABLE IF EXISTS dbo.streams;
GO

CREATE TABLE dbo.streams (
    track_id            VARCHAR(36)   NOT NULL PRIMARY KEY,
    track_name          VARCHAR(60),
    artist_name         VARCHAR(60),
    album_name          VARCHAR(60),
    release_date        DATE,
    genre               VARCHAR(30),
    duration_ms         INT,
    popularity          INT,
    danceability        DECIMAL(5,4),
    energy              DECIMAL(5,4),
    [key]               INT,
    loudness            DECIMAL(6,2),
    [mode]              INT,
    instrumentalness    DECIMAL(5,4),
    tempo               DECIMAL(6,2),
    stream_count        BIGINT,
    country             VARCHAR(5),
    explicit            BIT,
    label               VARCHAR(50),
    release_year        INT,
    release_month       INT,
    release_day_of_week VARCHAR(15),
    duration_minutes    DECIMAL(5,2),
    popularity_category VARCHAR(20),
    loudness_category   VARCHAR(20),
    key_name            VARCHAR(5),
    mode_name           VARCHAR(10),
    release_quarter     CHAR(2),
    is_weekend_release  BIT,
    log_stream_count    DECIMAL(8,4),
    upbeat_score        DECIMAL(5,4),
    artist_track_count  INT
);
GO

INSERT INTO dbo.streams
SELECT
    LTRIM(RTRIM(track_id)),
    track_name,
    artist_name,
    album_name,
    TRY_CAST(release_date AS DATE),
    genre,
    TRY_CAST(duration_ms AS INT),
    TRY_CAST(popularity AS INT),
    TRY_CAST(danceability AS DECIMAL(5,4)),
    TRY_CAST(energy AS DECIMAL(5,4)),
    TRY_CAST([key] AS INT),
    TRY_CAST(loudness AS DECIMAL(6,2)),
    TRY_CAST([mode] AS INT),
    TRY_CAST(instrumentalness AS DECIMAL(5,4)),
    TRY_CAST(tempo AS DECIMAL(6,2)),
    TRY_CAST(stream_count AS BIGINT),
    country,
    CASE WHEN explicit = 'True' THEN 1 ELSE 0 END,
    label,
    TRY_CAST(release_year AS INT),
    TRY_CAST(release_month AS INT),
    release_day_of_week,
    TRY_CAST(duration_minutes AS DECIMAL(5,2)),
    popularity_category,
    loudness_category,
    key_name,
    mode_name,
    release_quarter,
    CASE WHEN is_weekend_release = 'True' THEN 1 ELSE 0 END,
    TRY_CAST(log_stream_count AS DECIMAL(8,4)),
    TRY_CAST(upbeat_score AS DECIMAL(5,4)),
    -- REPLACE removes a stray carriage return if the file had Windows (CRLF) line endings
    TRY_CAST(REPLACE(artist_track_count, CHAR(13), '') AS INT)
FROM dbo.stg_streams;
GO


/* ---------- STEP 5: validate the load ---------- */
-- Expected result:
--   rows_loaded = 50000 | total_streams = 5918946214 | first_release = 2020-01-01
--   last_release = 2025-12-31 | rows_with_failed_conversion = 0
SELECT
    COUNT(*)                         AS rows_loaded,
    SUM(stream_count)                AS total_streams,
    MIN(release_date)                AS first_release,
    MAX(release_date)                AS last_release,
    SUM(CASE WHEN release_date IS NULL OR duration_ms IS NULL OR popularity IS NULL
              OR danceability IS NULL OR energy IS NULL OR [key] IS NULL
              OR loudness IS NULL OR [mode] IS NULL OR instrumentalness IS NULL
              OR tempo IS NULL OR stream_count IS NULL OR release_year IS NULL
              OR release_month IS NULL OR duration_minutes IS NULL
              OR log_stream_count IS NULL OR upbeat_score IS NULL
              OR artist_track_count IS NULL
             THEN 1 ELSE 0 END)      AS rows_with_failed_conversion
FROM dbo.streams;
GO

-- Optional clean-up once everything above looks right:
-- DROP TABLE dbo.stg_streams;
