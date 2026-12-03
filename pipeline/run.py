"""Run the pipeline: raw Parquet -> DuckDB star schema -> curated Parquet (Athena layout)."""
from pathlib import Path
import duckdb

DB = "data/warehouse.duckdb"
CURATED = Path("data/curated")
TABLES = ["dim_date", "dim_product", "dim_customer", "dim_country", "fact_order_line"]


def run(db_path: str = DB) -> duckdb.DuckDBPyConnection:
    con = duckdb.connect(db_path)
    con.execute(Path("pipeline/transform.sql").read_text())
    CURATED.mkdir(parents=True, exist_ok=True)
    for t in TABLES:
        n = con.execute(f"SELECT count(*) FROM {t}").fetchone()[0]
        if t == "fact_order_line":
            # Hive-style year/month partitions, the layout Athena partition projection expects
            con.execute(f"""COPY (SELECT *, year(invoice_ts) AS year, month(invoice_ts) AS month FROM {t})
                            TO '{CURATED / t}' (FORMAT PARQUET, PARTITION_BY (year, month), OVERWRITE_OR_IGNORE)""")
        else:
            (CURATED / t).mkdir(exist_ok=True)  # one folder per table, as Athena expects
            con.execute(f"COPY {t} TO '{CURATED / t / 'part-0.parquet'}' (FORMAT PARQUET)")
        print(f"curated: {t}: {n:,} rows")
    return con


if __name__ == "__main__":
    run()
