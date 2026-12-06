-- ============================================================================
-- 補償ケース42件の抽出クエリ（Lakehouse の SQL 分析エンドポイントで実行）
-- 03_seed_compensation_cases.sql の INSERT は、このクエリの実行結果を
-- 凍結したもの。数字を疑う場合は、まずこちらを再実行して突き合わせる。
-- 前提: app_events_unified / orders / inquiries が取り込み済みであること。
-- ============================================================================

-- 被害者 = Android × v5.4.0 系で error を記録した member_id_hash。
-- 復帰 = その後の購入（購入側の platform は問わない。統計ノートの
-- Kaplan-Meier と同じ定義）。customer_id は購入注文経由で判明した分だけ。
WITH error_users AS (
    SELECT
        member_id_hash,
        COUNT(*) AS error_count,
        MIN(event_ts_utc) AS first_error_at
    FROM app_events_unified
    WHERE event_name = 'error'
      AND platform = 'Android'
      AND schema_ver IN ('v4', 'v5')
      AND member_id_hash IS NOT NULL
    GROUP BY member_id_hash
),
recovered AS (
    SELECT DISTINCT e.member_id_hash
    FROM error_users e
    JOIN app_events_unified p
      ON p.member_id_hash = e.member_id_hash
     AND p.event_name = 'purchase'
     AND p.event_ts_utc >= e.first_error_at
     AND p.schema_ver IN ('v4', 'v5')
),
member_customer AS (
    SELECT DISTINCT a.member_id_hash, o.customer_id
    FROM app_events_unified a
    JOIN orders o ON o.order_id = a.order_id
    WHERE a.event_name = 'purchase'
      AND a.member_id_hash IS NOT NULL
),
payment_inquiries AS (
    SELECT DISTINCT customer_id
    FROM inquiries
    WHERE subject IN (N'アプリで決済ができません', N'アップデート後に支払いできない')
      AND received_at >= '2026-09-18'
      AND received_at < '2026-09-26'
)
SELECT
    'INC-ANDROID-PAY-540' AS incident_id,
    'MEMBER_ID_HASH' AS identity_type,
    e.member_id_hash AS identity_key,
    mc.customer_id,
    CASE
        WHEN r.member_id_hash IS NULL THEN 'TIER1_UNRECOVERED'
        WHEN mc.customer_id IN (SELECT customer_id FROM payment_inquiries)
            THEN 'TIER2_INQUIRY'
        ELSE 'TIER3_RECOVERED'
    END AS victim_tier,
    e.error_count,
    e.first_error_at,
    0 AS estimated_loss_jpy
FROM error_users e
LEFT JOIN recovered r ON r.member_id_hash = e.member_id_hash
LEFT JOIN member_customer mc ON mc.member_id_hash = e.member_id_hash
ORDER BY victim_tier, e.first_error_at;
-- 期待値: 42行（TIER1 13 / TIER2 10 / TIER3 19）。
-- Tier1 のうち customer_id が埋まるのは 2 行のみ（残り 11 人は宛先なし）。
