-- Safe demonstration of a transactional business operation.
-- No persistent demo sale is created (identity numbers may advance).
BEGIN;
SET LOCAL search_path TO dealership, public;

SELECT register_sale(
    p_client_id => 1,
    p_staff_id => 1,
    p_car_id => 1,
    p_configuration_id => 1,
    p_sale_date => DATE '2025-01-15',
    p_price => 57000,
    p_insurance => true,
    p_loan_amount => 30000,
    p_interest_rate => 5.5,
    p_term_months => 24
) AS new_transaction_id;

SELECT * FROM v_deal_details
WHERE transaction_id = currval(pg_get_serial_sequence('deals','transaction_id'));

ROLLBACK;
