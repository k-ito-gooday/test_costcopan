# Codex Quickstart

**目的**：Codex を使って安全に小さな改修を提案し、Draft PR→レビューまで進める最短手順。

**[詳細手順](https://docs.google.com/document/d/1RQ8lYSbD8oODkCae8_T-S12eAFv51RKxzbZRakg6084/edit?tab=t.0#heading=h.s73iamr5fk26)**：社内 Google Docs（スクリーンショット付き）

---

## 前提

* ChatGPT の Team ワークスペースで Codex が有効
* GitHub 組織: [`hcgooday-citizen`](https://github.com/hcgooday-citizen)
* 対象リポジトリ: hcgooday-citizen/<部署リポジトリ名>（Private）
* Cloud Shell 初期セットアップ済み

```bash
bash scripts/update_venv_cloudshell.sh
```

* Reviewer（標準）：`@gdynishida` または `@hana-sakamoto`
* 最小権限の原則：Codex連携は **Only select repositories** で対象リポのみを追加

---

## 1) 環境を作成（1リポジトリ単位）

1. ChatGPT 左メニュー **Codex** → 右上 **設定** → **環境** を開く
2. **GitHub 組織**: `hcgooday-citizen` を選択
3. **Repository access** は **Only select repositories** にし、`hcgooday-citizen/<部署リポジトリ名>` だけ追加
4. 共有範囲は **ワークスペース共有** を推奨
5. 作成後 **これを使用する** を選択

> 困ったら：Doc の「2-2. 新しく環境を作る（手順）」のスクショ付き解説を参照。

---

## 2) ブランチを用意

```bash
git fetch origin
git checkout main
git pull
git checkout -b feature/your-feature-name
git push -u origin feature/your-feature-name
```

---

## 3) Codex で環境・ブランチを選択

* **リポジトリ**: `hcgooday-citizen/<部署リポジトリ名>`
* **ブランチ**: `feature/your-feature-name`
* **生成案の数**: 1（Code は原則 1）

---

## 4) 疎通確認（Ask）

入力欄に貼り付け：

> このリポジトリの目的と主要フォルダを、100字で要約してください。

→ 要約が返り、画面下「タスク」に 1 件追加されれば OK。

---

## 5) 小さな改修（Code）

### 例（方針が未定のとき）

> リポジトリから「小さくて安全に直せる Python の改善候補」を 1 つだけ提案してください。
> 条件: 変更は 50 行以内／既存挙動は維持。
> 出力: 対象ファイルと関数、現状の問題、提案内容、影響範囲、最小テスト方針（正常1・異常1）。
> 日本語で回答してください。

### 例（対象が決まっているとき）

> `<target-file.py>` の `<function_name>` 関数を対象に、
1.入力バリデーション、2.ドキュストリング、3.型ヒント を追加する計画を提示してください。
> 変更は 50 行以内／既存挙動は維持。影響範囲と最小テスト方針も。
> 日本語で回答してください。

---

## 6) Draft PR → Cloud Shell で確認

1. Codex 右上 **下書き PR を作成**
2. PR 画面で **作業ブランチ名** を控える
3. Cloud Shell で取得＆テスト

```bash
git fetch origin
git checkout -b "<作業ブランチ名>" "origin/<作業ブランチ名>"

# 依存の反映（requirements.txt更新時）
bash scripts/update_venv_cloudshell.sh

# 自動テスト（ある場合）
PYTHONPATH=. pytest -vv tests

# アプリ起動テスト（例）
PYTHONPATH=. python3 app/main.py
```

修正が必要ならそのまま同ブランチで調整→ push：

```bash
git add -A && git commit -m "Fix after Cloud Shell test" && git push
```

---

## 7) レビューへ（Ready for review）

* PR 画面の Checks 付近にある **Ready for review** をクリック
* Reviewer が自動付与されていなければ `@gdynishida` または `@hana-sakamoto` を追加

---

## トラブルシュート（要点）

* **リポジトリが選べない** → GitHub アプリの Repository access を **Only select repositories** にして `<部署リポジトリ名>` を追加
* **差分が広い** → 対象を関数レベルに限定。外部依存の追加は避ける
* **テスト失敗** → Codex に再実行依頼 or Cloud Shell で修正→ push
* **Ready for review が見つからない** → PR の Checks ブロック右端を確認

---

> 詳細手順（スクリーンショット付き）は必ず [Docs を参照](https://docs.google.com/document/d/1RQ8lYSbD8oODkCae8_T-S12eAFv51RKxzbZRakg6084/edit?tab=t.0#heading=h.s73iamr5fk26)
