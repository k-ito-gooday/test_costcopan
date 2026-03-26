# 📝 BusinessPrompt.md

このファイルに沿って「UIあり/なし」「業務要件」「環境変数」を記述してください。  
`prompts/prompt_generation/generate_app_prompt.py` 実行時に以下を自動処理します：  
- ① 環境変数セクションを `config/.env` に書き出し  
- ② 業務要件＋該当システム要件＋環境変数 をマージして `prompts/app_prompt.txt` を生成  
---

## 1. UIあり or なし（必須）
## UIあり: true # 画面付きアプリ → 画面付きアプリ（Webインターフェースを持つ）用途に応じて Flask + Jinja2 / FastAPI + HTML / React / Vue 等の構成を生成AIに一任
## UIなし: false # 画面なし API → FastAPI 等

### 「UIあり: true」または「UIなし: false」を記入してください
---

## 2. 業務概要（必須）
## （例）商品コードを入力すると、AIが分類カテゴリを返すダッシュボード

---

## 3. 入力項目（任意）
- 任意で記入：例）商品コード、開始日など  
- 空欄のままにすると、AIが最適な入力仕様を自動判断してコード生成します。

---

## 4. 出力項目（任意）
- 任意で記入：例）分類カテゴリ、該当件数など  
- 空欄のままにすると、AIが最適な出力仕様を自動判断してコード生成します。

---

## 5. 業務ルール（任意）
- 任意で記入：例）存在しないコード→「該当なし」、最新のみ返却など  
- 空欄のままにすると、AIが汎用的な業務ルールを自動判断してコード生成します。

---

## 6. 環境変数（必須）
※ここに書いた `KEY=VALUE` がそのまま `config/.env` に出力されます。
config/.env.templateを参考に設定してください。
## サービスアカウントが必要な場合はシステム部より発行して貰ってください。
## 下記は削除しないでください。
## ```env →削除すると壊れます。
## ```    →削除すると壊れます。
# 最低限の環境変数になるため、必要に応じて追加してください。
# アプリ作成後に再設定が必要なものもあります。
# ACCESS_MEMBERSは下記のルールで設定してください。
# 複数設定する際は,（カンマ）区切り
# group:「アドレス」・・・グループメールの設定
# user:「アドレス」・・・個人のメールアドレス
# domain:「ドメイン」・・・ドメインを設定、基本はgooday.co.jp固定
```env
# 下記の内容を環境変数としてconfig/.env ファイルに作成してください。
# 以下の変数は必須です。値はプロジェクトに応じて修正してください。
# ただし、REGION の値は必ず "asia-northeast1" を指定してください（固定）

PROJECT_ID=（例: citizen-dev-poc）
REGION=asia-northeast1
SERVICE_NAME=（例: bigquery-demo）
ACCESS_MEMBERS=（例: group:cloud-run-user@gooday.co.jp,user:ceo@gooday.co.jp,domain:gooday.co.jp）
ENVIRONMENT=（例: development）

# ※ 必要に応じてここに追加の環境変数を追記してください

```

---

## 7. システム要件呼び出し（編集しないで下さい。）
以下２行をそのまま残してください。  

<<system_requirements/SystemRequirementsWithUI.md>>
<<system_requirements/SystemRequirementsWithoutUI.md>>

- **UIあり: true** の場合 → 上段のみ残す  
- **UIあり: false** の場合 → 下段のみ残す
