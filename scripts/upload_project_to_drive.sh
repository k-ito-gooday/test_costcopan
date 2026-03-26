#!/usr/bin/env bash
set -Eeuo pipefail
trap 'echo "❌ 失敗しました (line:$LINENO, status:$?). 詳細ログ: $LOGFILE"' ERR

### ===== 設定 =====
ZIP_EXCLUDES=(".venv/*" ".git/*" "*.pyc" "__pycache__/*")
PROJECT_DIR="$(basename "$PWD")"
ZIP_NAME="${PROJECT_DIR}.zip"
DEST_DIR="$PWD/tmp"
DEST_PATH="${DEST_DIR}/${ZIP_NAME}"

LOGFILE="${PWD}/upload.log"
exec > >(tee -a "$LOGFILE") 2>&1

echo "🧰 Cloud Shell Local ZIP Helper"
echo "----------------------------------"

### ===== 1. ZIP 作成 =====
echo "📦 Zipping ${PROJECT_DIR} → ${ZIP_NAME}"
rm -f "$ZIP_NAME"
zip -qr "$ZIP_NAME" . -x "${ZIP_EXCLUDES[@]}"

[[ -f "$ZIP_NAME" ]] || {
  echo "❌ ZIP ファイル作成に失敗しました"
  exit 1
}

### ===== 2. 保存先フォルダへ移動 =====
mkdir -p "$DEST_DIR"
mv "$ZIP_NAME" "$DEST_PATH"

### ===== 3. 完了メッセージ =====
echo ""
echo "✅ 完了しました！ZIP がプロジェクト内に保存されました。"
echo "   📁 ダウンロード手順："
echo "     1. 画面左上の📁アイコン（ファイルブラウザ）をクリック"
echo "     2. 『tmp/』フォルダを開く"
echo "     3. 『${ZIP_NAME}』を右クリック → Download"
echo ""
echo "   🔽 ファイルパス：${DEST_PATH}"
