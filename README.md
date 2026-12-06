<div align="center">

# 決済が死んだ1週間を、検知で終わらせない
### Microsoft Fabric で被害顧客の特定から補償の書き戻しまで閉ループ化した

[![Zenn Contest](https://img.shields.io/badge/Zenn-Microsoft%20Fabric%202026-3EA8FF?logo=zenn&logoColor=white)](https://zenn.dev/contests/microsoft-fabric-2026)
[![Fabric Capacity](https://img.shields.io/badge/Microsoft%20Fabric-F2%20%7C%20Japan%20West-0078D4?logo=microsoft&logoColor=white)](https://learn.microsoft.com/fabric/)
[![Data License](https://img.shields.io/badge/Data-CC%20BY%204.0-lightgrey?logo=creativecommons&logoColor=white)](#出典)
[![Code License](https://img.shields.io/badge/License-MIT-green.svg)](./LICENSE)

[![Python](https://img.shields.io/badge/Python-Notebook%20%2F%20UDF-3776AB?logo=python&logoColor=white)](#リポジトリ構成)
[![TypeScript](https://img.shields.io/badge/TypeScript-Rayfin%20App%20%2F%20Functions-3178C6?logo=typescript&logoColor=white)](#リポジトリ構成)
[![Power BI](https://img.shields.io/badge/Power%20BI-DirectQuery%20%2B%20Import-F2C811?logo=powerbi&logoColor=black)](#step-8-power-bi)

**検知 → 特定 → 承認 → 書き戻し → 監査照合 → 可視化** を Microsoft Fabric 上で一巡させる閉ループ実装と再現キットです

[主な結果](#主な結果) · [アーキテクチャ](#アーキテクチャ) · [設計のポイント](#設計のポイント) · [リポジトリ構成](#リポジトリ構成) · [再現手順](#再現手順) · [数字の解釈](#数字の解釈) · [トラブルシューティング](#トラブルシューティング)

</div>

---

> [!NOTE]
> 本リポジトリは **Zenn 記事投稿コンテスト「Microsoft Fabric 2026」** 応募記事の再現キットです  
> 題材は公式ダミーデータ **Contoso Coffee（CC BY 4.0）** に埋め込まれた Android 決済バグ（v5.4.0、2026年9月16〜22日）です  
> **2026-12-06** に別ワークスペースでゼロからの再現テストを実施し、全数値の一致を確認しています

## 主な結果

| 領域 | 指標・結果 |
|---|---|
| **壊れない取り込み** | アプリログ **135,723 イベント**（v4 / v5 混在）を欠損なく Silver 化 / 実データの隔離は **0 件** です |
| **未知スキーマ耐性** | 擬似 v6.0（100 件）を Quarantine へ隔離 → マッピング追加で **100 件全件を復元**（損失ゼロ） |
| **3点突合** | 購入イベント **2,270 件** / ユニーク注文 **2,251 件** が `orders` と **100% 一致**（差分 19 件は二重送信） |
| **被害者特定** | `error` を記録した **42 人（下限）** / 2026-10-31 時点で未復帰 **13 人**（観測 37〜43 日） |
| **因果効果（DiD）** | Android 転換率 `79.5% → 39.6%` / iOS 対照 DiD β3 = −0.430（SE 0.0697、p = 6.7×10⁻¹⁰） |
| **逸失額** | 短期総逸失 **約 33.2 万円**（点推定 331,592 円、ブートストラップ 95%CI 約 24.2 万〜42.0 万円） |
| **Write-Back** | `Rayfin Functions → Fabric UDF` の単一経路に集約 / 冪等 + 横断ガード + 監査照合で **不整合 0 件** |
| **ミラー反映ラグ** | SQL Database → OneLake を DMV で実測: 連続稼働時 **約 25 秒** / 低活動明け **約 81 秒** |

---

## アーキテクチャ

```mermaid
flowchart LR
    A["アプリログ JSONL<br/>v4 / v5 混在"] --> B["Lakehouse Bronze<br/>原本保全"]
    B --> C["PySpark Notebook<br/>契約判定・正規化"]
    C -->|既知スキーマ| D["Silver<br/>app_events_unified"]
    C -->|未知・破損| Q["Quarantine<br/>app_logs_quarantine"]
    Q -->|マッピング追加して再処理| D
    D --> E["SQL 分析エンドポイント<br/>3点突合・検証 SQL"]
    E --> F["SQL Database<br/>補償ケース 42 件"]
    G["Rayfin アプリ<br/>補償コックピット"] --> H["Rayfin Functions"]
    H --> I["UDF approve_compensation<br/>冪等・横断ガード・監査追記"]
    I --> F
    F -->|DirectQuery / 即時| J["Power BI レポート"]
    D -->|インポート / 集計| J
```

<details>
<summary><b>🖼️ 全体アーキテクチャ図 & 実機スクリーンショット（6枚）</b></summary>

| 工程 | スクリーンショット |
|---|---|
| **全体アーキテクチャ** | ![全体アーキテクチャ図](./docs/images/architecture.png) |
| **取り込み結果（135,723 件 / 隔離 0 件）** | ![取り込み結果](./docs/images/demo-ingest.png) |
| **リプレイ後（v6.0 の 100 件復元）** | ![リプレイ後](./docs/images/demo-replay.png) |
| **Rayfin 補償コックピット** | ![補償コックピット](./docs/images/app-cases.png) |
| **Power BI ページ1・ページ2** | ![Power BI ページ1](./docs/images/pbi-page1.png)<br>![Power BI ページ2](./docs/images/pbi-page2-final.png) |

</details>

### コンポーネント役割分担

| 部品 | 役割 |
|---|---|
| **Lakehouse** | 生データの保全（Bronze）と加工済みテーブル（Silver）の置き場です / 実体は Delta Lake です |
| **Notebook（PySpark）** | JSONL の原本取り込み、スキーマ契約判定、Quarantine 隔離と再処理、統計分析を行います |
| **SQL 分析エンドポイント** | Lakehouse への読み取り専用 SQL 窓口です / 3点突合・検証クエリ・候補抽出を実行します |
| **SQL Database in Fabric** | 補償ケースの書き戻し先（OLTP）です / 1件ずつの状態遷移と監査ログを保持します |
| **User Data Function（UDF）** | 補償承認の書き込み処理です / `PENDING` のみ遷移する冪等設計 + 横断重複ガード + 監査追記を行います |
| **Fabric Apps（Rayfin）** | 承認 UI と `Rayfin Functions` です / 書き込みは `Functions → UDF` の単一経路に統一しています |
| **Power BI** | 残件数と被害全体像の表示です / SQL DB は DirectQuery（即時）、Lakehouse はインポート（集計）に分けています |

<details>
<summary><b>あえて使わなかったもの（採用見送り理由）</b></summary>

| 機能 | 見送り理由 |
|---|---|
| **Warehouse** | Lakehouse + SQL 分析エンドポイントで要件を満たせるためです |
| **Eventstream / Eventhouse / Activator** | 転換率は日次集計で十分な指標です / バグ期の Android 決済セッションは 7 日間で 139 件と小さく、分単位のリアルタイム監視では統計ノイズによる誤報が多発するため採用していません |
| **Translytical** | オーサリングに Power BI Desktop が必要で、Rayfin ルートが先に開通したためです（UDF 自体はどちらからも呼び出せます） |
| **ハッシュチェーン監査** | DB も OneLake も同一テナント・同一所有者の管理下では独立した信頼ドメインにならず、特権改ざんを防げないためです |

</details>

---

## 設計のポイント

### 1. 未知スキーマは止めずに隔離します（Quarantine）
- Bronze は `spark.read.json()` ではなく `spark.read.text()` で 1行1文字列（`raw_payload`）として読み込み、原本を欠損なく保全します
- トップレベルキーの集合で契約（`v4` 系 / `v5` 系）を判定し、未知・破損・必須項目欠落は `app_logs_quarantine` へ隔離してパイプラインを止めません
- 隔離行はマッピング関数を 1 つ追加すれば `replay_quarantine()` で Silver へ無欠損で復元できます（擬似 v6.0 の 100 件で実証済みです）

### 2. 突合は「3点」で行い、重複を先に潰します
- アプリログの購入イベント、受注 CSV（`orders_2026.csv`）、問い合わせ CSV（`inquiries.csv`）を突き合わせます
- 購入ログには同一セッションの二重送信が **19 件** 含まれるため、`order_id` 単体で重複排除してから突合します
- 被害 **42 人** は `error` を記録したユーザーのみに基づくため、常に **下限** として扱います

### 3. 数字は反証チェックを通してから掲載します
- バグ期間が 2026 年シルバーウィーク 5 連休（9/19〜23）と重複するため、Android 単独の前後比較ではなく **iOS を対照群にした DiD（差分の差）** を主証拠にしています
- エラーなく静かに離脱した被害（Silent Drop）は、TOST で否定できる範囲と Manski 境界を併記して断定を避けています

<details>
<summary><b>📊 妥当性チェック・感度分析・Manski 境界の詳細</b></summary>

| 検証項目 | 結果 |
|---|---|
| **プラセボ DiD**（偽処置 9/12） | −0.0075（p = 0.94） → 効果は確認されませんでした |
| **連休前平日のみ DiD**（9/16〜18） | −0.2839（p = 0.006） → 有意に悪化しました |
| **回復確認 DiD**（9/26〜10/2） | +0.0124（p = 0.85） → 効果は消失しました |
| **線形プレトレンド傾き差** | −0.0010 / 日（t = −0.06） → 平行トレンドは崩れていません |
| **ブレイクダウン点 / 頑健性値（RV）** | ブレイクダウン点 **29.4 pp** / Cinelli-Hazlett RV **21.1%**（有意維持版 **14.9%**） |
| **関数形・集計単位感度** | 対数 DiD 比率 `0.478` / ロジット DiD OR `0.144` / セッション・ユーザー日・ユニークユーザーすべて同結論です |
| **Kaplan-Meier（36 日時点）** | 累積復帰率 **69.0%**（未復帰率 31.0%、log-log 95%CI `[17.8%, 45.0%]`） |
| **Silent Drop（Manski 境界）** | 単調反応下限 **3.2%**（約 4.5 セッション）〜 条件付き独立上限 **13.5%**（約 18.8 セッション） |

</details>

### 4. 書き込みは単一経路・冪等・横断ガード・監査つきです
- ブラウザから SQL DB へ直接書かず、承認は **`Rayfin Functions → Fabric UDF`** の 1 本に集約しています
- UDF は `PENDING` 行のみ遷移させ、2 回目は理由つきで `SKIP` を返します（`not found` / `already processed` / `duplicate` を区別します）
- 同一インシデント内で同一人物（`identity_key` または `customer_id`）が承認済みなら `UPDLOCK, HOLDLOCK` 付きで横断ガードします
- 全遷移は `compensation_audit_log` に記録され、`sql/04_audit_reconciliation.sql` で不整合 0 件を検証できます

### 5. Power BI は 2 系統に分け、ミラーラグは実測しています
- 現場の残件数確認は遅延ゼロが必要なため **SQL DB を DirectQuery**、履歴集計は **Lakehouse をインポート** で読みます
- ミラー反映ラグ（SQL DB → OneLake）は `sql/05_mirror_dmv.sql` の DMV で 3 段階分解し、Stage 1 が 4〜13 秒、Stage 2+3 が約 21〜69 秒（合計: 連続稼働時 約 25 秒 / 低活動明け 約 81 秒）と実測しました

### 6. タイムゾーンは集計キーを JST で統一します
- 内部保存は JSON の絶対時刻を UTC に統一し、タイムゾーン表記のない CSV（受注・問い合わせ）は明示的に `Asia/Tokyo` を指定してパースします
- 日次集計キーは `event_date_jst` で全テーブル統一します（セッション設定を UTC に固定するだけでは JST の CSV と 9 時間ずれます）

---

## リポジトリ構成

```text
.
├── README.md                                   # 本ドキュメント
├── LICENSE                                     # MIT License（ダミーデータは CC BY 4.0 で対象外）
├── sample_v6_quarantine_test.jsonl             # 擬似 v6.0 テストデータ（100件、自作）
├── notebooks/
│   ├── quarantine_ingest.py                    # Bronze 原本保全 + Quarantine 隔離 + 再処理
│   ├── nb_ingest_app_logs.ipynb                # 取り込みノート（取り込みと v6.0 デモ実行用）
│   └── nb_stats_did_km_bootstrap.ipynb         # 統計ノート（DiD / KM / ブートストラップ / 感度分析）
├── sql/
│   ├── 01_create_tables.sql                    # Write-Back 先 DDL（case_id サロゲートキー方式）
│   ├── 02_verification_queries.sql             # 3点突合・転換率・Silent Drop・残留被害の検証クエリ
│   ├── 02b_extract_compensation_candidates.sql # 補償ケース 42 件の抽出クエリ（03 シードの生成元）
│   ├── 03_seed_compensation_cases.sql          # 被害 42 人の補償ケース投入（Tier 分類つき）
│   ├── 04_audit_reconciliation.sql             # 監査照合（Q1〜Q3 は 0 行が正常）
│   ├── 05_mirror_dmv.sql                       # ミラー反映ラグの 3 段階分解（DMV 計測）
│   └── 06_hardening_alter.sql                  # 既存 DB への CHECK / FK 制約後付け ALTER
├── udf/
│   └── approve_compensation.py                 # 補償承認 UDF（冪等 + 横断ガード + 監査ログ）
├── app/                                        # Rayfin プロジェクト一式（詳細は app/README.md）
├── docs/
│   └── images/                                 # アーキテクチャ図・実機スクリーンショット（PNG 7枚）
└── powerbi/
    └── manual-build-guide.md                   # Power BI レポート構築ガイド（2ページ分）
```

---

## 再現手順

上から順に実施してください  
各ステップの期待値と一致しない場合は、先に進まず末尾の[トラブルシューティング](#トラブルシューティング)をご確認ください

### 前提条件

| 項目 | 内容 |
|---|---|
| **Fabric 容量** | F2 従量課金（Japan West）で全工程を実証しています / 試用容量でも手順は同一ですが試用での完走は未検証です（試用は SQL DB 最大 3 個） |
| **必要ツール** | Fabric ワークスペース、Node.js 20 以上（Rayfin 用）、Power BI Desktop（レポート構築用） |
| **テナント設定** | 管理ポータル → テナント設定で `Users can create Fabric items` と `Fabric Apps` が Enabled になっている必要があります |
| **ダミーデータ** | 公式配布リンクから取得してください（**ZIP 本体は本リポジトリに含めていません**） |
| **Capacity Metrics** | 未導入です（公式アプリ導入に Power BI Pro が必要なため） / F2 で全工程が完走することは実作業で確認済みです |

<details>
<summary><b>💴 実測コスト実績（F2 従量課金 Japan West: 合計 ¥992）</b></summary>

- 作業終了時は容量を一時停止する運用（停止中は計算課金ゼロ）＋予算アラートを設定しています
- 2026-12-05 構築開始 〜 2026-12-06 再現テスト完了時点の Azure Cost Management 累計は **¥992** です（全額 F2 容量 `fabriccontestf2` の課金）

![Azure Cost Management 実コスト内訳](./docs/images/cost.png)

</details>

### Step 1: ワークスペースと Lakehouse
- [ ] ワークスペースを新規作成し、容量を割り当てます
- [ ] Lakehouse を新規作成します（例: `contoso_lh`） / **スキーマ有効化（Enable schemas）が表示された場合は有効にしてください**
- [ ] Lakehouse の画面で `Files/` と `Tables/` の 2 領域が表示されることを確認します

### Step 2: ダミーデータのアップロード
使用するファイルは次の 3 系統のみです:
- `08_app_logs/events/*.jsonl`（アプリログ 61 ファイル、135,723 イベント）
- `01_retail_ec/orders/orders_2026.csv`（受注）
- `06_customer_support/inquiries.csv`（問い合わせ）

- [ ] Lakehouse の `Files/` 配下に `bronze/app_logs/`、`bronze/orders/`、`bronze/inquiries/` を作成し、対応ファイルをアップロードします
- [ ] **期待値:** `bronze/app_logs/` に JSONL が 61 ファイル見えます

### Step 3: Notebook で取り込み
- [ ] Notebook を新規作成し、既定 Lakehouse に Step 1 の Lakehouse を設定します（📌ピン留め必須です）
- [ ] セル 1 に [`notebooks/quarantine_ingest.py`](./notebooks/quarantine_ingest.py) の内容を貼り付けて実行します（関数定義のみのため無出力が正常です）
- [ ] セル 2 で実データを取り込みます:
  ```python
  ingest("Files/bronze/app_logs", "app_events_unified", "app_logs_quarantine", "app_logs_2026")
  ```
- [ ] **期待値:** 戻り値 `(135723, 0)`（Silver 135,723 件 / Quarantine 0 件）
- [ ] 参照テーブル（`orders` / `inquiries`）を `Asia/Tokyo` 明示で取り込みます:
  ```python
  orders = spark.read.csv("Files/bronze/orders/orders_2026.csv", header=True)
  orders = orders.withColumn("total_incl_tax", F.col("total_incl_tax").cast("decimal(12,2)")).withColumn("order_datetime_utc", F.to_utc_timestamp(F.to_timestamp("order_datetime"), "Asia/Tokyo"))
  orders.write.format("delta").mode("overwrite").saveAsTable("orders")

  inq = spark.read.csv("Files/bronze/inquiries/inquiries.csv", header=True)
  inq = inq.withColumn("received_at_utc", F.to_utc_timestamp(F.to_timestamp("received_at"), "Asia/Tokyo"))
  inq.write.format("delta").mode("overwrite").saveAsTable("inquiries")
  ```

> [!TIP]
> `ingest()` の書き込みは Delta MERGE（Silver は `event_id`、Quarantine は `raw_payload` がキー）のため、再実行しても二重になりません

### Step 4: 擬似 v6.0 デモ（未知スキーマの隔離と復元）
- [ ] [`sample_v6_quarantine_test.jsonl`](./sample_v6_quarantine_test.jsonl) を `Files/bronze/app_logs/` へアップロードします
- [ ] **v6 ファイルだけ** を `ingest` します（フォルダ全体の再実行はしないでください）:
  ```python
  ingest("Files/bronze/app_logs/sample_v6_quarantine_test.jsonl", "app_events_unified", "app_logs_quarantine", "v6_test")
  ```
- [ ] **期待値:** 戻り値 `(0, 100)` / 100 件のみ `detected_reason = UNKNOWN_SCHEMA_SIGNATURE` で Quarantine に入ります
- [ ] リプレイを実行します:
  ```python
  replay_quarantine("app_logs_quarantine", "app_events_unified", parse_v6)
  ```
- [ ] **期待値:** 戻り値 `100` / Silver 合計 **135,823 件**、Quarantine の `reprocessed_flag = true` が 100 件になります

### Step 5: 検証 SQL と統計ノート
- [ ] SQL 分析エンドポイントで [`sql/02_verification_queries.sql`](./sql/02_verification_queries.sql) を上から順に実行します
- [ ] [`notebooks/nb_stats_did_km_bootstrap.ipynb`](./notebooks/nb_stats_did_km_bootstrap.ipynb) を全実行します
- [ ] **期待値:** DiD β3 = −0.430（SE 0.070、p = 6.7×10⁻¹⁰）、KM 36 日累積復帰 `69.0%`、ブートストラップ 95%CI 約 `24.2万〜42.0万円`

<details>
<summary><b>📋 検証 SQL（02_verification_queries.sql）の期待値一覧</b></summary>

| 検証 | 期待値 |
|---|---|
| **3点突合① 購入ログ×orders** | 購入イベント 2,270 件 / ユニーク `order_id` 2,251 件 / `orders` と 100% 一致（合計 ¥13,457,742、AOV 5,978.56 円） |
| **3点突合② 被害者** | `error` ユーザー 42 人（新スキーマ 41 + 旧スキーマ 1） / 復帰 29 人 / 2026-10-31 時点で未復帰 13 人 |
| **3点突合③ 日次転換率** | Android: 9/10〜15 は `0.73〜0.93` → 9/16〜22 は `0.24〜0.61`（底 9/21 の `0.235`） / iOS は全期間 `0.61〜0.87` |
| **セッションファネル** | 平常期（9/9〜15）: 151 件・購入 120・転換 79.5%・サイレント 31 / バグ期（9/16〜22）: 139 件・購入 55・転換 39.6%・error 51・サイレント 33 |
| **残留被害** | v5.4.1（9/22）後も v5.4.0 の `error` が 9/25 まで発生します（9/23 = 8 件、9/24 = 4 件、9/25 = 4 件） |

</details>

### Step 6: SQL Database と UDF
- [ ] SQL database を新規作成します（例: `contoso_comp_db`）
- [ ] クエリエディタで [`sql/01_create_tables.sql`](./sql/01_create_tables.sql) を実行します（3 テーブル作成）
- [ ] [`sql/03_seed_compensation_cases.sql`](./sql/03_seed_compensation_cases.sql) を実行し、被害 42 人の補償ケースを投入します
  - **期待値:** `TIER1_UNRECOVERED` 13 / `TIER2_INQUIRY` 10 / `TIER3_RECOVERED` 19
  - 未復帰 13 人のうち `customer_id` 判明は 2 人のみで、残り 11 人は `NULL` です（`MEMBER_ID_HASH` + `identity_key` で識別します）
- [ ] User Data Functions アイテムを作成し、[`udf/approve_compensation.py`](./udf/approve_compensation.py) を貼り付けて公開します
  - 接続の管理で SQL Database 接続を追加し、エイリアスを `contosocompdb` に一致させてください
- [ ] テストペインで実在ケースを実行し、`OK: <case_id> -> APPROVED` → 再実行で `SKIP: ... already processed` が返ることを確認します

> [!WARNING]
> Fabric ポータルの公開バリデータは入力引数の `snake_case` 名を汎用「構文エラー」で弾くため、引数は必ず `camelCase`（`caseId` 等）にしてください / Publish 後は約 2 分のクールダウンがあります

### Step 7: 書き戻し UI（Rayfin アプリ）
実装本体は [`app/`](./app/README.md) フォルダにあります（セットアップ・プレースホルダ置換の詳細は [`app/README.md`](./app/README.md) をご覧ください）

- [ ] プレースホルダ（`<YOUR_WORKSPACE_ID>` 等）を自環境の値に置換し、`npx rayfin up` でデプロイします
- [ ] UI から 1 件承認 → `OK: <case_id> -> APPROVED` が表示されることを確認します
- [ ] [`sql/04_audit_reconciliation.sql`](./sql/04_audit_reconciliation.sql) を実行し、Q1〜Q3 が 0 行・Q4 の承認数と監査数が一致することを確認します

### Step 8: Power BI
レポートの `.pbix` はインポートキャッシュと接続先情報を含むため同梱していません  
[`powerbi/manual-build-guide.md`](./powerbi/manual-build-guide.md) の手順に従って Power BI Desktop から 2 ページ構成で構築してください

- [ ] Step 7 の UI で承認を実行した際、DirectQuery 側のページ 2 残件数がその場で減少することを確認します

---

## 数字の解釈

本リポジトリの分析結果を引用する際の前提は次の通りです:

- **被害者 42 人は下限です**: 捕捉できていない被害が存在しうるためです / 未復帰 13 人は「データ最終日（2026-10-31）時点で未復帰（観測 37〜43 日、JST 暦日、右側打ち切り）」であり、永久離脱を意味しません
- **Silent Drop の不在は未証明です**: TOST で否定できるのは `+11.2pp` 超の大規模なもののみで、Manski 境界は `3.2%〜13.5%` です
- **逸失額の二層定義**: 短期総逸失は **約 33.2 万円**（点推定 331,592 円、95%CI 約 24.2 万〜42.0 万円）です / **約 7.8 万円** は「観測終了時点の未復帰 13 人 × 1 注文 × AOV のベンチマーク」であり、永続逸失の下限ではありません（遅延復帰者が混じれば下回りえます）
- **因果の主証拠**: バグ期間がシルバーウィーク 5 連休（9/19〜23）と重複するため、iOS 対照群との DiD を主証拠としています
- **Fabric Apps の表記**: 2026 年 11 月に GA 発表済みですが、ポータルの UI・設定表記には Preview が残っています

---

## トラブルシューティング

<details>
<summary><b>🔧 よくあるエラーと対処法（クリックして展開）</b></summary>

| 症状 | 対処 |
|---|---|
| **Rayfin のデプロイで 403** | テナント設定で `Fabric Apps` が Enabled になっているか再確認してください |
| **`TooManyRequestsForCapacity`（HTTP 430）** | F2 では Spark の同時実行枠が小さいため、監視ハブで実行中・待機ジョブをキャンセルし、未使用の Notebook タブを閉じてください / Notebook とレポート更新を同時に走らせないでください |
| **Notebook で `No default context found`** | 付ける Lakehouse は「型: Lakehouse」の方を選んでください（同名で SQL 分析エンドポイント＝Warehouse 型も並びます） / 📌ピン留めで既定化します |
| **日次集計が 1 日ズレる / 突合が合わない** | CSV を `Asia/Tokyo` 明示でパースしたか、日次キーが `event_date_jst` で統一されているか確認してください |
| **UDF Publish 後に古いまま / 構文エラー** | Publish 後 2 分のクールダウン中は反映されません / 入力引数が `snake_case` だと「構文エラー」で弾かれるため `camelCase` にしてください |
| **SQL DB の変更が Lakehouse に見えない** | ミラーは最短 15 秒〜で SLA はありません / 15 分の無操作で DB が自動一時停止するとミラーも止まるためクエリを流して起こしてください / `sys.dm_change_feed_errors` も確認してください |
| **Power BI の数字が承認しても変わらない** | DirectQuery のビジュアルか確認してください / インポート側は再読み込みまで反映されないため即時確認は DirectQuery 側で行います |
| **SQL database が作れない** | 試用版の上限は 3 個です / 削除した DB と同名では再作成できないため別名で作成してください |
| **Spark セッションが起動しない** | 初回および F2 では数分かかるのが通常です / エラーでなく待機中であれば様子を見てください |

</details>

---

## 出典

- **データ**: Zenn × Microsoft Fabric 記事投稿コンテスト ダミーデータ（Contoso Coffee v1.0.0、日本マイクロソフト株式会社、CC BY 4.0） — [公式コンテストページ](https://zenn.dev/contests/microsoft-fabric-2026) から取得できます
- **コード・ドキュメント**: MIT License（ダミーデータ自体の再配布は含みません）
- **参考文献**: Cinelli & Hazlett (2020) / Rambachan & Roth (2023) / Manski (1990) / [Microsoft Fabric 公式ドキュメント](https://learn.microsoft.com/fabric/)
