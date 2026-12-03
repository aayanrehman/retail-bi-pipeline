-- name: monthly_kpis
-- Net revenue, orders, AOV and month-over-month growth.
WITH m AS (
    SELECT d.year, d.month,
           sum(f.line_amount)                                              AS net_revenue,
           count(DISTINCT f.invoice) FILTER (WHERE NOT f.is_cancellation)  AS orders,
           count(DISTINCT f.customer_key)                                  AS active_customers
    FROM fact_order_line f JOIN dim_date d USING (date_key)
    GROUP BY ALL
)
SELECT *, round(net_revenue / orders, 2)                                   AS aov,
       round(100.0 * (net_revenue / lag(net_revenue) OVER (ORDER BY year, month) - 1), 1) AS mom_growth_pct
FROM m ORDER BY year, month;

-- name: cohort_retention
-- Share of each first-purchase cohort that ordered again N months later.
WITH activity AS (
    SELECT DISTINCT c.customer_key, c.cohort_month,
           date_diff('month', strptime(c.cohort_month, '%Y-%m'), date_trunc('month', f.invoice_ts)) AS month_n
    FROM fact_order_line f JOIN dim_customer c USING (customer_key)
    WHERE NOT f.is_cancellation
), counts AS (
    SELECT cohort_month, month_n, count(*) AS customers FROM activity GROUP BY cohort_month, month_n
)
SELECT *, round(100.0 * customers / first_value(customers) OVER (PARTITION BY cohort_month ORDER BY month_n), 1) AS retention_pct
FROM counts ORDER BY cohort_month, month_n;

-- name: top_products
-- Top 10 products by net revenue, with their cancellation rate.
SELECT p.stock_code, p.description,
       sum(f.line_amount) AS net_revenue,
       round(100.0 * sum(-f.quantity) FILTER (WHERE f.is_cancellation)
             / sum(f.quantity) FILTER (WHERE NOT f.is_cancellation), 2) AS cancelled_units_pct
FROM fact_order_line f JOIN dim_product p USING (product_key)
GROUP BY ALL ORDER BY net_revenue DESC LIMIT 10;

-- name: customer_pareto
-- Share of revenue from the top 20% of customers.
WITH c AS (
    SELECT customer_key, sum(line_amount) AS revenue,
           ntile(5) OVER (ORDER BY sum(line_amount) DESC) AS quintile
    FROM fact_order_line WHERE customer_key IS NOT NULL GROUP BY customer_key
)
SELECT round(100.0 * sum(revenue) FILTER (WHERE quintile = 1) / sum(revenue), 1) AS top20_revenue_share_pct FROM c;
