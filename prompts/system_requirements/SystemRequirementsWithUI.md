
# 📘 システム要件（WEB画面付きアプリケーション）

このファイルは、Web 画面付きアプリケーションの構築に必要な要件を定義したテンプレートです。  
`prompts/business_requirements/BusinessPrompt.md` から動的に読み込まれ、生成AI によるコード生成の指針として使用されます。開発者が手動で編集する必要はありません。

以下の要件に基づき、クラスベース構成かつ Web UI を含むアプリケーションを生成し、GitHub Actions を用いて Google Cloud Run に自動デプロイされる構成としてください。

---

## 🖥️ アプリ種別

- ユーザーインターフェースを持つ Web アプリケーション
- フレームワークやテンプレートエンジンの選定は生成AIに一任  
  - 例：Flask＋Jinja2、FastAPI＋静的HTML、React/Vue + API構成 など
- 典型的な用途：
  - 業務ダッシュボード
  - 入力フォーム・検索画面
  - データ可視化・分析ツール
  - シミュレーターやインタラクティブUI

---

## 🧪 開発環境

- Python 3.11.x
- Webフレームワーク：Flask または FastAPI
- テンプレートエンジンまたはSPA構成（任意）
- ローカル開発コマンド例：

```bash
flask run --host=0.0.0.0 --port=8080
```

- GCP Secret Manager から認証情報を安全に取得するための `app/utils/secret_manager.py` を使用すること
- ローカルでは `.env` ファイルから読み込み、開発者が容易に動作確認できる構成とする

### 🔧 必須ライブラリのインストール

以下の Python ライブラリをローカル環境または Docker コンテナ内で必ずインストールすること：

```bash
pip install google-cloud-secret-manager python-dotenv
```

- `google-cloud-secret-manager`：GCP Secret Manager API を利用するための公式ライブラリ  
- `python-dotenv`：`.env` ファイルから環境変数を読み込むためのユーティリティ

### 🐳 Docker 利用時のインストール方法

`requirements.txt` に上記ライブラリを記載し、`Dockerfile` に以下を含めること：

```Dockerfile
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
```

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

#### 実装詳細とコード例

```python
# 使用例：環境変数の取得（"config/.env"ファイルが存在しない場合は本番環境）
from dotenv import load_dotenv
load_dotenv(dotenv_path="config/.env")
ENVIRONMENT = os.environ.get('ENVIRONMENT', 'production')

# 使用例：複数の認証情報を一括取得
from app.utils.secret_manager import get_multiple_secrets

# 環境変数ENVIRONMENTに基づいて自動切り替え
secrets = get_multiple_secrets('my-app-secrets')

# 使用例：特定のキーのみを取得
specific_secrets = get_specific_secrets('my-app-secrets', ['PROJECT_ID', 'API_KEY'])

# 使用例：環境変数として自動設定
load_secrets_to_env('my-app-secrets', ['PROJECT_ID', 'REGION'])
```

#### 設定ファイル例

**開発環境用 `.env` ファイル：**
```bash
ENVIRONMENT=development
PROJECT_ID=my-development-project
GOOGLE_APPLICATION_CREDENTIALS=config/.secrets/service-account.json
API_KEY=dev-api-key-123
```

**本番環境用環境変数：**
```bash
ENVIRONMENT=production
SECRET_ID=my-app-secrets  # Secret Manager のシークレット名
GOOGLE_CLOUD_PROJECT=my-production-project
```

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

## 🚀 デプロイ方式（必須）

- CI/CD：GitHub Actions により Cloud Run に自動デプロイ
- Docker コンテナを Google Artifact Registry へ push
- `.env.template` → `.env` をローカル生成
- `.env` → GitHub Secrets に変換（自動スクリプト使用）

---

## 📁 プロジェクト構成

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

---

## ✅ UI要件

- 最低限の UI（検索フォーム、一覧表示など）を含むこと
- モダンJS（React / Vue）も可、テンプレート型でもよい
- バックエンドとの責務分離を行い、保守性と拡張性を担保

---

## 🧠 補足

- `secret_manager.py` は本番環境では Secret Manager、開発時は `.env` からの読み取りに対応する構成とする

Jinja2 は必須ではありません。テンプレートやUI技術は生成AIに最適な形で任せます。
生成結果は、Dockerfile・Cloud Run・GitHub Actions の自動連携が動作する状態で構成されることが前提です。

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

#### Secret Manager関連の必須依存関係
Secret Manager機能を利用するため、以下のライブラリを requirements.txt に **必ず含めること**：

- `google-cloud-secret-manager`：Google Cloud Secret Manager API の公式クライアントライブラリ
- `python-dotenv`：`.env` ファイルから環境変数を読み込むためのユーティリティ
- `requests`：Cloud Run メタデータサービスとの通信で使用

#### requirements.txt 記載例
```txt
# Secret Manager関連（必須）
google-cloud-secret-manager==2.16.4
python-dotenv==1.0.0
requests==2.31.0

# セキュリティ要件
setuptools>=70.0.0

# Webフレームワーク（FastAPI使用の場合の例）
fastapi==0.104.1
uvicorn[standard]==0.24.0
jinja2==3.1.2

# その他の依存関係は用途に応じて追加
```

以上でシステム構築のためのプログラムを生成してください。
