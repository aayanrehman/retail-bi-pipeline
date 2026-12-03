"""Data-quality checks on the warehouse. Run after `python pipeline/run.py`."""
import duckdb
import pytest


@pytest.fixture(scope="module")
def con():
    c = duckdb.connect("data/warehouse.duckdb", read_only=True)
    yield c
    c.close()


def one(con, sql):
    return con.execute(sql).fetchone()[0]


@pytest.mark.parametrize("table,key", [
    ("dim_product", "product_key"), ("dim_product", "stock_code"),
    ("dim_customer", "customer_key"), ("dim_customer", "customer_id"),
    ("dim_country", "country_key"), ("dim_date", "date_key"),
])
def test_dimension_keys_unique(con, table, key):
    assert one(con, f"SELECT count(*) - count(DISTINCT {key}) FROM {table}") == 0


@pytest.mark.parametrize("fk,dim,pk", [
    ("date_key", "dim_date", "date_key"),
    ("product_key", "dim_product", "product_key"),
    ("country_key", "dim_country", "country_key"),
])
def test_no_orphan_foreign_keys(con, fk, dim, pk):
    assert one(con, f"SELECT count(*) FROM fact_order_line f LEFT JOIN {dim} d ON f.{fk} = d.{pk} WHERE d.{pk} IS NULL") == 0


def test_fact_revenue_reconciles_to_staging(con):
    fact = one(con, "SELECT sum(line_amount) FROM fact_order_line")
    stg = one(con, "SELECT sum(line_amount) FROM stg_order_lines")
    assert fact == stg


def test_no_duplicate_lines_from_overlapping_sheets(con):
    assert one(con, "SELECT count(*) FROM (SELECT * FROM stg_order_lines GROUP BY ALL HAVING count(*) > 1)") == 0


def test_cancellations_are_negative_and_sales_positive(con):
    assert one(con, "SELECT count(*) FROM fact_order_line WHERE is_cancellation AND quantity > 0") == 0
    assert one(con, "SELECT count(*) FROM fact_order_line WHERE NOT is_cancellation AND quantity < 0") == 0


def test_line_amount_matches_quantity_times_price(con):
    assert one(con, "SELECT count(*) FROM fact_order_line WHERE line_amount <> quantity * unit_price") == 0
