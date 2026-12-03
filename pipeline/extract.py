"""Extract: land the raw UCI Online Retail II workbook as Parquet in a raw zone.

The layout mirrors an S3 data lake (raw/ -> curated/), so the same files can be
synced to s3://<bucket>/ and queried with Athena (see sql/athena_ddl.sql).
"""
from pathlib import Path
import sys
import pandas as pd

LANDING = Path("data/landing/online_retail_II.xlsx")
RAW = Path("data/raw/online_retail")
SOURCE_URL = "https://archive.ics.uci.edu/static/public/502/online+retail+ii.zip"

COLUMNS = {
    "Invoice": "invoice", "StockCode": "stock_code", "Description": "description",
    "Quantity": "quantity", "InvoiceDate": "invoice_ts", "Price": "unit_price",
    "Customer ID": "customer_id", "Country": "country",
}


def extract() -> int:
    if not LANDING.exists():
        sys.exit(f"Missing {LANDING}. Download and unzip {SOURCE_URL} into data/landing/")
    RAW.mkdir(parents=True, exist_ok=True)
    total = 0
    for sheet, df in pd.read_excel(LANDING, sheet_name=None, dtype={"Invoice": str, "StockCode": str, "Description": str}).items():
        df = df.rename(columns=COLUMNS)
        df["source_sheet"] = sheet
        out = RAW / f"{sheet.replace(' ', '_')}.parquet"
        df.to_parquet(out, index=False)
        print(f"raw: {sheet}: {len(df):,} rows -> {out}")
        total += len(df)
    return total


if __name__ == "__main__":
    extract()
