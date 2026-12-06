-- ============================================================================
-- 記事1「Androidだけ決済が死んだ1週間」— 監査照合クエリ（部分失敗の検知）
-- 目的: 「状態更新だけされて監査がない」「監査だけある」等の不整合
-- （部分失敗）を検出する。承認は UDF の単一経路に一元化してあるが、
-- 照合は独立した安全網として残す。
-- 自動修復はせず、この照合で検知して人間が判断するのが設計上の線引き。
-- 実行場所: Fabric ポータル > contoso_comp_db > 新しいクエリ
-- 期待値: Q1〜Q3 はすべて 0 行。Q0 と Q4 は目視確認用。
-- ============================================================================

-- Q0. 直近の承認と監査の突き合わせ（動作確認用）
-- 期待: 承認済みケースごとに監査が1行あり、changed_by / operator_email に
--       承認者のメールが入っている。customer_id が NULL のケースは
--       delivery_channel = 'APP_BANNER_ON_NEXT_LAUNCH' になっていること。
SELECT TOP (20)
    a.case_id,
    a.victim_tier,
    a.customer_id,
    a.action_status,
    a.delivery_channel,
    a.operator_email,
    a.updated_at,
    l.changed_by,
    l.changed_at,
    l.note AS audit_note
FROM dbo.compensation_actions AS a
LEFT JOIN dbo.compensation_audit_log AS l
    ON l.case_id = a.case_id AND l.new_status = 'APPROVED'
WHERE a.action_status IN ('APPROVED', 'SENT')
ORDER BY a.updated_at DESC;

-- Q1. パターンA: 承認済みなのに監査が無い（監査追記の失敗・欠落）
-- 期待: 0 行
SELECT a.case_id, a.action_status, a.updated_at, a.operator_email
FROM dbo.compensation_actions AS a
WHERE a.action_status IN ('APPROVED', 'SENT')
  AND NOT EXISTS (
      SELECT 1 FROM dbo.compensation_audit_log AS l
      WHERE l.case_id = a.case_id AND l.new_status = 'APPROVED'
  );

-- Q2. パターンB: 監査はあるのに状態が PENDING のまま（状態更新の失敗）
-- 期待: 0 行
SELECT l.case_id, l.changed_by, l.changed_at
FROM dbo.compensation_audit_log AS l
JOIN dbo.compensation_actions AS a ON a.case_id = l.case_id
WHERE l.new_status = 'APPROVED'
  AND a.action_status = 'PENDING';

-- Q3. パターンC: 同一ケースに APPROVED 監査が2行以上（二重承認の痕跡）
-- 期待: 0 行
SELECT case_id, COUNT(*) AS approve_audit_count
FROM dbo.compensation_audit_log
WHERE new_status = 'APPROVED'
GROUP BY case_id
HAVING COUNT(*) > 1;

-- Q4. サマリ（目視確認用）
-- 期待: cases_total = 42、監査の APPROVED 件数 = 承認済みケース数と一致
SELECT
    (SELECT COUNT(*) FROM dbo.compensation_actions) AS cases_total,
    (SELECT COUNT(*) FROM dbo.compensation_actions
      WHERE action_status IN ('APPROVED', 'SENT')) AS cases_approved,
    (SELECT COUNT(*) FROM dbo.compensation_audit_log
      WHERE new_status = 'APPROVED') AS audits_approved,
    (SELECT COUNT(*) FROM dbo.compensation_audit_log) AS audits_total;
