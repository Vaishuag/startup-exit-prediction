SELECT VERSION();
SELECT CURRENT_USER();

CREATE DATABASE IF NOT EXISTS startup_db;
USE startup_db;

SELECT COUNT(*) FROM startups;
SELECT status, 
COUNT(*) FROM startups 
GROUP BY status;
SELECT COUNT(*) FROM startups WHERE funding_total_usd IS NULL;
SELECT COUNT(*) FROM startups WHERE founded_at IS NULL;
DESCRIBE startups;

SELECT COUNT(*) FROM startups;
SELECT status, COUNT(*) FROM startups GROUP BY status;
SELECT COUNT(*) FROM startups WHERE funding_total_usd IS NULL;
SELECT COUNT(*) FROM startups WHERE founded_at IS NULL;

SELECT status, COUNT(*) FROM startups GROUP BY status;
SELECT COUNT(*) FROM startups WHERE funding_total_usd IS NULL;
SELECT COUNT(*) FROM startups WHERE founded_at IS NULL;

SELECT COUNT(*) FROM startups WHERE funding_total_usd IS NULL;
SELECT COUNT(*) FROM startups WHERE founded_at IS NULL;

SELECT COUNT(*) FROM startups WHERE founded_at IS NULL;

-- ----------------------------------------------------------------------------------------------------------------------------------
-- Now — the actual analytical SQL queries
-- Query 1: Total funding by sector --

SELECT 
    market_grouped,
    COUNT(*) AS num_startups,
    SUM(funding_total_usd) AS total_funding,
    ROUND(AVG(funding_total_usd), 2) AS avg_funding
FROM startups
WHERE funding_total_usd IS NOT NULL
GROUP BY market_grouped
HAVING COUNT(*) >= 20
ORDER BY total_funding DESC;

-- Query 2: Year-over-year funding trend --
SELECT 
    MIN(YEAR(first_funding_at)) AS min_year,
    MAX(YEAR(first_funding_at)) AS max_year,
    COUNT(*) AS rows_with_date
FROM startups
WHERE first_funding_at IS NOT NULL;

-- Step 1: Find all the suspicious years (in MySQL)
SELECT YEAR(first_funding_at) AS yr, COUNT(*) AS n
FROM startups
GROUP BY YEAR(first_funding_at)
HAVING yr < 1995
ORDER BY yr;

-- Then list the actual rows:
SELECT name, status, founded_at, first_funding_at, last_funding_at
FROM startups
WHERE YEAR(first_funding_at) < 1995
ORDER BY first_funding_at;

-- ################################################################################################### --

-- Verify in MySQL: after Fix the bad dates in pandas --
SELECT COUNT(*) AS total_rows,
       SUM(first_funding_at IS NULL) AS null_first,
       SUM(last_funding_at IS NULL)  AS null_last,
       MIN(YEAR(first_funding_at))   AS min_year,
       MAX(YEAR(first_funding_at))   AS max_year
FROM startups;

-- Step 3: Query 2, the cohort trend --
SELECT
    YEAR(first_funding_at)            AS cohort_year,
    COUNT(*)                          AS num_startups,
    SUM(funding_total_usd)            AS total_funding,
    ROUND(AVG(funding_total_usd), 0)  AS avg_funding
FROM startups
WHERE first_funding_at IS NOT NULL
  AND funding_total_usd IS NOT NULL
GROUP BY YEAR(first_funding_at)
ORDER BY cohort_year;

-- Step 4: Add LAG() for year-over-year growth--
WITH yearly AS (
    SELECT
        YEAR(first_funding_at)  AS cohort_year,
        COUNT(*)                AS num_startups,
        SUM(funding_total_usd)  AS total_funding
    FROM startups
    WHERE first_funding_at IS NOT NULL
      AND funding_total_usd IS NOT NULL
      AND YEAR(first_funding_at) >= 2000
    GROUP BY YEAR(first_funding_at)
)
SELECT
    cohort_year,
    num_startups,
    total_funding,
    LAG(total_funding) OVER (ORDER BY cohort_year) AS prev_year_funding,
    ROUND(
        (total_funding - LAG(total_funding) OVER (ORDER BY cohort_year))
        / NULLIF(LAG(total_funding) OVER (ORDER BY cohort_year), 0) * 100
    , 1) AS yoy_pct_change
FROM yearly
ORDER BY cohort_year;

-- Something in your output you should question --
SELECT YEAR(first_funding_at) AS yr,
       COUNT(*)                AS n,
       SUM(target)             AS acquired,
       ROUND(AVG(target)*100,1) AS pct_acquired
FROM startups
WHERE first_funding_at IS NOT NULL
GROUP BY YEAR(first_funding_at)
HAVING yr >= 2000
ORDER BY yr;

-- Query 3: Top 3 startups per sector --
WITH ranked AS (
    SELECT
        TRIM(market_grouped) AS sector,
        name,
        status,
        funding_total_usd,
        ROW_NUMBER() OVER (PARTITION BY TRIM(market_grouped) ORDER BY funding_total_usd DESC) AS rn,
        RANK()       OVER (PARTITION BY TRIM(market_grouped) ORDER BY funding_total_usd DESC) AS rnk,
        DENSE_RANK() OVER (PARTITION BY TRIM(market_grouped) ORDER BY funding_total_usd DESC) AS drnk
    FROM startups
    WHERE funding_total_usd IS NOT NULL
      AND TRIM(market_grouped) NOT IN ('Other')
)
SELECT *
FROM ranked
WHERE rn <= 3
ORDER BY sector, rn;

-- Now see the difference between the three functions by finding where they disagree: --
WITH ranked AS (
    SELECT TRIM(market_grouped) AS sector, name, funding_total_usd,
           ROW_NUMBER() OVER (PARTITION BY TRIM(market_grouped) ORDER BY funding_total_usd DESC) AS rn,
           RANK()       OVER (PARTITION BY TRIM(market_grouped) ORDER BY funding_total_usd DESC) AS rnk,
           DENSE_RANK() OVER (PARTITION BY TRIM(market_grouped) ORDER BY funding_total_usd DESC) AS drnk
    FROM startups
    WHERE funding_total_usd IS NOT NULL
)
SELECT * FROM ranked
WHERE rn <> rnk
ORDER BY sector, rn
LIMIT 15;

-- ------------------------------------------------------ --
-- Full runnable version with the tiebreaker --
 
WITH ranked AS (
    SELECT
        TRIM(market_grouped) AS sector,
        name,
        status,
        funding_total_usd,
        ROW_NUMBER() OVER (
            PARTITION BY TRIM(market_grouped)
            ORDER BY funding_total_usd DESC, name
        ) AS rn
    FROM startups
    WHERE funding_total_usd IS NOT NULL
      AND TRIM(market_grouped) <> 'Other'
)
SELECT *
FROM ranked
WHERE rn <= 3
ORDER BY sector, rn;

-- Ties query (also a full statement) --
WITH ranked AS (
    SELECT
        TRIM(market_grouped) AS sector,
        name,
        funding_total_usd,
        ROW_NUMBER() OVER (PARTITION BY TRIM(market_grouped) ORDER BY funding_total_usd DESC) AS rn,
        RANK()       OVER (PARTITION BY TRIM(market_grouped) ORDER BY funding_total_usd DESC) AS rnk,
        DENSE_RANK() OVER (PARTITION BY TRIM(market_grouped) ORDER BY funding_total_usd DESC) AS drnk
    FROM startups
    WHERE funding_total_usd IS NOT NULL
)
SELECT *
FROM ranked
WHERE rn <> rnk
ORDER BY sector, rn
LIMIT 15;

-- Query 4: time from first funding to acquisition
-- 4a. Basic comparison by outcome
SELECT
    status,
    COUNT(*)                                   AS n,
    ROUND(AVG(DATEDIFF(last_funding_at, first_funding_at)), 0) AS avg_span_days,
    MIN(DATEDIFF(last_funding_at, first_funding_at))           AS min_span,
    MAX(DATEDIFF(last_funding_at, first_funding_at))           AS max_span,
    ROUND(AVG(DATEDIFF(last_funding_at, first_funding_at) = 0) * 100, 1) AS pct_single_date
FROM startups
WHERE first_funding_at IS NOT NULL
  AND last_funding_at  IS NOT NULL
GROUP BY status;

 -- -----------------------

-- 4b. Median span by outcome (CTE + ROW_NUMBER + COUNT OVER)
WITH spans AS (
    SELECT status,
           DATEDIFF(last_funding_at, first_funding_at) AS span_days
    FROM startups
    WHERE first_funding_at IS NOT NULL
      AND last_funding_at  IS NOT NULL
),
ordered AS (
    SELECT status, span_days,
           ROW_NUMBER() OVER (PARTITION BY status ORDER BY span_days) AS rn,
           COUNT(*)     OVER (PARTITION BY status)                    AS cnt
    FROM spans
)
SELECT status, ROUND(AVG(span_days), 0) AS median_span_days
FROM ordered
WHERE rn IN (FLOOR((cnt + 1) / 2), CEIL((cnt + 1) / 2))
GROUP BY status;

-- Test out come after finally updating the Block 3 python code --
SELECT COUNT(*) AS total,
       SUM(market_grouped LIKE ' %') AS still_padded,
       COUNT(DISTINCT market_grouped) AS n_sectors
FROM startups;

SELECT status, ROUND(AVG(funding_rounds = 1)*100, 1) AS pct_single_round
FROM startups GROUP BY status;