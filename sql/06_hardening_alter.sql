-- ============================================================================
-- 既存 DB への堅牢化 ALTER（sql/01 の CHECK / FK を後付けする）
-- 対象: contoso_comp_db（作成済みテーブルがある前提。再実行しても安全な
-- ように、存在チェックつき）
-- ============================================================================

IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_comp_tier')
    ALTER TABLE dbo.compensation_actions ADD CONSTRAINT CK_comp_tier
        CHECK (victim_tier IN ('TIER1_UNRECOVERED', 'TIER2_INQUIRY', 'TIER3_RECOVERED'));

IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_comp_status')
    ALTER TABLE dbo.compensation_actions ADD CONSTRAINT CK_comp_status
        CHECK (action_status IN ('PENDING', 'APPROVED', 'SENT', 'EXCLUDED', 'CHANNEL_CHECK'));

IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_comp_channel')
    ALTER TABLE dbo.compensation_actions ADD CONSTRAINT CK_comp_channel
        CHECK (delivery_channel IS NULL OR delivery_channel IN ('APP_BANNER_ON_NEXT_LAUNCH', 'PII_VAULT'));

IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = 'FK_audit_case')
    ALTER TABLE dbo.compensation_audit_log ADD CONSTRAINT FK_audit_case
        FOREIGN KEY (case_id) REFERENCES dbo.compensation_actions (case_id);

-- 確認: 4つの制約が増えていること
SELECT name FROM sys.check_constraints WHERE name LIKE 'CK_comp%';
SELECT name FROM sys.foreign_keys WHERE name = 'FK_audit_case';
