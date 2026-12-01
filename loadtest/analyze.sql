-- Load test-ийн дараах шинжилгээ (DB: eduud_loadtest).
-- Ажиллуулах: psql -U eduud -d eduud_loadtest -f analyze.sql
\pset pager off
\pset null '-'

\echo '=== 1. Auction бүрийн санал: хүлээн авсан / татгалзсан ==='
SELECT left(r.auction_id, 8)                                   AS auction,
       count(*)                                                AS requests,
       count(*) FILTER (WHERE r.status = 'ACCEPTED')           AS accepted,
       count(*) FILTER (WHERE r.status = 'REJECTED')           AS rejected,
       (SELECT count(*) FROM bids b WHERE b.auction_id = r.auction_id) AS bids_rows
FROM bid_requests r
GROUP BY r.auction_id
ORDER BY requests DESC;

\echo '=== 1b. Татгалзлын шалтгаан ==='
SELECT status, coalesce(reason, '-') AS reason, count(*) FROM bid_requests GROUP BY 1, 2 ORDER BY 3 DESC;

\echo '=== 2. Эрэмбийн / бүрэн бүтэн байдлын шалгалт (violations нь 0 байх ёстой) ==='
WITH ord AS (
  -- created_at-аар эрэмбэлсэн өмнөх үнэ (ижил мс-д price-аар tie-break)
  SELECT auction_id, price,
         lag(price) OVER (PARTITION BY auction_id ORDER BY created_at, price) AS prev_price
  FROM bids
), koff AS (
  -- Kafka-н partition/offset-ийн дарааллаар (direct горимд offset NULL тул хоосон)
  SELECT auction_id, price,
         lag(price) OVER (PARTITION BY auction_id, kafka_partition ORDER BY kafka_offset) AS prev_price
  FROM bids WHERE kafka_offset IS NOT NULL
), recv AS (
  -- Kafka-н offset-ийн дарааллаар received_at нь буурсан тохиолдол (producer-н цагийн зөрүү; мэдээллийн)
  SELECT received_at,
         lag(received_at) OVER (PARTITION BY auction_id, kafka_partition ORDER BY kafka_offset) AS prev_recv
  FROM bids WHERE kafka_offset IS NOT NULL
)
SELECT
  (SELECT count(*) FROM bids)                                                       AS bids_total,
  (SELECT count(*) FROM bids) - (SELECT count(DISTINCT id) FROM bids)               AS dup_bid_id,
  (SELECT coalesce(sum(c - 1), 0) FROM (SELECT count(*) c FROM bids GROUP BY auction_id, price HAVING count(*) > 1) x)
                                                                                    AS dup_price_in_auction,
  (SELECT count(*) FROM ord WHERE prev_price IS NOT NULL AND price <= prev_price)   AS price_not_increasing_by_time,
  (SELECT count(*) FROM koff WHERE prev_price IS NOT NULL AND price <= prev_price)  AS price_not_increasing_by_offset,
  (SELECT count(*) FROM recv WHERE prev_recv IS NOT NULL AND received_at < prev_recv) AS received_at_out_of_offset_order,
  (SELECT count(*) FROM bids b WHERE NOT EXISTS (SELECT 1 FROM bid_requests r WHERE r.bid_id = b.id AND r.status = 'ACCEPTED'))
                                                                                    AS bids_without_accepted_request,
  (SELECT count(*) FROM bid_requests r WHERE r.status = 'ACCEPTED' AND NOT EXISTS (SELECT 1 FROM bids b WHERE b.id = r.bid_id))
                                                                                    AS accepted_request_without_bid,
  (SELECT count(*) FROM auctions a WHERE a.bid_count <> (SELECT count(*) FROM bids b WHERE b.auction_id = a.id)
                                       AND a.title LIKE 'Load test auction%')       AS auction_bid_count_mismatch,
  (SELECT count(*) FROM auctions a WHERE a.current_price <> coalesce((SELECT max(price) FROM bids b WHERE b.auction_id = a.id), a.current_price)
                                       AND a.title LIKE 'Load test auction%')       AS auction_price_mismatch,
  (SELECT count(*) FROM token_transactions WHERE type = 'bid') - (SELECT count(*) FROM bids) AS ledger_vs_bids_diff;

\echo '=== 2b. Үнийн алхам тасралтгүй эсэх (auction бүр: bids = (max-start)/increment) ==='
SELECT left(a.id, 8) AS auction, a.start_price, a.increment, count(b.id) AS bids, max(b.price) AS max_price,
       (max(b.price) - a.start_price) / a.increment - count(b.id) AS gap
FROM auctions a JOIN bids b ON b.auction_id = a.id
WHERE a.title LIKE 'Load test auction%'
GROUP BY a.id, a.start_price, a.increment ORDER BY bids DESC;

\echo '=== 3. End-to-end хоцролт (мс): bids.created_at - bids.received_at ==='
SELECT count(*) AS n,
       round((percentile_cont(0.50) WITHIN GROUP (ORDER BY ms))::numeric, 1) AS p50_ms,
       round((percentile_cont(0.95) WITHIN GROUP (ORDER BY ms))::numeric, 1) AS p95_ms,
       round((percentile_cont(0.99) WITHIN GROUP (ORDER BY ms))::numeric, 1) AS p99_ms,
       round(max(ms)::numeric, 1)                                            AS max_ms
FROM (SELECT extract(epoch FROM (created_at - received_at)) * 1000 AS ms FROM bids WHERE received_at IS NOT NULL) t;

\echo '=== 3b. Мөн bid_requests.processed_at - received_at (татгалзсан саналыг оруулсан) ==='
SELECT count(*) AS n,
       round((percentile_cont(0.50) WITHIN GROUP (ORDER BY ms))::numeric, 1) AS p50_ms,
       round((percentile_cont(0.95) WITHIN GROUP (ORDER BY ms))::numeric, 1) AS p95_ms,
       round((percentile_cont(0.99) WITHIN GROUP (ORDER BY ms))::numeric, 1) AS p99_ms,
       round(max(ms)::numeric, 1)                                            AS max_ms
FROM (SELECT extract(epoch FROM (processed_at - received_at)) * 1000 AS ms FROM bid_requests) t;

\echo '=== 4. DB-ийн цонхоор гарсан throughput ==='
SELECT (SELECT count(*) FROM bid_requests)                                        AS requests_in_db,
       (SELECT count(*) FROM bids)                                                AS bids_in_db,
       to_char(min(received_at), 'HH24:MI:SS.MS')                                 AS first_received,
       to_char(max(processed_at), 'HH24:MI:SS.MS')                                AS last_processed,
       round(extract(epoch FROM (max(processed_at) - min(received_at)))::numeric, 2) AS window_sec,
       round((count(*) / nullif(extract(epoch FROM (max(processed_at) - min(received_at))), 0))::numeric, 1) AS requests_per_sec,
       round((count(*) FILTER (WHERE status = 'ACCEPTED')
              / nullif(extract(epoch FROM (max(processed_at) - min(received_at))), 0))::numeric, 1) AS accepted_per_sec
FROM bid_requests;

\echo '=== 4b. Секунд тутмын боловсруулалт (processed_at, хамгийн их 10 секунд) ==='
SELECT to_char(date_trunc('second', processed_at), 'HH24:MI:SS') AS sec, count(*) AS processed
FROM bid_requests GROUP BY 1 ORDER BY 2 DESC LIMIT 10;
