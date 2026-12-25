-- Run on a fresh demo database. All inserted rows are rolled back.
-- PostgreSQL sequences are not transactional, so successful/failed test inserts
-- may advance identity counters; this is normal and does not change table rows.
BEGIN;
SET LOCAL search_path TO dealership, public;

DO $$
DECLARE
    sale_id integer;
    invalid_cfg integer;
    before_count bigint;
    slot testdrive%ROWTYPE;
BEGIN
    -- Exact fixture counts and aggregate checks also catch incorrect joins.
    IF (SELECT count(*) FROM cars) <> 16 OR
       (SELECT count(*) FROM cars_configuration) <> 14 OR
       (SELECT count(*) FROM car_configuration_relation) <> 47 OR
       (SELECT count(*) FROM client) <> 32 OR
       (SELECT count(*) FROM staff) <> 17 OR
       (SELECT count(*) FROM deals) <> 96 OR
       (SELECT count(*) FROM credit) <> 63 OR
       (SELECT count(*) FROM testdrive) <> 96 THEN
        RAISE EXCEPTION 'FAIL: fixture counts mismatch';
    END IF;
    IF (SELECT count(*) FROM v_deal_details) <> 96 OR
       (SELECT sum(price) FROM v_deal_details) <> 6724500 OR
       (SELECT sum(revenue) FROM v_monthly_sales) <> 6724500 OR
       (SELECT sum(revenue) FROM v_staff_performance) <> 6724500 OR
       (SELECT sum(total_spent) FROM v_customer_value) <> 6724500 OR
       (SELECT count(*) FROM v_deal_details WHERE has_credit) <> 63 OR
       (SELECT count(*) FROM v_monthly_sales) <> 12 OR
       (SELECT deal_count FROM v_staff_performance WHERE staff_id=17) <> 0 THEN
        RAISE EXCEPTION 'FAIL: analytical views inconsistent';
    END IF;
    RAISE NOTICE 'PASS: fixtures and analytical aggregates';

    BEGIN
        UPDATE cars SET model_price = -1 WHERE car_id = 1;
        RAISE EXCEPTION 'FAIL: negative catalog price accepted';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE 'PASS: negative catalog price rejected';
    END;
    BEGIN
        UPDATE deals SET price = 0 WHERE transaction_id = 1;
        RAISE EXCEPTION 'FAIL: zero sale price accepted';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE 'PASS: zero sale price rejected';
    END;
    BEGIN
        UPDATE deals SET client_id = NULL WHERE transaction_id = 1;
        RAISE EXCEPTION 'FAIL: mandatory client missing';
    EXCEPTION WHEN not_null_violation THEN
        RAISE NOTICE 'PASS: mandatory client enforced';
    END;
    BEGIN
        UPDATE deals SET client_id = 99999 WHERE transaction_id = 1;
        RAISE EXCEPTION 'FAIL: unknown client accepted';
    EXCEPTION WHEN foreign_key_violation THEN
        RAISE NOTICE 'PASS: client foreign key enforced';
    END;
    SELECT id INTO invalid_cfg FROM cars_configuration cc
    WHERE NOT EXISTS (SELECT 1 FROM car_configuration_relation r
                      WHERE r.car_id=1 AND r.configuration_id=cc.id)
    LIMIT 1;
    IF invalid_cfg IS NULL THEN RAISE EXCEPTION 'FAIL: invalid configuration fixture missing'; END IF;
    BEGIN
        UPDATE deals SET configuration_id=invalid_cfg WHERE transaction_id=1;
        RAISE EXCEPTION 'FAIL: unsupported configuration accepted';
    EXCEPTION WHEN foreign_key_violation THEN
        RAISE NOTICE 'PASS: incompatible car/configuration rejected';
    END;
    BEGIN
        INSERT INTO client(client_name,contact_info,passport)
        VALUES ('Test','test@example.invalid','DEMO-ID-0001');
        RAISE EXCEPTION 'FAIL: duplicate document identifier accepted';
    EXCEPTION WHEN unique_violation THEN
        RAISE NOTICE 'PASS: duplicate document identifier rejected';
    END;
    BEGIN
        UPDATE staff SET percentage_of_sales=101 WHERE staff_id=1;
        RAISE EXCEPTION 'FAIL: percentage over 100 accepted';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE 'PASS: commission range enforced';
    END;
    BEGIN
        INSERT INTO credit(deals_id,amount_of_credit,percentage_of_credit,term_months)
        VALUES (2,100,5,12);
        RAISE EXCEPTION 'FAIL: second loan accepted';
    EXCEPTION WHEN unique_violation THEN
        RAISE NOTICE 'PASS: one loan per sale';
    END;
    BEGIN
        INSERT INTO credit(deals_id,amount_of_credit,percentage_of_credit,term_months)
        VALUES (1,999999,5,12);
        RAISE EXCEPTION 'FAIL: excessive loan accepted';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE 'PASS: loan cannot exceed sale price';
    END;
    BEGIN
        UPDATE deals SET price=1 WHERE transaction_id=2;
        RAISE EXCEPTION 'FAIL: sale price below its loan accepted';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE 'PASS: sale-price changes preserve loan integrity';
    END;
    BEGIN
        UPDATE credit SET term_months=0 WHERE deals_id=2;
        RAISE EXCEPTION 'FAIL: invalid loan duration accepted';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE 'PASS: invalid loan duration rejected';
    END;

    SELECT * INTO slot FROM testdrive WHERE status='completed' ORDER BY id LIMIT 1;
    BEGIN
        INSERT INTO testdrive(application_id,client_id,car_id,salone_address,testdrive_date,status)
        VALUES (99991,1,slot.car_id,slot.salone_address,slot.testdrive_date,'scheduled');
        RAISE EXCEPTION 'FAIL: double booking accepted';
    EXCEPTION WHEN unique_violation THEN
        RAISE NOTICE 'PASS: duplicate active test-drive slot rejected';
    END;
    UPDATE testdrive SET status='cancelled' WHERE id=slot.id;
    INSERT INTO testdrive(application_id,client_id,car_id,salone_address,testdrive_date,status)
    VALUES (99991,1,slot.car_id,slot.salone_address,slot.testdrive_date,'scheduled');
    IF NOT EXISTS (SELECT 1 FROM testdrive WHERE application_id=99991) THEN
        RAISE EXCEPTION 'FAIL: rebooking failed';
    END IF;
    RAISE NOTICE 'PASS: cancelled slot can be rebooked';

    SELECT count(*) INTO before_count FROM deals;
    BEGIN
        PERFORM register_sale(1,1,1,1,DATE '2025-01-01',50000,true,60000,5,12);
        RAISE EXCEPTION 'FAIL: invalid financed deal accepted';
    EXCEPTION WHEN check_violation THEN
        IF (SELECT count(*) FROM deals) <> before_count THEN
            RAISE EXCEPTION 'FAIL: sale remained after credit failure';
        END IF;
        RAISE NOTICE 'PASS: invalid loan rolls back entire sale';
    END;
    BEGIN
        PERFORM register_sale(1,1,1,1,DATE '2025-01-01',50000,true,40000,NULL,12);
        RAISE EXCEPTION 'FAIL: incomplete financing accepted';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE 'PASS: incomplete financing rejected';
    END;
    sale_id := register_sale(1,1,1,1,DATE '2025-01-01',50000,true,40000,5,12);
    IF sale_id <= 96 OR NOT EXISTS (
        SELECT 1 FROM v_deal_details WHERE transaction_id=sale_id AND has_credit AND amount_of_credit=40000
    ) THEN RAISE EXCEPTION 'FAIL: valid sale and credit not registered'; END IF;
    DELETE FROM deals WHERE transaction_id=sale_id;
    IF EXISTS (SELECT 1 FROM credit WHERE deals_id=sale_id) THEN
        RAISE EXCEPTION 'FAIL: orphan credit after deletion';
    END IF;
    RAISE NOTICE 'PASS: financed sale created and credit cascades on delete';

    sale_id := register_sale(1,1,1,1,DATE '2025-01-01',50000);
    IF NOT EXISTS (SELECT 1 FROM v_deal_details WHERE transaction_id=sale_id AND NOT has_credit) THEN
        RAISE EXCEPTION 'FAIL: valid cash sale not registered';
    END IF;
    RAISE NOTICE 'PASS: cash sale created';
    RAISE NOTICE 'ALL INTEGRITY TESTS PASSED';
END;
$$;

ROLLBACK;
