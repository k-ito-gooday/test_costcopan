# Rancher Desktop（ランチャーデスクトップ）の使い方

## 1. 【メイン】Qiita記事の「Rancher Desktop の初期設定」までをやればOK！（Windows向け）

このページの内容は、**Windowsユーザー向け**です。下記のQiita記事の「Rancher Desktop の初期設定」までを実施すれば十分です。

- [Qiita: Rancher Desktopのインストールと初期設定（Windows）](https://qiita.com/IoriGunji/items/f2a86ffdc629b6edc549)

> この記事の「Rancher Desktop の初期設定」まで終われば、他の細かい設定や追加作業は不要です。
> 画面イメージや手順で迷った場合も、Qiita記事を参考に進めてください。

---

> **Macの方へ**
>
> Macの場合はQiita記事の手順ではなく、[2-2. インストール方法（Macの方）](#macの方) を参考に進めてください。
> Macでも「dockerd (moby)」の選択やKubernetesの無効化など、初回起動時に必要な設定があります。必ず手順を最後までご確認ください。

---

## 2. 補足情報

### 2-1. Rancher Desktopとは？
- プログラムを動かすための「箱（コンテナ）」を作るアプリです。
- 難しいことは考えず、「このアプリが必要なんだな」と思ってください。

### 2-2. インストール方法
（Qiita記事の手順と重複しますが、念のため補足として記載します）

#### Windowsの方
- https://rancherdesktop.io/ から「Download for Windows」を選び、ダウンロード・インストールしてください。
- インストール後、パソコンを再起動してください。
- WSL2が必要です。インストール時に有効化を促された場合は、画面の指示に従ってください。

#### Macの方

公式ドキュメントも参考にできます → https://docs.rancherdesktop.io/getting-started/installation/

1. 公式サイト（https://rancherdesktop.io/）を開きます。
2. 「Download for macOS (Apple Silicon)」と「Download for macOS (Intel)」の2つのボタンがあります。
   - お使いのMacが「Appleシリコン（M1/M2/M3など）」の場合は「Download for macOS (Apple Silicon)」を選んでください。
   - それ以外（古いMacやIntel製CPUの場合）は「Download for macOS (Intel)」を選んでください。
   - どちらか分からない場合は、画面左上の「（アップルマーク）」→「このMacについて」をクリックし、「チップ」や「プロセッサ」の欄を確認してください。
     - 「Apple M1」「Apple M2」「Apple M3」などと書かれていればApple Siliconです。
     - 「Intel」と書かれていればIntelです。
   - 迷った場合や分からない場合は、必ずサポート担当に聞いてください。
3. ダウンロードしたファイル（.dmg）をダブルクリックし、画面の指示に従ってインストールします。
   - 「アプリケーション」フォルダにドラッグ＆ドロップする画面が出たら、その通りに操作してください。
4. インストールが終わったら、パソコンを再起動してください。
5. 再起動後、Launchpadや「アプリケーション」フォルダから「Rancher Desktop」を起動してください。
6. 初回起動時の設定
   1. 最初に「Container Runtime（コンテナランタイム）」の選択画面が出たら、必ず「dockerd (moby)」を選んでください。
      - デフォルトで「containerd」になっている場合がありますが、必ず「dockerd (moby)」に切り替えてください。
   2. 同じ画面で「Kubernetes（クバネティス）」のチェックが入っている場合は、必ずチェックを外してください。
      - Rancher Desktopの設定画面で「Kubernetes」の項目を探し、オフ（無効）にしてください。
      - Kubernetesはこのプロジェクトでは使いません。
   3. 「dockerd (moby)」の選択とKubernetesのチェックを外した状態で、画面下部の「Accept」や「OK」などのボタンを押して設定を保存してください。
   4. ここまで設定できればOKです！他の設定は何も変更しなくて大丈夫です。

#### Linuxの方
- 公式サイトの案内に従ってください。

### 2-3. 初回起動と設定（まとめ）

#### Windowsの方
- Qiita記事の「Rancher Desktop の初期設定」まででOKです。
- 必ず「dockerd (moby)」を選び、Kubernetesのチェックは外してください。

#### Macの方
- 上記「2-2. インストール方法（Macの方）」の手順に従ってください。
- 特に「dockerd (moby)」の選択とKubernetesのチェックを外す設定を忘れずに行ってください。
- 設定画面の内容や流れはWindowsとほぼ同じですが、画面の表現が多少異なる場合があります。

### 2-4. よくある質問
- インストール中に「管理者権限が必要」と出たら「はい」や「許可」を選んで進めてください。
- 途中で分からなくなったら、画面の写真を撮ってサポート担当に送ってください。

### 2-5. サポート
- 迷った場合や分からない場合は、必ずサポート担当にご相談ください。

### 2-6. 通常時（2回目以降）のRancher Desktopの起動方法

#### Windowsの方
- パソコンを起動した後、
  - 「スタートメニュー」→「Rancher Desktop」をクリックして起動してください。
  - デスクトップにショートカットがある場合は、そちらをダブルクリックしてもOKです。
- 初回インストール時に設定（dockerd(moby)の選択やKubernetesの無効化など）が必要ですが、2回目以降はそのまま起動して使えます。
- 起動後、画面右下の通知領域（タスクトレイ）にRancher Desktopのアイコンが表示されます。

#### Macの方
- パソコンを起動した後、
  - 「Launchpad」や「アプリケーション」フォルダから「Rancher Desktop」をクリックして起動してください。
  - Dockにアイコンがある場合は、そちらをクリックしてもOKです。
- 初回インストール時に設定（dockerd(moby)の選択やKubernetesの無効化など）が必要ですが、2回目以降はそのまま起動して使えます。
- 起動後、画面上部のメニューバーやDockにRancher Desktopのアイコンが表示されます。

> ※もし起動時にエラーや警告が出た場合は、画面の写真を撮ってサポート担当にご相談ください。

---

これでRancher Desktopの準備は完了です！
Qiita記事の「Rancher Desktop の初期設定」まで終われば、次はプロジェクトのセットアップ手順に進んでください。
