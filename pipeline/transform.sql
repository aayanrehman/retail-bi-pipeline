-- Transform: clean the raw zone and model it as a star schema.
-- Runs in DuckDB; the same SQL is Athena/Presto-compatible apart from CREATE OR REPLACE.

-- 1. Staging: one row per real order line.
--    * The two source sheets overlap (Dec 1-9, 2010), so exact duplicate lines are removed.
--    * Invoices starting with 'C' are cancellations; they are kept and flagged, not dropped.
--    * Non-product stock codes (postage, fees, manual adjustments) are excluded from sales.
CREATE OR REPLACE TABLE stg_order_lines AS
WITH src AS (
    SELECT * EXCLUDE (source_sheet) FROM read_parquet('data/raw/online_retail/*.parquet')
), dedup AS (
    SELECT DISTINCT * FROM src
)
SELECT
    invoice,
    upper(trim(stock_code))                         AS stock_code,
    nullif(trim(description), '')                   AS description,
    quantity,
    CAST(invoice_ts AS TIMESTAMP)                   AS invoice_ts,
    CAST(unit_price AS DECIMAL(10, 2))              AS unit_price,
    CAST(CAST(customer_id AS BIGINT) AS VARCHAR)    AS customer_id,
    trim(country)                                   AS country,
    invoice LIKE 'C%'                               AS is_cancellation,
    CAST(quantity * unit_price AS DECIMAL(14, 2))   AS line_amount
FROM dedup
WHERE customer_id IS NOT NULL
  AND unit_price > 0
  AND quantity <> 0
  AND NOT regexp_matches(upper(stock_code), '^(POST|DOT|M|C2|BANK CHARGES|AMAZONFEE|ADJUST.*|TEST.*|D|S|B|PADS|CRUK|GIFT.*)$');

-- 2. Dimensions
CREATE OR REPLACE TABLE dim_date AS
SELECT
    CAST(strftime(d, '%Y%m%d') AS INTEGER) AS date_key,
    d                                      AS full_date,
    year(d)                                AS year,
    quarter(d)                             AS quarter,
    month(d)                               AS month,
    strftime(d, '%b')                      AS month_name,
    isodow(d)                              AS day_of_week,
    isodow(d) IN (6, 7)                    AS is_weekend
FROM (SELECT unnest(range(DATE '2009-12-01', DATE '2011-12-31', INTERVAL 1 DAY))::DATE AS d);

CREATE OR REPLACE TABLE dim_product AS
SELECT
    row_number() OVER (ORDER BY stock_code)  AS product_key,
    stock_code,
    -- a code can carry several spellings; keep the most frequent one
    mode(description)                        AS description
FROM stg_order_lines
GROUP BY stock_code;

CREATE OR REPLACE TABLE dim_customer AS
SELECT
    row_number() OVER (ORDER BY customer_id) AS customer_key,
    customer_id,
    arg_max(country, invoice_ts)             AS country,   -- latest country on file
    CAST(min(invoice_ts) AS DATE)            AS first_order_date,
    strftime(min(invoice_ts), '%Y-%m')       AS cohort_month
FROM stg_order_lines
WHERE NOT is_cancellation
GROUP BY customer_id;

CREATE OR REPLACE TABLE dim_country AS
SELECT
    row_number() OVER (ORDER BY country) AS country_key,
    country,
    country = 'United Kingdom'           AS is_domestic
FROM (SELECT DISTINCT country FROM stg_order_lines);

-- 3. Fact: grain = one order line
CREATE OR REPLACE TABLE fact_order_line AS
SELECT
    s.invoice,
    CAST(strftime(s.invoice_ts, '%Y%m%d') AS INTEGER) AS date_key,
    p.product_key,
    c.customer_key,
    k.country_key,
    s.invoice_ts,
    s.quantity,
    s.unit_price,
    s.line_amount,
    s.is_cancellation
FROM stg_order_lines s
JOIN dim_product  p USING (stock_code)
JOIN dim_country  k USING (country)
LEFT JOIN dim_customer c USING (customer_id);
