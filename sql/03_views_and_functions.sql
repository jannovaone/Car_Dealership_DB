BEGIN;
SET LOCAL search_path TO dealership, public;

-- One row per sale; financing is derived from the optional credit row.
CREATE VIEW v_deal_details AS
SELECT d.transaction_id, d.time_deal, d.client_id, c.client_name,
       d.staff_id, s.staff_name, d.car_id, ca.auto_firm, ca.cars_type,
       d.configuration_id, cc.body_color, cc.salon_type, cc.cruise_control,
       ca.model_price AS current_catalog_price, d.price, d.insurance,
       (cr.id IS NOT NULL) AS has_credit,
       cr.amount_of_credit, cr.percentage_of_credit, cr.term_months
FROM deals d
JOIN client c USING (client_id)
JOIN staff s USING (staff_id)
JOIN cars ca USING (car_id)
JOIN cars_configuration cc ON cc.id = d.configuration_id
LEFT JOIN credit cr ON cr.deals_id = d.transaction_id;

CREATE VIEW v_monthly_sales AS
SELECT date_trunc('month', time_deal)::date AS month,
       count(*) AS deal_count, sum(price) AS revenue,
       round(avg(price), 2) AS average_deal_price,
       count(*) FILTER (WHERE has_credit) AS financed_deals,
       count(*) FILTER (WHERE insurance) AS insured_deals,
       round(100.0 * count(*) FILTER (WHERE has_credit) / count(*), 2) AS financed_share_pct
FROM v_deal_details
GROUP BY 1;

-- Includes employees without any sales; no stored/stale transaction count.
CREATE VIEW v_staff_performance AS
SELECT s.staff_id, s.staff_name, count(d.transaction_id) AS deal_count,
       coalesce(sum(d.price), 0)::numeric(14,2) AS revenue,
       coalesce(round(avg(d.price), 2), 0)::numeric(12,2) AS average_deal_price,
       coalesce(round(sum(d.price * s.percentage_of_sales / 100), 2), 0)::numeric(14,2)
           AS estimated_commission_at_current_rate
FROM staff s LEFT JOIN deals d USING (staff_id)
GROUP BY s.staff_id;

CREATE VIEW v_customer_value AS
SELECT c.client_id, c.client_name, count(d.transaction_id) AS deal_count,
       coalesce(sum(d.price), 0)::numeric(14,2) AS total_spent,
       max(d.time_deal) AS last_purchase
FROM client c LEFT JOIN deals d USING (client_id)
GROUP BY c.client_id;

-- Atomic sale registration, with optional financing.
-- If any constraint or trigger fails, the whole function call is rolled back.
CREATE FUNCTION register_sale(
    p_client_id integer, p_staff_id integer, p_car_id integer,
    p_configuration_id integer, p_sale_date date, p_price numeric,
    p_insurance boolean DEFAULT false, p_loan_amount numeric DEFAULT NULL,
    p_interest_rate numeric DEFAULT NULL, p_term_months integer DEFAULT NULL
) RETURNS integer
LANGUAGE plpgsql SET search_path = dealership, pg_catalog AS $$
DECLARE new_id integer;
BEGIN
    IF NOT ((p_loan_amount IS NULL AND p_interest_rate IS NULL AND p_term_months IS NULL)
        OR (p_loan_amount IS NOT NULL AND p_interest_rate IS NOT NULL AND p_term_months IS NOT NULL)) THEN
        RAISE EXCEPTION 'Supply all three financing fields or none' USING ERRCODE = '23514';
    END IF;
    INSERT INTO deals (client_id, staff_id, car_id, configuration_id, time_deal, price, insurance)
    VALUES (p_client_id, p_staff_id, p_car_id, p_configuration_id, p_sale_date, p_price, p_insurance)
    RETURNING transaction_id INTO new_id;

    IF p_loan_amount IS NOT NULL THEN
        INSERT INTO credit (deals_id, amount_of_credit, percentage_of_credit, term_months)
        VALUES (new_id, p_loan_amount, p_interest_rate, p_term_months);
    END IF;
    RETURN new_id;
END;
$$;
COMMIT;
