-- ============================================================================
-- 記事1「Androidだけ決済が死んだ1週間」— ミラー反映ラグの3段階分解
--
-- SQL Database → OneLake ミラーの反映ラグを、2つの DMV で
-- Stage 1（変更フィードスキャン）と Stage 2+3（Delta 変換＋
-- メタデータ同期）に切り分けて測る。
-- 実測結果（2試行）: Stage 1 = 4〜13秒、Stage 2+3 = 約21〜69秒。
-- 合計は連続稼働時 約25秒／低活動明け 約81秒（T0 と
-- last_update_time_utc の差から実測。段階別の内訳は試行ごとの値で、
-- 最大値同士の単純合計とは一致しない）。
-- 実行場所: Q1・Q2 は SQL DB 側のクエリエディタ、Q3 は SQL 分析
-- エンドポイント側のクエリエディタ。
-- 注意: sys.dm_db_external_tables_log_status は新メタデータ同期
-- （V1 以外）の環境で使える。使えなければ Stage 1 の DMV 値と
-- E2E 実測値の差分で代用する。
-- ============================================================================

-- Q1. マーカー更新（SQL DB 側）。実行直前の SYSUTCDATETIME() が T0。
--     対象は承認済みのケース（状態は変わらない）。
--     case_id は自分の環境で承認済みのケースの ID に置き換える。
--     マーカーは operator_note に残るので、後から追跡できる。
UPDATE dbo.compensation_actions
SET operator_note = CONCAT('mirror-probe-', FORMAT(SYSUTCDATETIME(), 'yyyyMMdd-HHmmss.fff')),
    updated_at    = SYSUTCDATETIME()
WHERE case_id = '<APPROVED_CASE_ID>';

SELECT SYSUTCDATETIME() AS commit_utc_T0;

-- Q2. Stage 1（変更フィード遅延）を取得する（SQL DB 側、更新から15〜60秒後）。
--     latency（秒）= end_time - currently_processed_commit_time。
--     session_id = 0 は起動以降の累計行なので session_id > 0 で絞る。
SELECT TOP 5
    session_id,
    start_time,
    end_time,
    duration,
    tran_count,
    currently_processed_commit_time,
    latency AS stage1_change_feed_latency_sec,
    batch_processing_phase,
    empty_scan_count,
    error_count
FROM sys.dm_change_feed_log_scan_sessions
WHERE session_id > 0 AND tran_count > 0
ORDER BY start_time DESC;

-- Q3. Stage 3（SQL 分析エンドポイントのメタデータ同期）を取得する
--     （分析エンドポイント側、5秒間隔でポーリングし、マーカーが見えた直後に取得）。
--     last_update_time_utc - Q2 の end_time が Stage 2+3 の遅延。
--     E2E 体感遅延は「ポーリングでマーカーが見えた時刻 T2 - T0」。
SELECT
    object_id,
    OBJECT_NAME(object_id) AS table_name,
    latest_log_version,
    latest_checkpoint_version,
    last_update_time_utc,
    is_blocked
FROM sys.dm_db_external_tables_log_status
ORDER BY last_update_time_utc DESC;

-- 記録フォーマット:
--   試行 | T0 (UTC) | Stage1 latency (秒) | last_update_time_utc | Stage2+3 (秒) | E2E T2-T0 (秒)
