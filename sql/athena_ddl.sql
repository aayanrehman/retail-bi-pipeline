-- Athena DDL over the curated zone once it is synced to S3:
--   aws s3 sync data/curated s3://<your-bucket>/curated/
-- Replace <your-bucket>. Partition projection means no MSCK REPAIR / Glue crawler run is needed.

CREATE DATABASE IF NOT EXISTS retail_bi;

CREATE EXTERNAL TABLE IF NOT EXISTS retail_bi.fact_order_line (
    invoice          string,
    date_key         int,
    product_key      bigint,
    customer_key     bigint,
    country_key      bigint,
    invoice_ts       timestamp,
    quantity         bigint,
    unit_price       decimal(10,2),
    line_amount      decimal(14,2),
    is_cancellation  boolean
)
PARTITIONED BY (year int, month int)
STORED AS PARQUET
LOCATION 's3://<your-bucket>/curated/fact_order_line/'
TBLPROPERTIES (
    'projection.enabled'      = 'true',
    'projection.year.type'    = 'integer', 'projection.year.range'  = '2009,2011',
    'projection.month.type'   = 'integer', 'projection.month.range' = '1,12',
    'storage.location.template' = 's3://<your-bucket>/curated/fact_order_line/year=${year}/month=${month}/'
);

CREATE EXTERNAL TABLE IF NOT EXISTS retail_bi.dim_product (
    product_key bigint, stock_code string, description string
) STORED AS PARQUET LOCATION 's3://<your-bucket>/curated/dim_product/';

CREATE EXTERNAL TABLE IF NOT EXISTS retail_bi.dim_customer (
    customer_key bigint, customer_id string, country string, first_order_date date, cohort_month string
) STORED AS PARQUET LOCATION 's3://<your-bucket>/curated/dim_customer/';

CREATE EXTERNAL TABLE IF NOT EXISTS retail_bi.dim_country (
    country_key bigint, country string, is_domestic boolean
) STORED AS PARQUET LOCATION 's3://<your-bucket>/curated/dim_country/';

CREATE EXTERNAL TABLE IF NOT EXISTS retail_bi.dim_date (
    date_key int, full_date date, year int, quarter int, month int, month_name string,
    day_of_week int, is_weekend boolean
) STORED AS PARQUET LOCATION 's3://<your-bucket>/curated/dim_date/';
