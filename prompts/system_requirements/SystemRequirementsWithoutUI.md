# 📘 システム要件（画面なしアプリケーション）

このファイルは、**画面を持たない**バックエンド・APIサービス向けのシステム要件テンプレートです。  
`prompts/business_requirements/BusinessPrompt.md` から動的に読み込まれ、AI によるコード生成のベースとして利用されます。開発者が手動で編集する必要はありません。
以下の要件に基づき、クラスベース構成かつ バックエンド・APIサービス向けのシステムを生成し、GitHub Actions を用いて Google Cloud Run に自動デプロイされる構成としてください。

---

## 🖥️ アプリ種別
- UI不要の RESTful API またはバッチ処理サービス  
- **FastAPI**（推奨）または **Flask**  
- 用途例：データ提供API、Webhook受信、バッチジョブ、マイクロサービス

---

## 🧪 開発環境
- **Python**：3.11.x  
- **APIフレームワーク**：FastAPI 0.95.x 以上（または Flask 3.x）  
- **起動コマンド**：
  ```bash
  # ローカル開発（FastAPI の場合）
  uvicorn app.main:app --host 0.0.0.0 --port 8080 --reload

---

## 🔐 機密情報の配置ルール（ローカル開発時）

サービスアカウントの JSON キーや外部APIトークンなどの**機密情報ファイル**は、ローカル開発時には以下のルールに従って `config/.secrets/` ディレクトリに保存してください：

- `.gitignore` によりこのフォルダは Git 管理から除外されており、誤って GitHub にアップロードされないよう保護されています。

#### 保存場所の例（ローカル開発用）：
- `config/.secrets/gcp-service-account.json`
- `config/.secrets/github-token.env`

#### NG例（やってはいけない）：
- `app/` や `/`（ルートディレクトリ）に `credentials.json` を置くこと
- Git 管理下にあるディレクトリに機密ファイルを保存すること

#### 使用方法の補足：
- 本番環境では GCP Secret Manager を使用すること（`app/utils/secret_manager.py` を通じて取得）
- ローカルでは `.env` または `config/.secrets/` に保存されたファイルを `secret_manager.py` で読み取る構成とすること
- 認証情報をコード内に直接ハードコードするのは避け、**ファイルまたは環境変数経由で読み込むこと**

> セキュリティと構造の一貫性を保つため、必ずこのルールに従ってファイル構成とコード設計を行ってください。

---

## 🔐 Secret Manager & 認証管理

### 環境別認証情報管理

このアプリケーションでは、**環境変数 `ENVIRONMENT` の値に基づいて**、認証情報の取得方法を自動的に切り替えます。

#### ローカル環境での実行時（`ENVIRONMENT=development`）
- `.env` ファイルの `ENVIRONMENT` 変数をもとに値を読み込みます
- `app/utils/secret_manager.py` の `get_multiple_secrets()` 関数が `.env` ファイルを参照
- 認証情報は 用途に応じて異なる環境変数（例: GOOGLE_APPLICATION_CREDENTIALS や GOOGLE_BQ_CREDENTIALS） に自動展開されます。
- 認証情報は以下の優先順位で取得：
  1. 環境変数（例: GOOGLE_APPLICATION_CREDENTIALS）で直接指定されたパス
  2. *_BASE64 の Base64文字列（自動デコード → 一時ファイル化）
  3. 環境変数に埋め込まれた JSON 文字列（→ 一時ファイル化）
  4. ファイルパスとして指定されたローカルファイル（相対パスもOK）
  5. `.env` 内の個別キー群（PROJECT_ID / PRIVATE_KEY など）から構築（フォールバック）

#### 本番環境（`ENVIRONMENT=production` かつ Cloud Run上）
- **Google Cloud Secret Manager** を経由して認証情報を取得します。
- `app/utils/secret_manager.py` を使って Secret Manager からすべてのキーを一括取得・環境変数へ展開します。
- Cloud Run のメタデータサービスからプロジェクトIDを自動取得します。
- Secret Manager内のシークレットは以下の形式をサポート：
  - **JSON形式**：`{"PROJECT_ID": "my-project", "API_KEY": "xxx", "GOOGLE_BQ_CREDENTIALS_BASE64": "base64..."}`
  - **キー=値形式**：`PROJECT_ID=my-project\nAPI_KEY=xxx\nGOOGLE_APPLICATION_CREDENTIALS_BASE64=...`
展開された認証情報は、自動的に適切な環境変数（例: GOOGLE_APPLICATION_CREDENTIALS, GOOGLE_BQ_CREDENTIALS）に設定されます。
---

## 🚀 デプロイ方式（必須）
・CI/CD パイプライン：GitHub Actions
・本番環境：Google Cloud Run（Docker コンテナ利用）
・環境変数管理：
　・.env.template → .env をローカル生成
　・GitHub Secrets 経由で本番用変数を注入
・GitHub Actions ワークフロー要件（.github/workflows/deploy.yml）：
　・main ブランチへの push で自動ビルド・デプロイ
　・Google Artifact Registry に Docker イメージを push
　・Cloud Run に対してイメージを自動更新・公開
　・Secret例：GCP_PROJECT_ID, SERVICE_NAME, REGION, GCP_SA_KEY_JSON

---

## ファイル定義
以下のフォルダ構成をベースに、REST API アーキテクチャに準拠した、クラスベースで整理されたアプリケーションを構築してください。

app ディレクトリ配下には、責務ごとに適切な Python クラス・モジュール・フォルダを自由に設計し、REST API 開発におけるベストプラクティス（例：FastAPI や Flask を用いた Clean Architecture や MVC） に基づく構成を採用してください。

エンドポイント（ルーティング）は明確に分離し、routes や controllers ディレクトリで管理

ビジネスロジックは services、データアクセス層は repositories で抽象化

モデルやスキーマ定義（Pydanticモデルなど）は models または schemas ディレクトリに整理

アプリケーション起動用のエントリーポイント（例：main.py）を適切に配置

DI（依存性注入）、エラーハンドリング、バリデーションも含めて設計

以下のような構成例も参考にしてください：

```
├── .devcontainer/
│   └── devcontainer.json
│   └── Dockerfile.devcontainer    # VSCode DevContainer用
├── .github/
│   └── workflows/deploy.yml　編集不可
├── app/
│   ├── main.py
│   └── utils/
│       ├── __init__.py　編集不可
│       └── secret_manager.py　編集不可
├── config/
│   ├── .env
│   └── .env.template
│   └── .secrets/         # クレデンシャル・秘密鍵・APIキーを格納（Gitに含まれない）
├── docker/
│   ├── Dockerfile        # 本番用
│   └── Dockerfile.dev    # 開発用
├── docs/
│   ├── deploy_workflow_manual_cloudshell.md　編集不可
│   ├── README.md　編集不可
│   └── SETUP_RANCHER_DESKTOP.md　編集不可
├── prompts/
│   ├── app_prompt.txt
│   ├── business_requirements/
│   │   ├── BusinessPrompt.md　編集不可
│   │   ├── BusinessPrompt.template.md　編集不可
│   ├── prompt_generation/
│   │   ├── generate_app_prompt.py　編集不可
│   └── system_requirements/
│   │   ├── SystemRequirementsWithoutUI.md　編集不可
│   │   ├── SystemRequirementsWithUI.md　編集不可
├── scripts/
│   ├── generate_all.sh　編集不可
│   ├── init_cloudshell.sh　編集不可
│   ├── init-gcp-and-gh.sh　編集不可
│   ├── run_env.sh　編集不可
│   ├── run_prompts.sh　編集不可
│   └── update_venv_cloudshell.sh　編集不可
├── tests/
└── requirements.txt
```

- app フォルダ以外は固定のフォルダ構成で考えてください。
　- 編集不可の部分はファイル作成しないでください。

- 以下のファイルはすでに作成済みのため。生成AIでは作成しないでください。
　・app/utils/secret_manager.py
　・.gitignore
　・prompts/business_requirements/BusinessPrompt.md
　・prompts/business_requirements/BusinessPrompt.template.md
　・prompts/prompt_generation/generate_app_prompt.py
　・prompts/system_requirements/SystemRequirementsWithoutUI.md
　・prompts/system_requirements/SystemRequirementsWithUI.md
　・scripts/generate_all.sh
　・scripts/init_cloudshell.sh
　・scripts/init-gcp-and-gh.sh
　・scripts/run_env.sh
　・scripts/run_prompts.sh
　・scripts/update_venv_cloudshell.sh
　・.github/workflows/deploy.yml
　・config/.env.template
　・devcontainer/devcontainer.json
　・devcontainer/Dockerfile.devcontainer

- 以下のファイルと同じ名前のファイルは上書きする
　・requirements.txt
　・docs/README.md
　・main.py

- 生成したファイルは各ファイルに分けてファイル名は上記のファイル構成に従って作成して

以下の構成でディレクトリとファイルを作成してください：

- `.devcontainer/` に VSCode 用の Dev Container 設定
- `app/` に Web アプリ（Flask または FastAPI）
- `app/utils/secret_manager.py` に Secret Manager 対応関数
- `docker/` に Dockerfile（開発／本番）
- `.github/workflows/` に GitHub Actions 用の deploy.yml
- `config/` に `.env.template` および `.secrets/`
- `scripts/` に自動セットアップスクリプト
- `requirements.txt` はプロジェクトルートに配置


それぞれのファイルには適切な初期内容を記述してください。

Dockerfileの定義を生成してください。
開発・本番・エディタ（VSCode）用途に応じて、以下のルールに従って Dockerfile を作成してください。
- **本番用 Dockerfile（`docker/Dockerfile`）**
  - 最上部に必ず `FROM python:3.11-slim` を記載してください。
  - 必要に応じて `COPY`, `RUN`, `WORKDIR`, `CMD` などを追加してください。
  - この Dockerfile は Cloud Run に自動デプロイされる本番環境で使用されます。

- **開発用 Dockerfile（Cloud Shell / CLI 開発用：`docker/Dockerfile.dev`）**
  - 本番用 Dockerfile をベースに作成してください。
  - Cloud Shell や Docker CLI 上で利用することを想定し、必要に応じて開発用ツールを追加してください。
  - `WORKDIR` は `/app` を使用し、アプリケーションのすべてのファイルは `COPY` によってイメージ内へ取り込んでください。

- **開発用 Dockerfile（VSCode Dev Container 用：`.devcontainer/Dockerfile.devcontainer`）**

  - このファイルは、VSCode の Dev Container 拡張機能で開発環境を構築するために使用します。
  - 以下は、VSCode 特有のマウント構成に対応した最小構成です。
  - 本番用 Dockerfile の内容（例：`COPY app` や `CMD` など）を、この構成に追加して使用してください。

  **変更禁止項目（VSCode Dev Container の仕様に依存）**
  - `WORKDIR /workspace`
  - `RUN pip install --no-cache-dir -r ../requirements.txt`

  これらは、Dev Container がプロジェクトルートを `/workspace` にマウントする前提で動作します。  
  変更するとパスや依存インストールでエラーになります。

  以下が VSCode 開発環境の最小構成です：

```
# docker/Dockerfile.dev 
FROM python:3.11-slim

# 必要なパッケージをインストール
RUN apt update && \
    apt install -y git curl unzip && \
    apt clean && \
    rm -rf /var/lib/apt/lists/*

COPY requirements.txt .
RUN pip install --no-cache-dir -r ../requirements.txt

WORKDIR /workspace 
```

README.mdの内容を生成してください。

requirements.txtの内容を生成してください。
- 必ず requirements.txt を用意し、全てのPython依存パッケージは requirements.txt 経由でインストールしてください。
- すべての Python パッケージは、必ずバージョンを **厳密に固定**（例: `flask==3.1.1`）してください。
- セキュリティ上の理由から、`setuptools` も明示的に固定してください。
- `setuptools` のバージョンは **必ず `70.0.0` 以上**とし、`setuptools>=70.0.0` のように固定してください。

以上でシステム構築のためのプログラムを生成してください。