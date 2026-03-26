# API設計書運用

## 設計書の自動生成（FastAPI のみ）

FastAPI を採用している場合、以下のコマンドで Swagger UI（HTML）を `docs/api` 配下に自動生成できます。

```bash
python -m tools.generate_api_docs --app app.main:app --output docs/api
```

- `docs/api/index.html`: FastAPI から抽出した OpenAPI スキーマを埋め込んだ Swagger UI（公式CDN利用）
- FastAPI が導入されていない、または指定オブジェクトが FastAPI でない場合はスクリプト側でスキップします。

CI 運用

- `.github/workflows/pr-check.yml` が PR / main いずれの実行でも `docs/api` を GitHub Actions の Artifact としてアップロードします。ワークフロー完了後に「Artifacts」からダウンロードし、ローカルで展開すればそのままブラウザで閲覧できます。

---

## 設計書の自動保存（Google Drive）

`main` ブランチへ push された際に `.github/workflows/design-doc-drive-upload.yml` が実行され、生成済みの設計書（`docs/api/index.html`）を Google Drive に自動保存します。

フロー概要

- `docs/api/index.html` を生成
- 直前コミットとハッシュを比較し、差分がある場合のみアップロード
- 保存先は `DRIVE_ROOT_ID/チーム名/リポジトリ名` の配下
- チーム名が取得できない場合は `その他` 配下に保存

事前設定（GitHub Actions）

- Variables
  - `DRIVE_ROOT_ID`（Drive のルートフォルダ ID）
- Secrets
  - `WIF_PROVIDER_DRIVE_UPDATE` / `WIF_SA_DRIVE_UPDATE`（Workload Identity Federation 用）
  - `GH_TEAM_TOKEN`（`read:org` 権限付き）

手動実行（ローカル）

```bash
python -m tools.upload_design_doc_to_drive --file docs/api/index.html --drive-root-id <DRIVE_ROOT_ID>
```
