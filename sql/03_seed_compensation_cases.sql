-- ============================================================================
-- 被害42人の補償ケース投入シード
-- Tier 定義: TIER1 = 未復帰13人 / TIER2 = 復帰組のうち決済問い合わせ到達者 /
--            TIER3 = 問い合わせなく復帰した組
-- 問い合わせの定義: 件名が「アプリで決済ができません」「アップデート後に
-- 支払いできない」で 2026-09-18〜25 受付の 17 件（customer_id 17 人）。
-- 被害者42人のうち customer_id で問い合わせと一致したのは 11 人
-- （復帰組10人＝TIER2、未復帰1人＝TIER1 に分類）。残り6人の問い合わせ主は
-- member hash と結び付かない（記事でも一段低い確度と明記）。
-- 内訳: TIER1 13人 / TIER2 10人 / TIER3 19人（合計42人、復帰29人と一致）。
-- ============================================================================
-- 冪等化: 同じインシデントの既存行を消してから入れ直す（再実行可）。
-- 監査ログは FK で case_id を参照するため、先に消す。
DELETE FROM dbo.compensation_audit_log
 WHERE case_id IN (SELECT case_id FROM dbo.compensation_actions
                    WHERE incident_id = 'INC-ANDROID-PAY-540');
DELETE FROM dbo.compensation_actions WHERE incident_id = 'INC-ANDROID-PAY-540';
DELETE FROM dbo.app_incidents WHERE incident_id = 'INC-ANDROID-PAY-540';

INSERT INTO dbo.app_incidents (incident_id, platform, app_version, metric_name, metric_value, status, resolution_note)
VALUES ('INC-ANDROID-PAY-540', 'Android', '5.4.0', 'checkout_conversion_rate', 0.3957, 'MITIGATING', 'v5.4.1 (2026-09-22) で修正。残留 v5.4.0 の error は 9/25 まで継続');

INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_c4a844b1d0b78f4fbf8f', 'C030058', 'TIER3_RECOVERED', 2, '2026-09-16T01:16:06', 0);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_b7c39cc7041424e8ce70', 'C020748', 'TIER3_RECOVERED', 3, '2026-09-16T03:14:01', 0);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_2ef9df7f64ef9a6936fc', 'C021275', 'TIER3_RECOVERED', 3, '2026-09-16T09:13:40', 0);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_4e85b7a27a0a76086f0c', 'C019766', 'TIER3_RECOVERED', 4, '2026-09-16T21:43:25', 0);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_7aa0ce4eb6305771f527', 'C008060', 'TIER3_RECOVERED', 1, '2026-09-17T00:46:21', 0);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_0559643b8d497e9f3ba8', 'C030014', 'TIER2_INQUIRY', 3, '2026-09-17T14:13:12', 0);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_895418f7742ac67a9cb8', NULL, 'TIER1_UNRECOVERED', 5, '2026-09-17T16:13:09', 5978.56);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_c6aadfa5844733f72085', NULL, 'TIER1_UNRECOVERED', 4, '2026-09-18T01:23:37', 5978.56);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_6740cb217d308ce61b84', 'C020400', 'TIER3_RECOVERED', 2, '2026-09-18T03:30:18', 0);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_b57f5558233712a1d57a', 'C022671', 'TIER2_INQUIRY', 4, '2026-09-18T10:54:10', 0);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_1ec28c66915ce04ef6f5', NULL, 'TIER1_UNRECOVERED', 4, '2026-09-19T06:26:50', 5978.56);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_60cc16f1c68c03a376f4', 'C022239', 'TIER2_INQUIRY', 1, '2026-09-19T09:33:41', 0);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_abdceee79767d76aa5eb', NULL, 'TIER1_UNRECOVERED', 3, '2026-09-19T10:13:38', 5978.56);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_c84927bca2ace6d7b7f6', NULL, 'TIER1_UNRECOVERED', 1, '2026-09-19T10:29:14', 5978.56);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_369273163b98d866c100', 'C022619', 'TIER3_RECOVERED', 1, '2026-09-19T12:32:28', 0);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_618073bc69cfca0a1930', 'C023118', 'TIER1_UNRECOVERED', 4, '2026-09-19T15:12:07', 5978.56);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_c808c741e5e111caf325', 'C017623', 'TIER2_INQUIRY', 1, '2026-09-19T15:12:56', 0);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_f06f546e32258a386a87', NULL, 'TIER1_UNRECOVERED', 3, '2026-09-19T19:00:52', 5978.56);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_eb1b58d7d2c25927b109', 'C030348', 'TIER3_RECOVERED', 3, '2026-09-19T21:32:51', 0);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_1818730c2d1be9ad8e2b', NULL, 'TIER1_UNRECOVERED', 2, '2026-09-19T22:20:06', 5978.56);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_5d8dc00856495333fdb7', 'C026401', 'TIER3_RECOVERED', 2, '2026-09-19T22:44:08', 0);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_acc2c8913e8b1e07c6c3', 'C013372', 'TIER3_RECOVERED', 3, '2026-09-19T22:44:39', 0);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_512da940e05aef7328d4', 'C019546', 'TIER2_INQUIRY', 2, '2026-09-20T03:17:27', 0);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_fa3e0bec7ab25e8f0ed5', NULL, 'TIER1_UNRECOVERED', 3, '2026-09-20T07:13:14', 5978.56);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_f6478535ee5636d266e2', 'C027640', 'TIER2_INQUIRY', 3, '2026-09-20T10:34:35', 0);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_2077feed0bc4bf5cfca6', 'C013416', 'TIER3_RECOVERED', 2, '2026-09-20T15:54:30', 0);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_f3e93918d4e96c437e90', 'C011907', 'TIER3_RECOVERED', 1, '2026-09-20T16:20:14', 0);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_e092097f8f317e5d270a', 'C021664', 'TIER3_RECOVERED', 4, '2026-09-21T01:51:24', 0);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_3885e762f69f7e835b10', 'C029315', 'TIER3_RECOVERED', 1, '2026-09-21T03:03:23', 0);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_46e90be9733760f2da12', 'C026807', 'TIER3_RECOVERED', 5, '2026-09-21T09:08:28', 0);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_e866ad2f42dab92d4f7e', 'C026444', 'TIER2_INQUIRY', 1, '2026-09-21T10:00:24', 0);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_0bc117168532e6188d20', 'C027015', 'TIER2_INQUIRY', 1, '2026-09-21T15:53:52', 0);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_7ea505dc60eb61e0e227', NULL, 'TIER1_UNRECOVERED', 3, '2026-09-21T22:28:18', 5978.56);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_467a8820130c093cd8a9', 'C011525', 'TIER2_INQUIRY', 2, '2026-09-22T06:33:18', 0);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_0b4d30a431665fd6ffde', 'C027543', 'TIER3_RECOVERED', 2, '2026-09-22T07:19:46', 0);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_398e5c038379dab2f3f0', 'C027639', 'TIER3_RECOVERED', 2, '2026-09-22T08:27:19', 0);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_118efb920aefb8210388', NULL, 'TIER1_UNRECOVERED', 3, '2026-09-22T12:58:27', 5978.56);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_6be4345c517e75837073', 'C015273', 'TIER1_UNRECOVERED', 6, '2026-09-22T21:44:22', 5978.56);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_ac91e80708309fe73366', 'C030943', 'TIER3_RECOVERED', 2, '2026-09-23T09:14:58', 0);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_5c351c85ee84344e46f5', 'C013042', 'TIER3_RECOVERED', 3, '2026-09-24T00:06:53', 0);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_411212e237963bbc8559', NULL, 'TIER1_UNRECOVERED', 1, '2026-09-24T12:47:52', 5978.56);
INSERT INTO dbo.compensation_actions (incident_id, identity_type, identity_key, customer_id, victim_tier, error_count, first_error_at, estimated_loss_jpy)
VALUES ('INC-ANDROID-PAY-540', 'MEMBER_ID_HASH', 'm_2b4e34da769488fb604e', 'C023899', 'TIER2_INQUIRY', 4, '2026-09-24T16:31:16', 0);
