USE project;
SHOW TABLES;
DESCRIBE orders_clean;
DESCRIBE order_items_clean;
DESCRIBE product_catalog_clean;
describe customer_master_clean;


SELECT 'orders_clean' t, COUNT(*) n FROM orders_clean
UNION ALL SELECT 'order_items_clean', COUNT(*) FROM order_items_clean
UNION ALL SELECT 'customer_master_clean', COUNT(*) FROM customer_master_clean
UNION ALL SELECT 'product_catalog_clean', COUNT(*) FROM product_catalog_clean;

SELECT YEAR(order_date) AS yr,
       COUNT(DISTINCT customer_id) AS customers,
       COUNT(*) AS order_rows
FROM orders_clean
GROUP BY YEAR(order_date)
ORDER BY yr;


 #Status columns me kaun si values hain (flags set karne ke liye zaroori)
SELECT order_status,    COUNT(*) AS cnt FROM orders_clean GROUP BY order_status    ORDER BY cnt DESC;
SELECT delivery_status, COUNT(*) AS cnt FROM orders_clean GROUP BY delivery_status ORDER BY cnt DESC;
SELECT sales_channel,   COUNT(*) AS cnt FROM orders_clean GROUP BY sales_channel   ORDER BY cnt DESC;


-- Net Sales, YTD, LY, YoY %, MoM %, Rolling 3M, Profit, Profit LY
WITH m AS (
  SELECT YEAR(order_date) yr, MONTH(order_date) mn,
         SUM(net_sales) ns, SUM(profit) pf
  FROM orders_clean GROUP BY 1,2),
c AS (
  SELECT yr, mn, ns, pf,
         SUM(ns) OVER (PARTITION BY yr ORDER BY mn) ytd,
         LAG(ns) OVER (ORDER BY yr, mn) prev_ns,
         SUM(ns) OVER (ORDER BY yr, mn ROWS BETWEEN 2 PRECEDING AND CURRENT ROW) roll3_sum,
         AVG(ns) OVER (ORDER BY yr, mn ROWS BETWEEN 2 PRECEDING AND CURRENT ROW) roll3_avg
  FROM m)
SELECT c.yr, c.mn, ROUND(c.ns,2) net_sales, ROUND(c.ytd,2) net_sales_ytd,
       ROUND(l.ns,2) net_sales_ly,
       ROUND((c.ns-l.ns)/NULLIF(l.ns,0)*100,2) yoy_pct,
       ROUND((c.ns-c.prev_ns)/NULLIF(c.prev_ns,0)*100,2) mom_pct,
       ROUND(c.roll3_sum,2) rolling_3m_sum, ROUND(c.roll3_avg,2) rolling_3m_avg,
       ROUND(c.pf,2) total_profit, ROUND(l.pf,2) profit_ly
FROM c LEFT JOIN m l ON l.yr=c.yr-1 AND l.mn=c.mn
WHERE (@year IS NULL OR c.yr=@year) AND (@month IS NULL OR c.mn=@month)
ORDER BY c.yr, c.mn;



-- KPI cards
SELECT ROUND(SUM(is_returned)/COUNT(*)*100,2)  return_rate_pct,
       ROUND(SUM(is_cancelled)/COUNT(*)*100,2) cancellation_rate_pct,
       ROUND(SUM(is_on_time)/COUNT(*)*100,2)   on_time_pct_all_orders,
       ROUND(SUM(is_on_time)/NULLIF(SUM(is_on_time+is_delayed),0)*100,2) on_time_pct_delivered_only,
       ROUND(AVG(customer_rating),2) avg_customer_rating
FROM orders_clean
WHERE (@status IS NULL OR order_status=@status)
  AND (@country IS NULL OR customer_country=@country)
  AND (@month IS NULL OR MONTH(order_date)=@month);

-- Order status donut
SELECT order_status, COUNT(DISTINCT order_id) total_orders
FROM orders_clean
WHERE (@country IS NULL OR customer_country=@country)
  AND (@month IS NULL OR MONTH(order_date)=@month)
GROUP BY order_status ORDER BY total_orders DESC;

-- Delayed Delivery % by country
SELECT customer_country,
       ROUND(SUM(is_delayed)/COUNT(*)*100,2) delayed_pct_all_orders,
       ROUND(SUM(is_delayed)/NULLIF(SUM(is_on_time+is_delayed),0)*100,2) delayed_pct_delivered_only
FROM orders_clean
WHERE (@status IS NULL OR order_status=@status)
  AND (@month IS NULL OR MONTH(order_date)=@month)
GROUP BY customer_country ORDER BY delayed_pct_all_orders DESC;

-- Month x Delivery status
SELECT YEAR(order_date) yr, MONTH(order_date) mn, delivery_status,
       COUNT(DISTINCT order_id) total_orders
FROM orders_clean
WHERE (@status IS NULL OR order_status=@status)
  AND (@country IS NULL OR customer_country=@country)
GROUP BY 1,2,3 ORDER BY 1,2,3;


SELECT
    CASE WHEN GROUPING(yr) = 1 THEN 'GRAND TOTAL' ELSE CAST(yr AS CHAR) END AS year,
    COUNT(DISTINCT order_id)                                        AS total_orders,
    ROUND(SUM(net_sales), 2)                                        AS net_sales,
    ROUND(SUM(CASE WHEN is_completed = 1 THEN net_sales END), 2)    AS completed_net_sales,
    ROUND(SUM(profit), 2)                                           AS total_profit,
    ROUND(SUM(profit) / NULLIF(SUM(net_sales), 0) * 100, 2)         AS profit_margin_pct,
    ROUND(SUM(net_sales) / NULLIF(COUNT(DISTINCT order_id), 0), 2)  AS avg_order_value,
    ROUND(SUM(is_returned)  / COUNT(*) * 100, 2)                    AS return_rate_pct,
    ROUND(SUM(is_cancelled) / COUNT(*) * 100, 2)                    AS cancellation_rate_pct,
    ROUND(SUM(is_on_time)   / COUNT(*) * 100, 2)                    AS on_time_delivery_pct,
    ROUND(SUM(is_delayed)   / COUNT(*) * 100, 2)                    AS delayed_delivery_pct,
    ROUND(AVG(customer_rating), 2)                                  AS avg_customer_rating
FROM (
    SELECT YEAR(order_date) AS yr,
           order_id, net_sales, profit, customer_rating,
           (order_status    = 'Completed') AS is_completed,
           (order_status    = 'Returned')  AS is_returned,
           (order_status    = 'Cancelled') AS is_cancelled,
           (delivery_status = 'On Time')   AS is_on_time,
           (delivery_status = 'Delayed')   AS is_delayed
    FROM orders_clean
) t
GROUP BY yr WITH ROLLUP
ORDER BY GROUPING(yr), yr;


SELECT
  (SELECT SUM(net_sales) FROM orders_clean)       AS orders_net_sales,
  (SELECT SUM(net_sales) FROM order_items_clean)  AS items_net_sales,
  (SELECT SUM(profit)    FROM orders_clean)       AS orders_profit,
  (SELECT SUM(profit)    FROM order_items_clean)  AS items_profit;
  
  
  SELECT YEAR(order_date) AS yr,
  ROUND(100 * SUM(delivery_status IN ('On Time','Early'))
        / SUM(delivery_status IN ('On Time','Early','Delayed')), 2) AS on_time_pct,
  ROUND(100 * SUM(delivery_status = 'Delayed')
        / SUM(delivery_status IN ('On Time','Early','Delayed')), 2) AS delayed_pct
FROM orders_clean
GROUP BY yr WITH ROLLUP;

SELECT delivery_status, COUNT(*) AS n
FROM orders_clean
GROUP BY delivery_status
ORDER BY n DESC;


SELECT
  CASE WHEN GROUPING(yr)=1 THEN 'GRAND TOTAL' ELSE CAST(yr AS CHAR) END AS year,
  COUNT(DISTINCT order_id)                          AS total_orders,
  ROUND(SUM(net_sales),2)                           AS net_sales,
  ROUND(SUM(profit),2)                              AS total_profit,
  ROUND(100*SUM(profit)/SUM(net_sales),2)           AS profit_margin_pct,
  ROUND(SUM(discount_amount),2)                     AS total_discount,
  SUM(quantity)                                     AS units_sold,
  SUM(order_status='Returned')                      AS returned_orders,
  SUM(order_status='Pending')                       AS pending_orders,  -- CHANGE: status ka asli naam
  ROUND(100*SUM(order_status='Returned')/COUNT(*),2) AS return_rate_pct
FROM (SELECT YEAR(order_date) AS yr, orders_clean.* FROM orders_clean) t
GROUP BY yr WITH ROLLUP
ORDER BY GROUPING(yr), yr;


WITH y AS (
  SELECT YEAR(order_date) yr, SUM(profit) p FROM orders_clean GROUP BY YEAR(order_date)
)
SELECT cur.yr, ROUND(cur.p,2) AS total_profit, ROUND(prev.p,2) AS profit_ly,
       ROUND(100*(cur.p-prev.p)/prev.p,2) AS profit_yoy_pct
FROM y cur LEFT JOIN y prev ON prev.yr = cur.yr - 1
ORDER BY cur.yr;

WITH m AS (
  SELECT YEAR(order_date) yr, MONTH(order_date) mn, SUM(net_sales) s
  FROM orders_clean GROUP BY YEAR(order_date), MONTH(order_date)
)
SELECT yr, mn, ROUND(s,2) AS month_sales,
       ROUND(SUM(s) OVER (PARTITION BY yr ORDER BY mn),2) AS net_sales_ytd
FROM m ORDER BY yr, mn;


-- Total Customers (Master)
SELECT COUNT(DISTINCT customer_id) AS total_customers_master FROM customer_master_clean;

-- Year wise active, repeat customers aur orders per customer
SELECT yr,
       COUNT(*)                              AS active_customers,
       SUM(orders >= 2)                      AS repeat_customers,
       ROUND(100*SUM(orders >= 2)/COUNT(*),2) AS repeat_customer_rate_pct,
       ROUND(SUM(orders)/COUNT(*),2)         AS orders_per_customer
FROM (SELECT YEAR(order_date) yr, customer_id, COUNT(DISTINCT order_id) AS orders
      FROM orders_clean GROUP BY YEAR(order_date), customer_id) t
GROUP BY yr ORDER BY yr;

-- Pure data ka (saal ki shart ke bina) repeat customers
SELECT COUNT(*) AS customers, SUM(orders>=2) AS repeat_customers,
       ROUND(100*SUM(orders>=2)/COUNT(*),2) AS repeat_rate_pct,
       ROUND(SUM(orders)/COUNT(*),2) AS orders_per_customer
FROM (SELECT customer_id, COUNT(DISTINCT order_id) orders FROM orders_clean GROUP BY customer_id) t;



SELECT first_year, COUNT(*) AS new_customers
FROM (SELECT customer_id, MIN(YEAR(order_date)) AS first_year
      FROM orders_clean GROUP BY customer_id) t
GROUP BY first_year ORDER BY first_year;

-- Channel wise
SELECT sales_channel, ROUND(SUM(net_sales),2) AS net_sales,
       ROUND(100*SUM(net_sales)/SUM(SUM(net_sales)) OVER (),2) AS sales_share_pct
FROM orders_clean GROUP BY sales_channel ORDER BY net_sales DESC;

-- Category wise
SELECT p.product_category, ROUND(SUM(oi.net_sales),2) AS item_net_sales,
       ROUND(100*SUM(oi.net_sales)/SUM(SUM(oi.net_sales)) OVER (),2) AS sales_share_pct
FROM order_items_clean oi JOIN product_catalog_clean p ON p.product_id = oi.product_id
GROUP BY p.product_category ORDER BY item_net_sales DESC;


SELECT product_id, ROUND(SUM(net_sales),2) AS item_net_sales,
       DENSE_RANK() OVER (ORDER BY SUM(net_sales) DESC) AS product_rank
FROM order_items_clean
GROUP BY product_id
ORDER BY product_rank
LIMIT 20;