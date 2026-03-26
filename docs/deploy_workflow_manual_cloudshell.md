# 非エンジニア向け Cloud Run 自動デプロイマニュアル（Cloud Shell対応）

〜 テンプレートからアプリ公開までを10ステップでガイド 〜

---

## ✅ このマニュアルでできること

このマニュアルでは、誰でも簡単に生成AIを使ってWebアプリを作り、Cloud Run（本番環境）に公開できるようになります。以下のことができるようになります：

* GitHubのテンプレートから新しいアプリの元を作成
* Cloud Shell（GCPの開発環境）で編集・実行
* 生成AIにアプリコードを自動で作ってもらう
* Google Cloud上に自動で公開（デプロイ）する

---

## 🚩 全体の流れ

※詳細は「シチズン開発テンプレート作業フロー.pptx」を参照

1. GitHub テンプレートから新規リポジトリ作成
2. GitHub Teamにリポジトリを追加
3. Cloud Shell でリポジトリを開く
4. 初期セットアップのスクリプトを実行
5. BusinessPrompt.md（ビジネス要件） に要件を書く
6. アプリ生成用スクリプトの実行 または .env のみ生成
7. 各種生成AI にプロンプトを渡してコード生成
8. main.py を実行し、アプリを確認
9. GitHub に Push・Pull Request・マージで Cloud Run にデプロイ
10. Google Cloud 初期設定（必要に応じて）とアクセス確認

---

## ステップ1：GitHub テンプレートからリポジトリの作成

> 既にリポジトリの作成とTeamsを作成済みの場合は「ステップ3」からスタート。

1. テンプレート（`https://github.com/hcgooday-citizen/citizen-dev-template`）にアクセス
2. **Use this template** → **Create a new repository**
3. 「リポジトリ名」を入力し、**Private** を選択 → **Create repository**
4. 作成完了画面が表示されればOK

**メモ：**

* 部署内で1人がステップ1を実施すれば、他のメンバーは clone するだけでOK
* リポジトリは1システムにつき1つ

---

## ステップ2：GitHub Teamにリポジトリを追加

チームメンバーがアクセスできるよう、作成したリポジトリをTeamに追加します。

1. GitHub組織（`https://github.com/hcgooday-citizen`）を開く
2. 上部 **Teams** タブ → 自部署のチームを選択（例：`Chain-of-Champs`）

   * ※必ず **Citizen-Dev 以外** のチームを選択
3. **Repositories** タブ → **Add repository**
4. 作成したリポジトリ名を検索・選択 → **Add repository to team**
5. **アクセス権限：Write（閲覧・編集・Push可）** を選択（必須）

**メモ：**

* チームが存在しない / Teamsタブが見えない → システム部へ依頼

---

## ステップ3：Cloud Shell でリポジトリを開く

**目的**：Cloud Shell（Web開発環境）でチームのアプリを扱えるようにする。

### GitHub との接続方針

* すでに **SSH設定済み**：→ 「リポジトリを clone する」へ
* まだ **SSH未設定（初回）**：→ 以下の初期設定を実施してから clone へ

### 事前準備：GitHub SSH 接続の初期設定（初回のみ）

1. Cloud Shell を開く：[https://shell.cloud.google.com/?pli=1\&show=ide%2Cterminal](https://shell.cloud.google.com/?pli=1&show=ide%2Cterminal)
2. SSHフォルダを作成し、権限設定

    ```bash
    mkdir -p ~/.ssh
    chmod 700 ~/.ssh
    cd ~/.ssh
    ```

3. SSH鍵を作成（メールは自分のGitHubアカウントのもの：`@gooday.co.jp`）

    ```bash
    ssh-keygen -t ed25519 -C "your_email@example.com"
    # 以降の質問は Enter でOK
    ```

4. SSH設定ファイル（config）を作成

    ```bash
    cat <<EOF > config
    Host github.com
      HostName github.com
      User git
      IdentityFile ~/.ssh/id_ed25519
      IdentitiesOnly yes
    EOF
    ```

5. パーミッション調整

    ```bash
    chmod 600 id_ed25519
    ls -l id_ed25519  # -rw------- ... ならOK
    ```

6. 公開鍵を GitHub に登録

    ```bash
    cat id_ed25519.pub
    ```

    表示された1行（`ssh-ed25519 ...`）をコピー → GitHub **Settings** → **SSH and GPG keys** → **New SSH key** → 貼り付け → **Add SSH key**。

7. 接続テスト

    ```bash
    ssh -T git@github.com
    # 初回のみ: "Are you sure you want to continue connecting (yes/no)?" → yes
    # 成功例: "Hi <your-username>! You've successfully authenticated, but GitHub does not provide shell access."
    ```

    > 失敗例：`Permission denied` / `Authentication failed` → 公開鍵登録を再確認

### リポジトリを clone する

1. Cloud Shell を開く（上記リンク）→ Editor と Terminal を起動
2. 任意の作業ディレクトリを用意

    ```bash
    mkdir ~/your-folder-name
    cd ~/your-folder-name
    # ホームへ戻る: cd
    ```

3. GitHub の **SSH** URL をコピー（例：`git@github.com:hcgooday-citizen/your-repo.git`）
4. clone 実行

    ```bash
    git clone git@github.com:hcgooday-citizen/your-repo.git
    cd your-repo
    ```

5. **main** から作業ブランチを作成

    ```bash
    git branch            # main にいるか確認
    # main でなければ
    git checkout main
    git pull origin main
    # 新規作業ブランチ
    git checkout -b feature/your-feature-name
    ```

    > 命名例：`feature/<担当名>-<機能名>-<目的>` 例：`feature/yoihidekita/all/init`

**禁止**：main ブランチへ直接 push

### Git ユーザー情報を設定（初回のみ）

```bash
git config --global user.name "your-username"
git config --global user.email "your.email@gooday.co.jp"
# 確認
git config --global --list
```

---

## ステップ4：初期セットアップスクリプトを実行

以下を1回だけ実行：

```bash
bash scripts/init_cloudshell.sh
```

**このスクリプトが行うこと：**

* Python 仮想環境（venv）作成
* `requirements.txt` による依存インストール
* `.bashrc` へ venv 自動有効化の設定

> `.venv` ＝ アプリ専用の仮想環境（ツールの分離）

---

## ステップ5：BusinessPrompt.md を記入

* 最初にプロンプトを作成する人（通常1名）が実施
* 他メンバーは **ステップ6-B** で `.env` を準備してから **ステップ7** 以降へ
* 作ったアプリが意図と異なる場合は **ステップ5〜7** を反復

### MyGPT で作成する場合

* 対象：`prompts/business_requirements/BusinessPrompt.md`
* **ACCESS\_MEMBERS** を設定してアクセス制限を行う

  * ドメイン：`gooday.co.jp`
  * アドレス指定：`xxx@gooday.co.jp,yyy@gooday.co.jp`

### 手動で記入する場合（記入例）

```md
## 1. UIあり or なし（必須）
UIあり: true

## 2. 業務概要（必須）
商品の情報を検索して分類結果を表示する

## 3. 入力項目（任意）
商品コード

## 4. 出力項目（任意）
分類カテゴリ（例：文房具、家電）

## 5. 業務ルール（任意）

## 6. 環境変数（必須）
PROJECT_ID=citizen-dev-poc
REGION=asia-northeast1
SERVICE_NAME=product-analyzer
ACCESS_MEMBERS=user@example.com
```

> `.env` の生成は **ステップ6** で実施。`ACCESS_MEMBERS` の設定を必ず行う。

---

## ステップ6：アプリ生成 or `.env` のみ生成

* **6-A：アプリ生成（初回作成者）**
* **6-B：環境変数の追記方法（共通）**
* **6-C：`.env` のみ生成（他メンバー）**
* **6-D：サービスアカウントJSONのアップロード（必要時）**

### 6-A：アプリ生成用スクリプトの実行（初回）

```bash
bash scripts/generate_all.sh
```

生成物：

* `config/.env`
* `prompts/app_prompt.txt`

### 6-B：環境変数の追記方法（共通）

1. `prompts/app_prompt.txt` を開き全体をコピー
2. 生成AIへ「不足している環境変数を設定して」と依頼
3. 回答を `BusinessPrompt.md` の **## 6. 環境変数（必須）** に貼り付け

> 初回作成なら **6-A**、環境変数更新のみなら **6-C** へ

### 6-C：`.env` のみ生成（他メンバー向け）

```bash
bash scripts/run_env.sh
```

* `BusinessPrompt.md` を読み取り `.env` を生成（プロンプトは変更しない）
* 変数を修正する場合は **ステップ5** の **環境変数** も更新

### 6-D：サービスアカウントJSONをアップロード（必要時）

* GCS/BigQuery 等を使う場合、`config/.secrets/` にJSONを **ドラッグ＆ドロップ**
* このフォルダは `.gitignore` によりGit管理対象外

#### `.env` の表示方法（隠しファイルの表示）

1. Cloud Shell Editor 上部 **View** → **Toggle Hidden Files**
2. `config/.env` が表示される

#### 機密情報の取り扱い（重要）

* 機密情報は **必ず** `config/.secrets/` に保存
* 例：サービスアカウントJSON、GitHubトークン、認証付き `.env` など
* `.gitignore` で除外済み：

```gitignore
/config/.secrets/*
```

---

## ステップ7：AI にコードを作成してもらう

* **MyGPT を使う** / **使わない** の2パターン
* MyGPT 利用時は、`scripts/upload_project_to_drive.sh` で zip 作成→ダウンロード→MyGPTへアップロード

### MyGPT とシェルスクリプトで配置する場合

1. `prompts/app_prompt.txt` を MyGPT に送信
2. 返ってきたディレクトリ/ファイル一覧を **スクリプト工房** へ→生成された `program_setup.sh` をダウンロード
3. `scripts/program_setup.sh` としてアップロードし実行

    ```bash
    bash scripts/program_setup.sh
    ```

4. `requirements.txt` が出力されたら仮想環境を更新

    ```bash
    bash scripts/update_venv_cloudshell.sh
    ```

### 手動でコードを配置する場合

* MyGPTの指示に沿ってフォルダ/ファイルを作成し、内容を貼り付け
* `requirements.txt` ありの場合：

```bash
bash scripts/update_venv_cloudshell.sh
```

### MyGPTを使わない場合（ChatGPT等にプロンプトを貼り付け）

1. `prompts/app_prompt.txt` を貼り付けて依頼
2. 出力された **全ファイル** を適切な場所に保存（例：`app/main.py`, `services/` など）
3. `requirements.txt` があれば：

    ```bash
    bash scripts/update_venv_cloudshell.sh
    ```

---

## ステップ8：アプリをテスト

### 方法①：Cloud Shell 上で起動（簡易テスト）

```bash
python3 app/main.py
```

* Cloud Shell 上部 **Webでプレビュー → ポート 8080でプレビュー** を選択
* **注意**：`http://localhost:8080` は使用不可。必ずプレビュー機能を使用

### 方法②：Docker を使ったローカルテスト（本番相当）

**開発用 Dockerfile（ホットリロード等）：**

```bash
# ビルド
docker build -f docker/Dockerfile.dev -t my-dev-app .
# 起動
docker run --env-file config/.env -p 8080:8080 my-dev-app
```

**本番相当 Dockerfile：**

```bash
# ビルド
docker build -f docker/Dockerfile -t my-prod-app .
# 起動
docker run --env-file config/.env -p 8080:8080 my-prod-app
```

> ログやエラーは生成AIへ貼り付けて対処。プレビューはポート8080を使用。

---

## ステップ9：GCP & GitHub 初期設定（初回 or 変更時）

> 先に **GitHub CLI 認証（`gh auth login`）** を実施

```bash
bash scripts/init-gcp-and-gh.sh
```

**自動実行される処理：**

* `.env` の（`PROJECT_ID`, `REGION`, `SERVICE_NAME`, `GOOGLE_APPLICATION_CREDENTIALS` 等）検証
* `GOOGLE_APPLICATION_CREDENTIALS` は **JSON文字列** / **ファイルパス** に対応
* Artifact Registry の作成（存在すれば再利用）
* `.env` の全変数を **GitHub Secrets** に自動登録

**GitHub CLI 認証（初回）：**

```bash
gh auth login
# 対話：GitHub.com / HTTPS / Yes / Login with a web browser
```

ブラウザでコード入力→認証→`Authentication complete` 表示で成功。

> 再認証が必要な場合：`~/.config/gh/` を削除した、`gh auth logout` 実行、トークン無効化等

---

## ステップ10：GitHub に Push & Pull Request

1. 現在のブランチ名を確認

    ```bash
    git branch
    ```

2. 変更をコミット＆プッシュ

    ```bash
    git add .
    git commit -m "feat: AIで生成したアプリを追加"
    git push origin feature/your-feature-name
    ```

3. GitHub で **Pull requests** → **Compare & pull request** → **Create pull request**

4. **Actions** タブでデプロイの進捗を確認（緑＝成功 / 赤＝失敗）

### Cloud Run での確認

* コンソールから対象プロジェクトへ → **サーバーレス → Cloud Run**
* セキュリティタブで **認証が必要 / IAM / IAP** にチェック
* **ポリシーの編集** で Principal に許可メールが設定されているか確認
* ログタブでエラー確認（赤アイコン）→ 生成AIで対処

**アクセス確認：**

* 例：`https://<service>-<hash>.a.run.app`
* 指定Googleアカウントのみアクセス可（その他は 403 Forbidden）
* `ACCESS_MEMBERS` を要確認

---

## ⚙️ 自動デプロイ（GitHub Actions）の流れ（参考）

* Docker イメージをビルド → Artifact Registry へ push
* `.env` を `env.yaml`（Actions用）に変換
* `gcloud run deploy` で Cloud Run へデプロイ
* IAP を有効化し、指定ユーザーにアクセス権を付与

---

## 📝 コミットメッセージのタグ一覧（参考）

* `feat`: 新機能の追加
* `fix`: バグ修正
* `docs`: ドキュメントの変更
* `style`: フォーマット調整（非機能）
* `refactor`: リファクタ（機能変更なし）
* `test`: テストコード追加・修正
* `chore`: ビルド・CI設定など
* `perf`: パフォーマンス改善
* `revert`: コミットの取り消し

---

## ✅ やってよいこと／❌ やってはいけないこと

**やってよいこと：**

* `BusinessPrompt.md` を編集
* スクリプトで `.env` を生成
* Pull Request を作成
* コードをレビューしてマージ

**やってはいけないこと：**

* `.env` を編集したあとに反映せず放置
* `.github/workflows` を直接変更
* `main` に直接 push
* AIコードを無確認で反映

---

## ⚠️ よくある注意点

* `.env` を編集したら **必ず** Secrets 再登録：

```bash
bash scripts/init-gcp-and-gh.sh
```

* `requirements.txt` を変えたら仮想環境を更新：

```bash
bash scripts/update_venv_cloudshell.sh
```

---

## 補足（任意）— Codexで小修正（Web版／IDE版）

* **Codex（IDE版／Cloud Shell Editor 拡張）**  ー Cloud Shell 上で **適用前プレビュー → 適用 → テスト** まで一気通貫  
  ➡︎ 【推奨】[手順（社内Doc）](https://docs.google.com/document/d/1VfuFo8PYlPCifuh6pCaFinTkjnVavyxwhZOKio1pmBw/edit?tab=t.0)

* **Codex（Web版／ChatGPT）**  ー 小さな改修案の作成、説明生成、Draft PR 作成  
  ➡︎ [手順（社内Doc）](https://docs.google.com/document/d/1RQ8lYSbD8oODkCae8_T-S12eAFv51RKxzbZRakg6084/edit?tab=t.0#heading=h.s73iamr5fk26)

* 使い方は社内ドキュメントを参照

---

以上。
