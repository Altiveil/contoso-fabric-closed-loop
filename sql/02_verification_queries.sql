-- ============================================================================
-- 記事1「Androidだけ決済が死んだ1週間」— 検証クエリ集
-- 数字はすべて Fabric 上で再計算して照合する（ローカル集計は入力にしない）
-- 前提:
--   * 日次集計キーは event_date_jst（Asia/Tokyo で切り出した日付）で統一
--   * 購入ログは突合の前に order_id で重複排除する（二重送信 19 件）
-- ============================================================================

-- ---- 3点突合①: アプリ購入ログと orders の突合（重複排除つき） ------------
-- 期待値: アプリ購入イベント 2,270 件（重複排除前）、ユニーク order_id
--          2,251 件、orders と 100% 一致（matched_orders = 2,251）。
--          差分 19 件は同一セッションでの二重送信。
-- 注意: 重複排除のキーは order_id のみ。event_date_jst 等を DISTINCT の
--        キーに含めると、日付をまたぐ二重送信を排除できない。
WITH app_purchase_events AS (
    SELECT order_id
    FROM app_events_unified
    WHERE event_name = 'purchase' AND order_id IS NOT NULL
      AND schema_ver IN ('v4', 'v5')  -- 復元デモ行（v6）は分析対象外
),
distinct_orders AS (
    SELECT DISTINCT order_id FROM app_purchase_events
)
SELECT
    (SELECT COUNT(*) FROM app_purchase_events) AS app_purchase_events,
    (SELECT COUNT(*) FROM distinct_orders) AS unique_orders,
    (SELECT COUNT(*) FROM distinct_orders d
     JOIN orders o ON d.order_id = o.order_id) AS matched_orders;

-- ---- 3点突合②: 被害者の定義（狭義 = error を記録したユーザー） ----------
-- 期待値: 42 人（新スキーマ 41 人 + 旧スキーマ 1 人）。旧スキーマにも
--          memberHash が存在するため、全員に identity_key がある。
--          復帰 29 人 / 2026/10/31 時点で未復帰 13 人。
WITH error_users AS (
    SELECT member_id_hash,
           MIN(event_ts_utc) AS first_error_at
    FROM app_events_unified
    WHERE event_name = 'error'
      AND platform = 'Android' AND app_version = '5.4.0'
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
)
-- 復帰の定義は統計ノート（Kaplan-Meier）と揃える: 被害の定義は error 側で
-- Android に絞るが、復帰は「その後に購入したか」で判定し、購入側の
-- platform は問わない。
SELECT
    (SELECT COUNT(*) FROM error_users) AS error_users_total,
    (SELECT COUNT(*) FROM recovered) AS recovered_users,
    (SELECT COUNT(*) FROM error_users) - (SELECT COUNT(*) FROM recovered)
        AS unrecovered_at_2026_10_31;

-- ---- 3点突合③: 日次・OS別 転換率（DiD の入力。平常期との比較用） -------
-- 期待値: Android の日次転換率は平常期（9/10〜15 で確認）が 0.73〜0.93
--          → バグ期（9/16〜22）が 0.24〜0.61。
--          （表示範囲は 9/9 から。ファネルの平常期の定義は 9/9〜15）
--          iOS は全期間 0.61〜0.87 で安定。底は 9/21 の 0.235。
--          バグ期間はシルバーウィーク 5 連休（9/19〜23）と重複するため、
--          Android 単独比較ではなく iOS 対照群の DiD で交絡を分離する。
SELECT
    event_date_jst,
    platform,
    COUNT(DISTINCT CASE WHEN event_name = 'begin_checkout'
                        THEN session_id END) AS checkout_sessions,
    COUNT(DISTINCT CASE WHEN event_name = 'purchase'
                        THEN session_id END) AS purchase_sessions,
    COUNT(DISTINCT CASE WHEN event_name = 'purchase'
                        THEN session_id END) * 1.0
      / NULLIF(COUNT(DISTINCT CASE WHEN event_name = 'begin_checkout'
                        THEN session_id END), 0) AS conversion_rate
FROM app_events_unified
WHERE event_date_jst BETWEEN CAST('2026-09-09' AS DATE) AND CAST('2026-09-29' AS DATE)
  AND platform IN ('Android', 'iOS')
  AND schema_ver IN ('v4', 'v5')
GROUP BY event_date_jst, platform
ORDER BY event_date_jst, platform;

-- ---- Silent Drop の検証（TOST の入力） ----------------------------------
-- 平常期: サイレント離脱 31 / 151 = 20.5%。バグ期: 33 / 139 = 23.7%。
-- 差 +3.2pp（p = 0.510）。TOST で否定できるのは +11.2pp 超の大規模な
-- Silent Drop のみ。記事では「不在を証明した」とは書かない。
-- 集計単位は「セッション全体」: 期間は初回 begin_checkout の日付で割り当て、
-- has_error / has_purchase はセッション内の全イベントで評価する。
-- 日単位で割ると、日をまたいだ購入がサイレントに化けるため全体版にする。
-- 期待値: baseline 151 / error 0 / silent 31、
--          bug_period 139 / error 51 / silent 33
WITH android_sessions AS (
    SELECT session_id,
           MIN(CASE WHEN event_name = 'begin_checkout'
                    THEN event_date_jst END) AS first_checkout_date,
           MAX(CASE WHEN event_name = 'begin_checkout' THEN 1 ELSE 0 END) AS has_checkout,
           MAX(CASE WHEN event_name = 'error' THEN 1 ELSE 0 END) AS has_error,
           MAX(CASE WHEN event_name = 'purchase' THEN 1 ELSE 0 END) AS has_purchase
    FROM app_events_unified
    WHERE platform = 'Android'
      AND event_name IN ('begin_checkout', 'purchase', 'error')
      AND schema_ver IN ('v4', 'v5')
      AND session_id IS NOT NULL
    GROUP BY session_id
)
SELECT
    CASE WHEN first_checkout_date BETWEEN CAST('2026-09-09' AS DATE)
              AND CAST('2026-09-15' AS DATE)
         THEN 'baseline' ELSE 'bug_period' END AS period,
    COUNT(*) AS checkout_sessions,
    SUM(has_error) AS error_sessions,
    SUM(CASE WHEN has_error = 0 AND has_purchase = 0 THEN 1 ELSE 0 END)
        AS silent_sessions
FROM android_sessions
WHERE has_checkout = 1
  AND first_checkout_date BETWEEN CAST('2026-09-09' AS DATE)
                              AND CAST('2026-09-22' AS DATE)
GROUP BY CASE WHEN first_checkout_date BETWEEN CAST('2026-09-09' AS DATE)
                   AND CAST('2026-09-15' AS DATE)
              THEN 'baseline' ELSE 'bug_period' END;

-- ---- 残留被害: v5.4.1（9/22）以降の v5.4.0 残留ユーザーの error -----------
-- 期待値: error は 9/25 まで発生する（9/23 = 8 件、9/24 = 4 件、
--          9/25 = 4 件）。9/26 以降は 0 件。
SELECT event_date_jst, COUNT(*) AS error_events
FROM app_events_unified
WHERE event_name = 'error'
  AND platform = 'Android' AND app_version = '5.4.0'
  AND schema_ver IN ('v4', 'v5')
  AND event_date_jst >= CAST('2026-09-23' AS DATE)
GROUP BY event_date_jst
ORDER BY event_date_jst;
