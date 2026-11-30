# Spotify Artist Streaming EDA (2020-2025)

Exploratory data analysis of 50,000 Spotify-style tracks using **SQL Server (T-SQL in SSMS)** and **Python (Pandas, NumPy, Matplotlib)**.

**Goal:** understand what drives streams, and separate real patterns from noise.

## Dataset
| | |
|---|---|
| Rows / columns | 50,000 tracks / 33 columns |
| Artists / genres / labels / countries | 500 / 20 / 30 / 30 |
| Release dates | 2020-01-01 to 2025-12-31 |
| Key columns | `stream_count`, `popularity`, `genre`, `label`, `country`, audio features (danceability, energy, tempo, ...) |

## Project structure
```
spotify-eda-project/
├── data/spotify_artist_streaming_2020_2025.csv
├── sql/
│   ├── sqlserver/
│   │   ├── 01_create_database_and_load.sql   # SSMS: database, staging table, BULK INSERT, typed table, validation
│   │   └── 02_eda_queries.sql                # SSMS: 16 T-SQL queries
│   └── sqlite/spotify_eda_queries.sql        # same logic on SQLite so the notebook runs anywhere
├── spotify_eda.ipynb                         # full EDA notebook (already executed, outputs included)
├── charts/                                   # 10 charts exported from the notebook
├── requirements.txt
└── README.md
```

## How to run

### A) SQL in SSMS (SQL Server)
1. Copy the CSV to a simple folder on the SQL Server machine, e.g. `C:\SQLData\` (avoid Desktop / Downloads, otherwise BULK INSERT fails with "Access is denied").
2. Open `sql/sqlserver/01_create_database_and_load.sql` in SSMS, edit `@csv_path` if needed, then press **F5**. Check that the last query returns `50000` rows and `0` failed conversions.
3. Open `sql/sqlserver/02_eda_queries.sql`. Highlight one query at a time and press **F5**. Each query has an "Expected" comment so you can confirm your results.

### B) Python notebook
```bash
pip install -r requirements.txt
jupyter notebook spotify_eda.ipynb      # then Run All
```
The notebook also runs the same SQL logic on an in-memory SQLite database, so it needs no SQL Server. The numbers match the SSMS results.

## What the project covers
1. **Data quality checks:** missing values, duplicates, range checks, consistency of derived columns
2. **Cleaning and feature engineering:** date conversion, redundant column removal, major vs indie label tier
3. **Univariate analysis (NumPy):** percentiles, IQR outliers, skewness, top-N concentration
4. **SQL analysis (T-SQL):** 16 queries using `TOP`, `GROUP BY`, `HAVING`, `CASE WHEN`, CTEs and window functions (`LAG`, `SUM() OVER`, `ROW_NUMBER`, `PERCENTILE_CONT`)
5. **Pandas + Matplotlib deep-dive:** 10 charts, correlation analysis, SQL-vs-Pandas cross-check

### SQL Server details worth knowing
- **Staging table pattern:** the CSV is loaded as text into `stg_streams`, then converted with `TRY_CAST` into the typed table `streams`, so a bad value can never break the import.
- **`stream_count` is `BIGINT`:** total streams (~5.9 billion) are larger than the `INT` maximum, so `SUM()` on an `INT` column would overflow.
- **`AVG()` on integers returns an integer** in SQL Server, so averages use `AVG(col * 1.0)`.
- Computed groups (label tier, danceability band) are built in a CTE because T-SQL does not allow aliases in `GROUP BY`.

## Key findings
| Question | Finding |
|---|---|
| Distribution | Extremely skewed: mean is ~7x the median. **Top 1% of tracks earn ~34% of streams**; the bottom 50% earn ~2.5% |
| Genres | Pop + R&B = ~52% of streams, but also ~52% of tracks. Per-track medians are similar across genres, so this is a catalogue-size effect |
| Labels | **12 major labels: 33% of tracks but 69% of streams**; median track gets ~2.3x the streams of an indie track |
| Artists | **Top 10 artists (2% of artists) = ~59% of streams** (Gini 0.86), but more tracks does not mean better per-track performance |
| Predictors | Popularity tracks streams closely (r ~ 0.89 on log scale). Audio features, explicit flag and release day show no meaningful effect on typical (median) streams |
| Pitfall avoided | Mean streams differ by release day (~103K to ~129K), but medians are flat (~15K to 16.5K): the averages are driven by a few mega-hits |

![Streams distribution](charts/01_streams_distribution.png)
![Major vs indie](charts/05_major_vs_indie.png)
![Artist concentration](charts/06_artist_concentration.png)

## Limitations
- The data looks like a **sample or simulated dataset** (audio features are almost unrelated to streams), so findings describe this dataset, not the real Spotify platform.
- `stream_count` is a single total per track (not a time series), so "year" means release-year cohort.
- The major-vs-indie gap is descriptive, not proof that labels cause more streams.
- Popularity is derived from play counts on real Spotify, so its link with streams is expected rather than a causal finding.

## Next steps
- Predict `log_stream_count` with a regression / random forest and test whether any feature adds value beyond popularity.
- Build a Power BI dashboard on top of the SQL Server table.
- Repeat the analysis with real data from the Spotify Web API.
