# comp-ops-app（Fabric Apps / Rayfin プロジェクト）

補償ケースの一覧を Fabric SQL database `contoso_comp_db` から読み（Rayfin コネクタ）、承認は **`Rayfin Functions → Fabric UDF`** の単一経路で書き戻す運用アプリです

## 構成

| パス | 役割 |
|---|---|
| [`packages/frontend/`](./packages/frontend/src/App.tsx) | 画面（React + Vite） / `src/App.tsx` が補償ケース運用画面です |
| [`packages/functions/`](./packages/functions/src/function_app.ts) | Rayfin Functions / `approveCompensation` が Fabric トークンで UDF を REST 呼び出しします |
| [`packages/data/`](./packages/data/src/index.ts) | データサービス（本プロジェクトでは無効です） |
| [`packages/shared/`](./packages/shared/src/index.ts) | 共有型定義 |
| [`rayfin/rayfin.yml`](./rayfin/rayfin.yml) | サービス構成（`auth` / `staticHosting` / `functions` / `connectors`） |
| [`rayfin/connectors/contoso_comp_db/`](./rayfin/connectors/contoso_comp_db/schema.ts) | SQL DB コネクタのエンティティ定義とスキーマ |

---

## セットアップ

**前提:** Node.js 20 以上（推奨 24） / ワークスペースに `contoso_comp_db`（[`../sql/01_create_tables.sql`](../sql/01_create_tables.sql) 適用済み）と UDF `udf_compensation`（[`../udf/approve_compensation.py`](../udf/approve_compensation.py) 公開済み）が存在している必要があります

```powershell
npm install
npm approve-scripts esbuild @swc/core keytar protobufjs @azure/msal-node-extensions
npx rayfin login
npx rayfin up
```

> [!WARNING]
> `rayfin/connectors/contoso_comp_db/schema.ts` はコネクタ追加時に自動生成されるため、`npx rayfin connector add` を再実行するとプレースホルダに戻ります  
> あわせて、再生成直後はコネクタとエンティティの `operations` がフル権限（`create` / `update` / `delete`）に戻るため、**必ず `read` のみに絞り直してからデプロイしてください**（書き込みは `Functions → UDF` の単一経路だけが正です）

---

## プレースホルダ置換一覧

公開用に環境固有の識別子はプレースホルダへ置き換えています  
自環境でデプロイする前に、以下の箇所を実値へ戻してください

| ファイル | プレースホルダ | 置き換え内容 |
|---|---|---|
| [`packages/functions/src/function_app.ts`](./packages/functions/src/function_app.ts) | `<YOUR_WORKSPACE_ID>` / `<YOUR_UDF_ITEM_ID>` | Fabric ワークスペース ID / UDF アイテム ID |
| [`rayfin/rayfin.yml`](./rayfin/rayfin.yml) | `<YOUR_WORKSPACE_ID>` / `<YOUR_SQL_DB_ITEM_ID>` / `<your-app-host>` | ワークスペース ID / SQL DB アイテム ID / アプリホスト名 |
| [`rayfin/connectors/contoso_comp_db/metadata.json`](./rayfin/connectors/contoso_comp_db/metadata.json) | `<your-sql-database-endpoint>` | SQL Database エンドポイント（`rayfin connector add` の再生成で実値になります） |

<details>
<summary><b>公開用に除外・加工したファイル一覧</b></summary>

- `node_modules/`、`.agents/`（AI エージェント用スキル一式と `AGENTS.md` / `.mcp.json`）、`scripts/`（テンプレート側のテスト基盤）は除外しました
- `rayfin/.env`、`packages/frontend/.env.local`、`packages/functions/local.settings.json`、`rayfin/.deployments.json` 等の環境ファイルは除外しました（`npx rayfin up` で再生成されます）
- 環境固有の識別子（ワークスペース ID・アイテム ID・接続先ホスト名・アプリのホスト名）は上記プレースホルダへ置換済みです

</details>
