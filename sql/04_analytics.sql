-- Execute after 01..03. Results are reproducible, without relying on today's date.
SET search_path TO dealership, public;

-- 01. Catalog: prices of Lexus entries.
SELECT car_id, auto_firm, cars_type, model_price FROM cars
WHERE auto_firm = 'Lexus' ORDER BY model_price, car_id;

-- 02. Car selection with at least 400 litres of cargo space.
SELECT car_id, auto_firm, cars_type, luggage_volume FROM cars
WHERE luggage_volume > 400 ORDER BY luggage_volume DESC, car_id;

-- 03. Sales history: actual sold configuration, clients and managers.
SELECT transaction_id, time_deal, auto_firm, body_color, salon_type,
       client_name, staff_name, price, has_credit
FROM v_deal_details ORDER BY time_deal, transaction_id;

-- 04. Monthly revenue and financing penetration (observed months).
SELECT * FROM v_monthly_sales ORDER BY month;

-- 05. Top sales teams: include managers with no deals, avoid grouping by name.
SELECT staff_id, staff_name, deal_count, revenue, average_deal_price
FROM v_staff_performance ORDER BY revenue DESC, staff_id;

-- 06. Top three clients by total purchases, regardless of manager.
-- First rank customers; only then attach the managers who served them.
WITH top_clients AS (
    SELECT client_id, client_name, deal_count, total_spent
    FROM v_customer_value WHERE deal_count > 0
    ORDER BY total_spent DESC, client_id LIMIT 3
)
SELECT t.client_id, t.client_name, t.deal_count, t.total_spent,
       string_agg(DISTINCT s.staff_name, ', ' ORDER BY s.staff_name) AS managers
FROM top_clients t
JOIN deals d USING (client_id)
JOIN staff s USING (staff_id)
GROUP BY t.client_id, t.client_name, t.deal_count, t.total_spent
ORDER BY t.total_spent DESC, t.client_id;

-- 07. Most expensive genuinely sold configuration in 2024 (all ties).
WITH ranked AS (
    SELECT transaction_id, auto_firm, body_color, salon_type, price,
           dense_rank() OVER (ORDER BY price DESC) AS price_rank
    FROM v_deal_details WHERE time_deal >= DATE '2024-01-01' AND time_deal < DATE '2025-01-01'
)
SELECT transaction_id, auto_firm, body_color, salon_type, price
FROM ranked WHERE price_rank = 1 ORDER BY transaction_id;

-- 08. Brand market share within this demo dealership, plus revenue rank.
SELECT auto_firm, count(*) AS sales, sum(price) AS revenue,
       round(100.0 * sum(price) / NULLIF(sum(sum(price)) OVER (), 0), 2) AS revenue_share_pct,
       dense_rank() OVER (ORDER BY sum(price) DESC) AS revenue_rank
FROM v_deal_details GROUP BY auto_firm ORDER BY revenue_rank, auto_firm;

-- 09. Month-over-month growth: fill missing months before computing LAG.
WITH bounds AS (
    SELECT date_trunc('month', min(time_deal)) AS first_month,
           date_trunc('month', max(time_deal)) AS last_month FROM deals
), calendar AS (
    SELECT generate_series(first_month, last_month, interval '1 month')::date AS month FROM bounds
), filled AS (
    SELECT c.month, coalesce(m.revenue, 0) AS revenue
    FROM calendar c LEFT JOIN v_monthly_sales m USING (month)
), with_prev AS (
    SELECT *, lag(revenue) OVER (ORDER BY month) AS prev_revenue FROM filled
)
SELECT month, revenue, prev_revenue,
       round(100.0 * (revenue - prev_revenue) / NULLIF(prev_revenue, 0), 2) AS monthly_growth_pct
FROM with_prev ORDER BY month;

-- 10. Financing and insurance by brand.
SELECT auto_firm, count(*) AS sales,
       count(*) FILTER (WHERE has_credit) AS financed_sales,
       round(100.0 * count(*) FILTER (WHERE has_credit) / count(*), 2) AS financed_pct,
       round(avg(amount_of_credit), 2) AS average_loan,
       count(*) FILTER (WHERE insurance) AS insured_sales
FROM v_deal_details GROUP BY auto_firm ORDER BY auto_firm;

-- 11. Test-drive activity by showroom.
SELECT salone_address, count(*) AS bookings,
       count(*) FILTER (WHERE status = 'completed') AS completed,
       count(*) FILTER (WHERE status = 'cancelled') AS cancelled,
       count(*) FILTER (WHERE status = 'no_show') AS no_shows
FROM testdrive GROUP BY salone_address ORDER BY bookings DESC, salone_address;

-- 12. Sales in the last eight calendar months of the available demo data.
-- Anchor to the newest sale so this remains useful when the data ages.
WITH anchor AS (SELECT max(time_deal) AS last_date FROM deals)
SELECT d.transaction_id, d.time_deal, d.auto_firm, d.client_name, d.price
FROM v_deal_details d CROSS JOIN anchor a
WHERE d.time_deal >= date_trunc('month', a.last_date) - interval '7 months'
  AND d.time_deal <= a.last_date
ORDER BY d.time_deal, d.transaction_id;
