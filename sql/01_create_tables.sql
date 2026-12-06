-- ============================================================================
-- 記事1「Androidだけ決済が死んだ1週間」— Write-Back 先テーブル定義
-- 設計: 補償の書き戻し先。冪等な投入と監査ログを前提に組む
-- 前提: Fabric SQL Database（試用版は最大 3 DB まで。削除 DB と同名再作成不可）
-- 注意:
--   * 主キーはサロゲートキー case_id。member_id_hash を主キーにしない
--     （問い合わせのみ判明の8人が入らない／第2インシデント非対応／二重補償の危険）
--   * タイムスタンプは DATETIME2(6) に統一（Delta Lake 側で7桁目が切り捨てられるため）
--   * 未復帰者への到達手段は delivery_channel で明示する。
--     member_id_hash は不可逆のため、PII 解決はボールト側か
--     次回アプリ起動時のハッシュ一致バナー配布に責任分離する
-- ============================================================================

-- 1. インシデント管理
CREATE TABLE dbo.app_incidents (
    incident_id      NVARCHAR(36)    PRIMARY KEY,
    detected_at      DATETIME2(6)    NOT NULL DEFAULT SYSUTCDATETIME(),
    platform         NVARCHAR(20)    NOT NULL,   -- 'Android'
    app_version      NVARCHAR(20)    NOT NULL,   -- '5.4.0'
    metric_name      NVARCHAR(50)    NOT NULL,   -- 'checkout_conversion_rate'
    metric_value     FLOAT           NOT NULL,
    status           NVARCHAR(20)    NOT NULL DEFAULT 'OPEN',  -- OPEN / MITIGATING / RESOLVED
    resolution_note  NVARCHAR(500)   NULL
);

-- 2. 被害顧客ごとの補償アクション（Write-Back 本体）
--    識別子は identity_type / identity_key で多態に持つ。
--    旧スキーマは memberHash、新スキーマは member_id_hash という
--    フィールド名の違いがあるため、取り込み時に identity_key へ正規化する。
CREATE TABLE dbo.compensation_actions (
    case_id              UNIQUEIDENTIFIER PRIMARY KEY DEFAULT NEWID(),
    incident_id          NVARCHAR(36)    NOT NULL,
    identity_type        NVARCHAR(20)    NOT NULL,  -- 'MEMBER_ID_HASH' / 'CUSTOMER_ID' / 'LEGACY_USER_ID'
    identity_key         NVARCHAR(64)    NOT NULL,  -- そのタイプでの識別子値
    customer_id          NVARCHAR(50)    NULL,      -- 購入 order_id 経由などで判明した場合のみ
    victim_tier          NVARCHAR(30)    NOT NULL,  -- 'TIER1_UNRECOVERED' / 'TIER2_INQUIRY' / 'TIER3_RECOVERED'
    error_count          INT             NOT NULL DEFAULT 0,
    first_error_at       DATETIME2(6)    NULL,
    estimated_loss_jpy   DECIMAL(12,2)   NOT NULL DEFAULT 0,
    action_status        NVARCHAR(20)    NOT NULL DEFAULT 'PENDING',
    -- PENDING / APPROVED / SENT / EXCLUDED / CHANNEL_CHECK（他チャネル確認待ち）
    delivery_channel     NVARCHAR(30)    NULL,      -- 'APP_BANNER_ON_NEXT_LAUNCH' / 'PII_VAULT' 等
    coupon_code          NVARCHAR(50)    NULL,
    compensation_jpy     DECIMAL(12,2)   NULL,
    operator_email       NVARCHAR(100)   NULL,
    operator_note        NVARCHAR(500)   NULL,
    updated_at           DATETIME2(6)    NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT UQ_comp_identity UNIQUE (incident_id, identity_type, identity_key),
    CONSTRAINT CK_comp_tier CHECK (victim_tier IN ('TIER1_UNRECOVERED', 'TIER2_INQUIRY', 'TIER3_RECOVERED')),
    CONSTRAINT CK_comp_status CHECK (action_status IN ('PENDING', 'APPROVED', 'SENT', 'EXCLUDED', 'CHANNEL_CHECK')),
    CONSTRAINT CK_comp_channel CHECK (delivery_channel IS NULL OR delivery_channel IN ('APP_BANNER_ON_NEXT_LAUNCH', 'PII_VAULT'))
);

-- 同一インシデント内で customer_id が判明した行の二重登録を DB 層で防ぐ
CREATE UNIQUE INDEX UX_comp_incident_customer
    ON dbo.compensation_actions (incident_id, customer_id)
    WHERE customer_id IS NOT NULL;

-- 3. 監査ログ（誰がいつ何を変えたか。冪等性と合わせて実務評価の核）
CREATE TABLE dbo.compensation_audit_log (
    audit_id       BIGINT IDENTITY(1,1) PRIMARY KEY,
    case_id        UNIQUEIDENTIFIER NOT NULL,
    prev_status    NVARCHAR(20)  NULL,
    new_status     NVARCHAR(20)  NOT NULL,
    changed_by     NVARCHAR(100) NOT NULL,
    changed_at     DATETIME2(6)  NOT NULL DEFAULT SYSUTCDATETIME(),
    note           NVARCHAR(500) NULL,
    CONSTRAINT FK_audit_case FOREIGN KEY (case_id)
        REFERENCES dbo.compensation_actions (case_id)
);
