# Power BI レポート構築ガイド

> [!NOTE]
> レポートの `.pbix` ファイルは、インポートしたデータのキャッシュと接続先情報を含むためリポジトリに同梱していません  
> このガイドの手順に沿って Power BI Desktop から 2 ページ構成（事件の全体像 / 補償ケース）を構築してください

**接続先サーバー（Step 1・Step 2 共通）:**  
`<自分の Lakehouse の SQL 分析エンドポイント>`  
（Lakehouse 画面右上の `… → 設定` または SQL 分析エンドポイントの接続文字列からコピーしてください）

---

## Step 1: Lakehouse をインポート

1. **データ取得 → SQL Server** を開きます
2. サーバー欄に上記の接続文字列を貼り付けて **OK** を押します
3. ナビゲーターで **`contoso_lh → app_events_unified`** にチェックを入れて **読み込み** ます

## Step 2: 補償 DB を DirectQuery で追加

1. **データ取得 → SQL Server** → 同じサーバー欄を入力して **OK** を押します
2. ナビゲーターで **`contoso_comp_db`** の 3 テーブルにチェックを入れます:
   - `compensation_actions`
   - `app_incidents`
   - `compensation_audit_log`
3. 読み込み方法で **DirectQuery** を選択します
4. 複合モデルの確認ダイアログが表示されたら **OK** を押します

---

## Step 3: メジャーを作成します（計 11 個）

対象テーブルを右クリック → **新しいメジャー** を選び、以下を 1 個ずつ貼り付けて Enter してください

### `app_events_unified`（4 個）

```dax
購入イベント数 = CALCULATE(COUNTROWS(app_events_unified), app_events_unified[event_name] = "purchase", app_events_unified[schema_ver] IN {"v4", "v5"})
```

```dax
エラー数 = CALCULATE(COUNTROWS(app_events_unified), app_events_unified[event_name] = "error", app_events_unified[schema_ver] IN {"v4", "v5"})
```

```dax
購入（表示） = FORMAT([購入イベント数], "#,0")
```

```dax
エラー（表示） = FORMAT([エラー数], "#,0")
```

### `compensation_actions`（7 個）

```dax
被害ケース数 = COUNTROWS(compensation_actions)
```

```dax
未復帰ケース数 = CALCULATE(COUNTROWS(compensation_actions), compensation_actions[victim_tier] = "TIER1_UNRECOVERED")
```

```dax
未対応ケース数 = CALCULATE(COUNTROWS(compensation_actions), compensation_actions[action_status] = "PENDING")
```

```dax
未復帰・未対応ケース数 = CALCULATE(COUNTROWS(compensation_actions), compensation_actions[victim_tier] = "TIER1_UNRECOVERED", compensation_actions[action_status] = "PENDING")
```

```dax
被害（表示） = FORMAT([被害ケース数], "#,0")
```

```dax
未復帰（表示） = FORMAT([未復帰ケース数], "#,0")
```

```dax
未復帰・未対応（表示） = FORMAT([未復帰・未対応ケース数], "#,0")
```

---

## Step 4: ページ 1「事件の全体像」

| ビジュアル | 設定 | 期待値 / 補足 |
|---|---|---|
| **折れ線グラフ** | X軸: `event_date_jst`（日付そのもの、階層にしません）<br>Y軸: `購入イベント数`<br>凡例: `platform` | フィルターで `event_name=purchase` は不要です（メジャー側で絞り込み済みです） |
| **カード 3 枚** | `購入（表示）` / `エラー（表示）` / `被害（表示）` | **2,270 / 110 / 42**（「（表示）」版は `2K` のような略表示になりません） |

## Step 5: ページ 2「補償ケース」

| ビジュアル | 設定 | 期待値 / 補足 |
|---|---|---|
| **テーブル** | `compensation_actions` の列をこの順で配置します:<br>`case_id` / `victim_tier` / `action_status` / `identity_type` / `identity_key` / `error_count` / `estimated_loss_jpy` / `delivery_channel` / `updated_at` | 一覧確認用です |
| **棒グラフ** | 軸: `victim_tier` / 値: `被害ケース数` | Tier 別件数（13 / 10 / 19）です |
| **カード 2 枚** | `被害（表示）` / `未復帰・未対応（表示）` | **42 / 13**（承認すると DirectQuery 経由でその場で減ります / 残件数カードは必ず `PENDING` 条件つきのメジャーを使ってください） |

## Step 6: 保存
- 任意のファイル名（例: `contoso-report.pbix`）で保存してください（リポジトリには含めません）
- 記事・発表用のプレビューは、完成したレポートのスクリーンショットまたは GIF を使用してください
