# Retail BI Pipeline

An end-to-end business intelligence pipeline on **1.07M e-commerce transactions** ([UCI Online Retail II](https://archive.ics.uci.edu/dataset/502/online+retail+ii)): extract → clean → star schema → partitioned Parquet for **Amazon S3 + Athena** → SQL KPIs and statistical tests.

**Results:** [reports/findings.md](reports/findings.md)

## What it does

| Stage | File | What happens |
|---|---|---|
| Extract | `pipeline/extract.py` | Lands the raw workbook (2 sheets, 1,067,371 rows) as Parquet in a raw zone |
| Transform | `pipeline/transform.sql` | Removes 34,335 duplicate lines from overlapping source sheets, flags cancellations, drops fees and postage codes, and builds a star schema |
| Load | `pipeline/run.py` | Writes curated Parquet, one prefix per table, with the fact table partitioned by `year=/month=` |
| Query in AWS | `sql/athena_ddl.sql` | Athena external tables with partition projection, so there is no crawler or `MSCK REPAIR` step |
| Test | `tests/test_quality.py` | 13 data-quality checks: unique keys, no orphan foreign keys, revenue reconciles to staging, no duplicates |
| Analyze | `sql/kpis.sql`, `analysis/stats.py` | MoM growth, cohort retention and customer Pareto in SQL; Welch t-test, chi-squared and OLS regression in Python |

## Star schema

```mermaid
erDiagram
    fact_order_line }o--|| dim_date : date_key
    fact_order_line }o--|| dim_product : product_key
    fact_order_line }o--o| dim_customer : customer_key
    fact_order_line }o--|| dim_country : country_key
    fact_order_line {
        string invoice
        int date_key
        bigint product_key
        bigint customer_key
        bigint country_key
        bigint quantity
        decimal unit_price
        decimal line_amount
        boolean is_cancellation
    }
```

The fact table's grain is one order line (794,165 rows). Cancellations stay in the fact table as negative lines, so net revenue is a plain `SUM(line_amount)`.

## Selected findings

- The top 20% of customers drive **76.8%** of revenue.
- International orders are worth **+44.8%** more than UK orders with the same basket size (OLS on log order value, p < 0.001).
- Cancellation share differs by market: **19.7%** of international invoices vs **16.3%** of UK invoices (chi-squared = 29.7, p < 0.001).

![Monthly revenue](reports/monthly_revenue.png)

## Run it

```bash
python3.12 -m venv .venv && .venv/bin/pip install -r requirements.txt
mkdir -p data/landing && curl -L -o data/landing/retail.zip https://archive.ics.uci.edu/static/public/502/online+retail+ii.zip && unzip data/landing/retail.zip -d data/landing
.venv/bin/python pipeline/extract.py     # raw zone
.venv/bin/python pipeline/run.py         # star schema + curated Parquet
.venv/bin/python -m pytest -q tests      # data-quality checks
.venv/bin/python analysis/stats.py       # KPIs, tests, charts -> reports/
```

To query it in AWS, run `aws s3 sync data/curated s3://<bucket>/curated/`, then run `sql/athena_ddl.sql` in Athena. QuickSight can connect to the `retail_bi` database directly.

**Stack:** Python, SQL (DuckDB, Athena/Presto dialect), Parquet, pandas, SciPy, statsmodels, matplotlib, pytest
