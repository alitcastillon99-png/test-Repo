SET SERVEROUTPUT ON
DECLARE
  v_high_value_str  VARCHAR2(100);
  v_max_date        DATE;
  v_next_date       DATE;
  v_partition_name  VARCHAR2(30);
  v_sql             VARCHAR2(1000);
  v_input_max_date  DATE;
BEGIN
  -- Get the latest partition high_value
  SELECT TO_DATE(
           REGEXP_SUBSTR(
             EXTRACTVALUE(XMLTYPE(DBMS_XMLGEN.GETXML(
               'SELECT high_value FROM all_tab_partitions WHERE table_name = ''VAS_CHARGER_INPUT_LIST'' AND table_owner = ''DEV_USER'' AND partition_position = (SELECT MAX(partition_position) FROM all_tab_partitions WHERE table_name = ''VAS_CHARGER_INPUT_LIST'' AND table_owner = ''DEV_USER'')'
             )), '//text()'),
             '\d{4}-\d{2}-\d{2}'
           ),
           'YYYY-MM-DD'
         )
    INTO v_max_date
    FROM dual;

  -- Get the latest process_date from input list
  SELECT MAX(process_date)
    INTO v_input_max_date
    FROM REFUND_VOLTE_INPUT_LIST;

  DBMS_OUTPUT.PUT_LINE('v_max_date: ' || v_max_date);
  DBMS_OUTPUT.PUT_LINE('v_input_max_date: ' || v_input_max_date);

  IF v_max_date >= LAST_DAY(v_input_max_date) THEN
    DBMS_OUTPUT.PUT_LINE('Partition key for: ' || v_input_max_date || ' is already setup.');
  ELSE
    -- Calculate next month's first day
    v_next_date := TRUNC(ADD_MONTHS(v_max_date, 1), 'MM');
    v_partition_name := 'P_' || TO_CHAR(v_next_date, 'YYYYMM');

    -- Build and execute the ALTER TABLE statement
    v_sql := 'ALTER TABLE DEV_USER.VAS_CHARGER_INPUT_LIST ADD PARTITION ' || v_partition_name ||
             ' VALUES LESS THAN (TO_DATE(''' || TO_CHAR(ADD_MONTHS(v_next_date, 1), 'YYYY-MM-DD') || ''', ''YYYY-MM-DD''))';

    EXECUTE IMMEDIATE v_sql;

    DBMS_OUTPUT.PUT_LINE('Partition ' || v_partition_name || ' added successfully.');
  END IF;

EXCEPTION
  WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('Error: ' || SQLERRM);
END;
/