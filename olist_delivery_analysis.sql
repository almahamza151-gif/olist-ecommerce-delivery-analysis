/*
===============================================================================
OLIST BRAZILIAN E-COMMERCE — DELIVERY PERFORMANCE ANALYSIS
Database: PostgreSQL
Source table: orders

IMPORTANT DEFINITIONS
- A completed delivery for delivery-date comparisons has BOTH
  order_delivered_customer_date and order_estimated_delivery_date present.
  This matches the Python analysis using date_condition.
- days_late is calculated as the difference between calendar dates:
  delivered_date::date - estimated_date::date.
  Negative = early; zero = on time; positive = late.
- Actual delivery duration is different: it is measured from purchase to
  customer delivery and retains fractional days using elapsed seconds.

Run the statements in order. The final section creates a reusable view.
===============================================================================
*/


-- =============================================================================
-- 1. DATABASE EXPLORATION
-- =============================================================================

-- 1.1 Inspect the columns and data types in the orders table.
SELECT
    column_name,
    data_type
FROM information_schema.columns
WHERE table_name = 'orders'
  AND table_schema = ANY (current_schemas(FALSE))
ORDER BY ordinal_position;

-- 1.2 Count all order records.
SELECT
    COUNT(*) AS total_orders
FROM orders;



-- 1.3 Check the purchase-date range.
SELECT
    MIN(order_purchase_timestamp) AS earliest_purchase,
    MAX(order_purchase_timestamp) AS latest_purchase
FROM orders;



-- 1.4 Examine the distribution of order statuses.
WITH status_counts AS (
    SELECT
        order_status,
        COUNT(*) AS number_of_orders
    FROM orders
    GROUP BY order_status
)
SELECT
    order_status,
    number_of_orders,
    ROUND(
        number_of_orders::numeric
        / NULLIF(SUM(number_of_orders) OVER (), 0) * 100,
        2
    ) AS percentage_of_orders
FROM status_counts
ORDER BY number_of_orders DESC;



-- =============================================================================
-- 2. DATA QUALITY ASSESSMENT
-- =============================================================================

-- 2.1 Count missing values in the main date columns.
SELECT
    COUNT(*) AS total_orders,
    COUNT(*) FILTER (
        WHERE order_purchase_timestamp IS NULL
    ) AS missing_purchase_dates,
    COUNT(*) FILTER (
        WHERE order_estimated_delivery_date IS NULL
    ) AS missing_estimated_delivery_dates,
    COUNT(*) FILTER (
        WHERE order_delivered_customer_date IS NULL
    ) AS missing_actual_delivery_dates,
    COUNT(*) FILTER (
        WHERE order_estimated_delivery_date IS NOT NULL
          AND order_delivered_customer_date IS NOT NULL
    ) AS orders_with_both_delivery_dates
FROM orders;


-- 2.2 Identify repeated order IDs, if any.
-- The result lists IDs that occur more than once.
SELECT
    order_id,
    COUNT(*) AS number_of_records
FROM orders
GROUP BY order_id
HAVING COUNT(*) > 1
ORDER BY number_of_records DESC, order_id;

-- 2.3 Check inconsistencies between order_status and the actual delivery date.
WITH status_date_inconsistencies AS (
    SELECT
        order_id,
        order_status,
        order_delivered_customer_date,
        CASE
            WHEN order_status = 'delivered'
             AND order_delivered_customer_date IS NULL
                THEN 'delivered_without_delivery_date'
            WHEN order_status IS DISTINCT FROM 'delivered'
             AND order_delivered_customer_date IS NOT NULL
                THEN 'not_delivered_status_but_has_delivery_date'
        END AS inconsistency_type
    FROM orders
    WHERE (order_status = 'delivered'
           AND order_delivered_customer_date IS NULL)
       OR (order_status IS DISTINCT FROM 'delivered'
           AND order_delivered_customer_date IS NOT NULL)
)
SELECT
    inconsistency_type,
    COUNT(*) AS number_of_records
FROM status_date_inconsistencies
GROUP BY inconsistency_type
ORDER BY inconsistency_type;



-- =============================================================================
-- 3. OVERALL DELIVERY OUTCOMES
-- =============================================================================

-- 3.1 Classify all orders using calendar-day comparisons.
-- Orders without both delivery dates are kept in a separate category.
WITH delivery_outcomes AS (
    SELECT
        CASE
            WHEN order_delivered_customer_date IS NULL
              OR order_estimated_delivery_date IS NULL
                THEN 'incomplete_delivery_dates'
            WHEN order_delivered_customer_date::date
                 < order_estimated_delivery_date::date
                THEN 'early_delivery'
            WHEN order_delivered_customer_date::date
                 = order_estimated_delivery_date::date
                THEN 'on_time_delivery'
            ELSE 'late_delivery'
        END AS delivery_outcome
    FROM orders
), outcome_counts AS (
    SELECT
        delivery_outcome,
        COUNT(*) AS number_of_orders
    FROM delivery_outcomes
    GROUP BY delivery_outcome
)
SELECT
    delivery_outcome,
    number_of_orders,
    ROUND(
        number_of_orders::numeric
        / NULLIF(SUM(number_of_orders) OVER (), 0) * 100,
        2
    ) AS percentage_of_all_orders
FROM outcome_counts
ORDER BY number_of_orders DESC;

-- 3.2 Calculate the early, on-time and late counts among orders with both
-- actual and estimated delivery dates. This denominator matches Python.
WITH completed_deliveries AS (
    SELECT
        order_id,
        order_delivered_customer_date::date
            - order_estimated_delivery_date::date AS days_late
    FROM orders
    WHERE order_delivered_customer_date IS NOT NULL
      AND order_estimated_delivery_date IS NOT NULL
)
SELECT
    COUNT(*) AS completed_orders,
    COUNT(*) FILTER (WHERE days_late < 0) AS early_orders,
    COUNT(*) FILTER (WHERE days_late = 0) AS on_time_orders,
    COUNT(*) FILTER (WHERE days_late > 0) AS late_orders,
    ROUND(
        (COUNT(*) FILTER (WHERE days_late > 0))::numeric
        / NULLIF(COUNT(*), 0) * 100,
        2
    ) AS late_delivery_percentage
FROM completed_deliveries;

-- 3.3 Summarize actual delivery duration.
-- Unlike days_late, this metric retains fractional days.
SELECT
    COUNT(*) AS orders_with_purchase_and_delivery_dates,
    ROUND(
        AVG(
            EXTRACT(
                EPOCH FROM (
                    order_delivered_customer_date
                    - order_purchase_timestamp
                )
            ) / 86400.0
        )::numeric,
        2
    ) AS average_delivery_duration_days,
    ROUND(
        MIN(
            EXTRACT(
                EPOCH FROM (
                    order_delivered_customer_date
                    - order_purchase_timestamp
                )
            ) / 86400.0
        )::numeric,
        2
    ) AS minimum_delivery_duration_days,
    ROUND(
        MAX(
            EXTRACT(
                EPOCH FROM (
                    order_delivered_customer_date
                    - order_purchase_timestamp
                )
            ) / 86400.0
        )::numeric,
        2
    ) AS maximum_delivery_duration_days
FROM orders
WHERE order_purchase_timestamp IS NOT NULL
  AND order_delivered_customer_date IS NOT NULL;


-- =============================================================================
-- 4. LATE DELIVERY AND SEVERE DELAY ANALYSIS
-- =============================================================================

-- 4.1 Summarize delays among late deliveries only.
WITH completed_deliveries AS (
    SELECT
        order_id,
        order_delivered_customer_date::date
            - order_estimated_delivery_date::date AS days_late
    FROM orders
    WHERE order_delivered_customer_date IS NOT NULL
      AND order_estimated_delivery_date IS NOT NULL
)
SELECT
    COUNT(*) AS late_orders,
    ROUND(AVG(days_late)::numeric, 2) AS average_days_late,
    MIN(days_late) AS minimum_days_late,
    MAX(days_late) AS maximum_days_late
FROM completed_deliveries
WHERE days_late > 0;

-- 4.2 Compare average and median days early versus late.
WITH completed_deliveries AS (
    SELECT
        order_delivered_customer_date::date
            - order_estimated_delivery_date::date AS days_late
    FROM orders
    WHERE order_delivered_customer_date IS NOT NULL
      AND order_estimated_delivery_date IS NOT NULL
)
SELECT
    ROUND(
        (AVG(ABS(days_late)) FILTER (WHERE days_late < 0))::numeric,
        2
    ) AS average_days_early,
    ROUND(
        (AVG(days_late) FILTER (WHERE days_late > 0))::numeric,
        2
    ) AS average_days_late,
    ROUND(
        (PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY ABS(days_late))
            FILTER (WHERE days_late < 0))::numeric,
        2
    ) AS median_days_early,
    ROUND(
        (PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY days_late)
            FILTER (WHERE days_late > 0))::numeric,
        2
    ) AS median_days_late
FROM completed_deliveries;

-- 4.3 Retrieve the 10 orders with the longest late-delivery delays.
WITH completed_deliveries AS (
    SELECT
        order_id,
        order_estimated_delivery_date,
        order_delivered_customer_date,
        order_delivered_customer_date::date
            - order_estimated_delivery_date::date AS days_late
    FROM orders
    WHERE order_delivered_customer_date IS NOT NULL
      AND order_estimated_delivery_date IS NOT NULL
)
SELECT
    order_id,
    order_estimated_delivery_date,
    order_delivered_customer_date,
    days_late
FROM completed_deliveries
WHERE days_late > 0
ORDER BY days_late DESC
LIMIT 10;

-- 4.4 Count delays exceeding 10, 20 and 30 days.
-- Percentages use all late deliveries as the denominator.
WITH completed_deliveries AS (
    SELECT
        order_delivered_customer_date::date
            - order_estimated_delivery_date::date AS days_late
    FROM orders
    WHERE order_delivered_customer_date IS NOT NULL
      AND order_estimated_delivery_date IS NOT NULL
)
SELECT
    COUNT(*) FILTER (WHERE days_late > 0) AS all_late_orders,
    COUNT(*) FILTER (WHERE days_late > 10) AS late_more_than_10_days,
    COUNT(*) FILTER (WHERE days_late > 20) AS late_more_than_20_days,
    COUNT(*) FILTER (WHERE days_late > 30) AS late_more_than_30_days,
    ROUND(
        (COUNT(*) FILTER (WHERE days_late > 10))::numeric
        / NULLIF(COUNT(*) FILTER (WHERE days_late > 0), 0) * 100,
        2
    ) AS percentage_late_over_10_days,
    ROUND(
        (COUNT(*) FILTER (WHERE days_late > 20))::numeric
        / NULLIF(COUNT(*) FILTER (WHERE days_late > 0), 0) * 100,
        2
    ) AS percentage_late_over_20_days,
    ROUND(
        (COUNT(*) FILTER (WHERE days_late > 30))::numeric
        / NULLIF(COUNT(*) FILTER (WHERE days_late > 0), 0) * 100,
        2
    ) AS percentage_late_over_30_days
FROM completed_deliveries;

-- 4.5 Count severe delays (>30 days) by delivery year.
SELECT
    EXTRACT(YEAR FROM order_delivered_customer_date)::int AS delivery_year,
    COUNT(*) AS severely_delayed_orders
FROM orders
WHERE order_delivered_customer_date IS NOT NULL
  AND order_estimated_delivery_date IS NOT NULL
  AND order_delivered_customer_date::date
      - order_estimated_delivery_date::date > 30
GROUP BY 1
ORDER BY 1;

-- 4.6 Examine severe delays (>30 days) that crossed calendar years.
SELECT
    EXTRACT(YEAR FROM order_purchase_timestamp)::int AS purchase_year,
    EXTRACT(YEAR FROM order_delivered_customer_date)::int AS delivery_year,
    COUNT(*) AS cross_year_severely_delayed_orders
FROM orders
WHERE order_purchase_timestamp IS NOT NULL
  AND order_delivered_customer_date IS NOT NULL
  AND order_estimated_delivery_date IS NOT NULL
  AND order_delivered_customer_date::date
      - order_estimated_delivery_date::date > 30
  AND EXTRACT(YEAR FROM order_purchase_timestamp)
      <> EXTRACT(YEAR FROM order_delivered_customer_date)
GROUP BY 1, 2
ORDER BY 1, 2;

-- 4.7 Investigate extreme delays exceeding 100 days by purchase year.
SELECT
    EXTRACT(YEAR FROM order_purchase_timestamp)::int AS purchase_year,
    COUNT(*) AS extreme_delay_orders
FROM orders
WHERE order_purchase_timestamp IS NOT NULL
  AND order_delivered_customer_date IS NOT NULL
  AND order_estimated_delivery_date IS NOT NULL
  AND order_delivered_customer_date::date
      - order_estimated_delivery_date::date > 100
GROUP BY 1
ORDER BY 1;

-- 4.8 Summarize actual delivery duration for orders delayed by over 100 days.
WITH extreme_delays AS (
    SELECT
        order_id,
        EXTRACT(
            EPOCH FROM (
                order_delivered_customer_date
                - order_purchase_timestamp
            )
        ) / 86400.0 AS delivery_duration_days
    FROM orders
    WHERE order_purchase_timestamp IS NOT NULL
      AND order_delivered_customer_date IS NOT NULL
      AND order_estimated_delivery_date IS NOT NULL
      AND order_delivered_customer_date::date
          - order_estimated_delivery_date::date > 100
)
SELECT
    COUNT(*) AS extreme_delay_orders,
    ROUND(MIN(delivery_duration_days)::numeric, 2) AS minimum_delivery_duration_days,
    ROUND(MAX(delivery_duration_days)::numeric, 2) AS maximum_delivery_duration_days,
    ROUND(AVG(delivery_duration_days)::numeric, 2) AS average_delivery_duration_days,
    ROUND(
        PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY delivery_duration_days)::numeric,
        2
    ) AS median_delivery_duration_days
FROM extreme_delays;


-- =============================================================================
-- 5. MONTHLY DELIVERY PERFORMANCE ANALYSIS
-- =============================================================================

-- 5.1 Monthly late-delivery and severe-delay performance by purchase month.
-- Rates use completed orders (both delivery dates present) as denominator.
-- The query also demonstrates cumulative totals and window ranking.
WITH monthly_counts AS (
    SELECT
        EXTRACT(YEAR FROM order_purchase_timestamp)::int AS purchase_year,
        EXTRACT(MONTH FROM order_purchase_timestamp)::int AS purchase_month,
        COUNT(*) FILTER (
            WHERE order_delivered_customer_date IS NOT NULL
              AND order_estimated_delivery_date IS NOT NULL
        ) AS completed_orders,
        COUNT(*) FILTER (
            WHERE order_delivered_customer_date IS NOT NULL
              AND order_estimated_delivery_date IS NOT NULL
              AND order_delivered_customer_date::date
                  > order_estimated_delivery_date::date
        ) AS late_orders,
        COUNT(*) FILTER (
            WHERE order_delivered_customer_date IS NOT NULL
              AND order_estimated_delivery_date IS NOT NULL
              AND order_delivered_customer_date::date
                  - order_estimated_delivery_date::date > 30
        ) AS severely_delayed_orders,
        ROUND(
            AVG(
                (order_delivered_customer_date::date
                 - order_estimated_delivery_date::date)::numeric
            ) FILTER (
                WHERE order_delivered_customer_date IS NOT NULL
                  AND order_estimated_delivery_date IS NOT NULL
                  AND order_delivered_customer_date::date
                      > order_estimated_delivery_date::date
            ),
            2
        ) AS average_delay_days
    FROM orders
    WHERE order_purchase_timestamp IS NOT NULL
    GROUP BY 1, 2
), monthly_rates AS (
    SELECT
        *,
        ROUND(
            late_orders::numeric / NULLIF(completed_orders, 0) * 100,
            2
        ) AS late_delivery_percentage,
        ROUND(
            severely_delayed_orders::numeric
            / NULLIF(completed_orders, 0) * 100,
            2
        ) AS severe_delay_rate_percentage
    FROM monthly_counts
)
SELECT
    purchase_year,
    purchase_month,
    completed_orders,
    late_orders,
    late_delivery_percentage,
    severely_delayed_orders,
    severe_delay_rate_percentage,
    average_delay_days,
    SUM(completed_orders) OVER (
        PARTITION BY purchase_year
        ORDER BY purchase_month
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS cumulative_completed_orders,
    RANK() OVER (
        PARTITION BY purchase_year
        ORDER BY late_delivery_percentage DESC NULLS LAST
    ) AS late_delivery_rate_rank
FROM monthly_rates
WHERE purchase_year IN (2017, 2018)
ORDER BY purchase_year, purchase_month;

-- 5.2 Severe-delay rate by DELIVERY month for orders delivered in 2018.
-- Includes orders purchased in either 2017 or 2018 if delivered in 2018.
WITH completed_deliveries_2018 AS (
    SELECT
        EXTRACT(MONTH FROM order_delivered_customer_date)::int AS delivery_month,
        order_delivered_customer_date::date
            - order_estimated_delivery_date::date AS days_late
    FROM orders
    WHERE order_delivered_customer_date IS NOT NULL
      AND order_estimated_delivery_date IS NOT NULL
      AND EXTRACT(YEAR FROM order_delivered_customer_date) = 2018
)
SELECT
    delivery_month,
    COUNT(*) AS completed_deliveries,
    COUNT(*) FILTER (WHERE days_late > 30) AS severely_delayed_orders,
    ROUND(
        (COUNT(*) FILTER (WHERE days_late > 30))::numeric
        / NULLIF(COUNT(*), 0) * 100,
        2
    ) AS severe_delay_rate_percentage
FROM completed_deliveries_2018
GROUP BY delivery_month
ORDER BY delivery_month;

-- 5.3 Late-delivery and severe-delay rates by PURCHASE month in 2018.
-- This is designed to match the Python purchase-month summary.
WITH completed_purchases_2018 AS (
    SELECT
        EXTRACT(MONTH FROM order_purchase_timestamp)::int AS purchase_month,
        order_delivered_customer_date::date
            - order_estimated_delivery_date::date AS days_late
    FROM orders
    WHERE order_purchase_timestamp IS NOT NULL
      AND order_delivered_customer_date IS NOT NULL
      AND order_estimated_delivery_date IS NOT NULL
      AND EXTRACT(YEAR FROM order_purchase_timestamp) = 2018
)
SELECT
    purchase_month,
    COUNT(*) AS completed_orders,
    COUNT(*) FILTER (WHERE days_late > 0) AS late_orders,
    COUNT(*) FILTER (WHERE days_late > 30) AS severely_delayed_orders,
    ROUND(
        (COUNT(*) FILTER (WHERE days_late > 0))::numeric
        / NULLIF(COUNT(*), 0) * 100,
        2
    ) AS late_delivery_rate_percentage,
    ROUND(
        (COUNT(*) FILTER (WHERE days_late > 30))::numeric
        / NULLIF(COUNT(*), 0) * 100,
        2
    ) AS severe_delay_rate_percentage
FROM completed_purchases_2018
GROUP BY purchase_month
ORDER BY purchase_month;


-- =============================================================================
-- 6. REUSABLE MONTHLY DELIVERY PERFORMANCE VIEW
-- =============================================================================

-- The view summarizes all purchase months in the dataset.
-- Completed-order rates use the same two-date requirement as the Python work.
CREATE OR REPLACE VIEW monthly_delivery_performance AS
WITH order_level AS (
    SELECT
        EXTRACT(YEAR FROM order_purchase_timestamp)::int AS purchase_year,
        EXTRACT(MONTH FROM order_purchase_timestamp)::int AS purchase_month,
        (
            order_delivered_customer_date IS NOT NULL
            AND order_estimated_delivery_date IS NOT NULL
        ) AS has_complete_delivery_dates,
        CASE
            WHEN order_delivered_customer_date IS NOT NULL
             AND order_estimated_delivery_date IS NOT NULL
                THEN order_delivered_customer_date::date
                     - order_estimated_delivery_date::date
        END AS days_late,
        CASE
            WHEN order_purchase_timestamp IS NOT NULL
             AND order_delivered_customer_date IS NOT NULL
                THEN EXTRACT(
                    EPOCH FROM (
                        order_delivered_customer_date
                        - order_purchase_timestamp
                    )
                ) / 86400.0
        END AS delivery_duration_days
    FROM orders
    WHERE order_purchase_timestamp IS NOT NULL
), monthly AS (
    SELECT
        purchase_year,
        purchase_month,
        COUNT(*) AS total_orders,
        COUNT(*) FILTER (
            WHERE has_complete_delivery_dates
        ) AS completed_orders,
        COUNT(*) FILTER (
            WHERE has_complete_delivery_dates AND days_late < 0
        ) AS early_orders,
        COUNT(*) FILTER (
            WHERE has_complete_delivery_dates AND days_late = 0
        ) AS on_time_orders,
        COUNT(*) FILTER (
            WHERE has_complete_delivery_dates AND days_late > 0
        ) AS late_orders,
        COUNT(*) FILTER (
            WHERE NOT has_complete_delivery_dates
        ) AS orders_without_complete_delivery_dates,
        COUNT(*) FILTER (
            WHERE has_complete_delivery_dates AND days_late > 30
        ) AS severely_delayed_orders_over_30_days,
        ROUND(AVG(delivery_duration_days)::numeric, 2)
            AS average_delivery_duration_days,
        ROUND(
            AVG(days_late::numeric) FILTER (WHERE days_late > 0),
            2
        ) AS average_delay_days_among_late_orders
    FROM order_level
    GROUP BY purchase_year, purchase_month
)
SELECT
    *,
    ROUND(
        early_orders::numeric / NULLIF(completed_orders, 0) * 100,
        2
    ) AS early_delivery_percentage,
    ROUND(
        on_time_orders::numeric / NULLIF(completed_orders, 0) * 100,
        2
    ) AS on_time_delivery_percentage,
    ROUND(
        late_orders::numeric / NULLIF(completed_orders, 0) * 100,
        2
    ) AS late_delivery_percentage,
    ROUND(
        severely_delayed_orders_over_30_days::numeric
        / NULLIF(completed_orders, 0) * 100,
        2
    ) AS severe_delay_rate_percentage
FROM monthly;

-- 6.1 Validate the view against the 2018 Python purchase-month summary.
SELECT
    purchase_year,
    purchase_month,
    completed_orders,
    late_orders,
    late_delivery_percentage,
    severely_delayed_orders_over_30_days,
    severe_delay_rate_percentage
FROM monthly_delivery_performance
WHERE purchase_year = 2018
ORDER BY purchase_month;

-- End of script.
DROP VIEW IF EXISTS monthly_delivery_performance;
