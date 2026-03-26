# Codex（IDE版）Cloud Shell エディタ Quickstart

**目的**：Cloud Shell エディタ上で Codex CLI（IDE版）を使い始める最短手順。

**[詳細手順（スクリーンショット付き）はこちら](https://docs.google.com/document/d/1VfuFo8PYlPCifuh6pCaFinTkjnVavyxwhZOKio1pmBw/edit?tab=t.0)**

---

## 前提

- Google Cloud Console から **Cloud Shell** を起動し、上部の **「エディタを開く」** で Cloud Shell エディタを開いておく。

---

## 1) 拡張機能をインストール（Cloud Shell エディタ）

1. 左サイドバー **Extensions** を開く  
2. 検索で **“Codex – OpenAI’s coding agent”** を選び **Install**  
3. 初回の確認は **Trust Publisher & Install** を選択  
4. 左サイドバーに **OpenAI（Codex）ロゴ** が出れば導入完了（出ない場合はブラウザをリロード）  

---

## 2) サインイン（Sign in with ChatGPT）

1. 左サイドバーの **OpenAI（Codex）** を開く → **Sign in with ChatGPT** を選択  
2. 「Do you want Code OSS – Cloud Shell to open the external website?」は **Open ではなく Copy** をクリック（Cloud Shell では Open だと失敗）  
3. 別タブで今コピーした **URL を貼り付けて開く**  
4. OpenAI/ChatGPT のログイン画面で認証 → 必要なら **ワンタイムパスワード** を入力  
5. **「ChatGPT を使用して Codex にサインイン」** が出たら **続行** をクリック  
6. ブラウザに **「このサイトにアクセスできません」** と表示されるので、**ページ上部の URL を丸ごとコピー**  
7. Cloud Shell エディタに戻り、**ターミナル**で以下を実行（コピーした URL をそのまま貼る）

    ```bash
    curl -iL 'ここに先ほどコピーしたURLをそのまま貼る'
    ````

8. Codex パネルのオンボーディングは **Next** を進める
9. **Introducing GPT-5-Codex** が表示されたら **Try GPT-5-Codex now** をクリック → サインイン完了

---

## 3) 基本設定（推奨）

- **実行場所**：**Work locally**（Cloud Shell 内で完結）
- **モード**：**Agent**（編集やコマンド実行を都度確認）
- **モデル**：**gpt-5-codex（high）**
- **Auto context**：**ON** を基本（重いと感じたら一時的に OFF）

---

## 4) 画面の見方と入力場所（概要）

- **Codex パネル**：最近のやり取り／実行履歴（**Recent tasks**）が並ぶ
- **チャット入力欄**：パネル下部 “Ask Codex to do anything” に日本語で入力して送信

---

## 5) 補足：AGENTS.md（任意）

プロジェクト直下に **AGENTS.md** を置くと、プロンプトのテンプレ化や参照/除外パス、ツール利用の制御などが可能。必要に応じて追記・編集して活用。

---

## 6) レート制限

5時間あたり平均 30〜150 メッセージ＋週次上限あり（数値は非公開）。  
上限到達時はしばらく時間を置いて再試行。

---

> スクショ付きの詳細は **Google Doc** を参照：
> **[Codex CLI（IDE版）Cloud Shell エディタ利用マニュアル](https://docs.google.com/document/d/1VfuFo8PYlPCifuh6pCaFinTkjnVavyxwhZOKio1pmBw/edit?tab=t.0)**
