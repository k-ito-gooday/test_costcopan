#!/bin/bash
set -e

# スクリプトのある場所を起点に、プロジェクトルートを取得
PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_NAME="$(basename "$PROJECT_DIR")"

echo "🧹 Cloud Shell の .venv 自動設定をリセットしています"

# 1. .venv フォルダを削除
if [ -d "$PROJECT_DIR/.venv" ]; then
  rm -rf "$PROJECT_DIR/.venv"
  echo "✅ .venv フォルダを削除しました"
else
  echo "ℹ️ .venv フォルダは見つかりませんでした（すでに削除済みかもしれません）"
fi

# 2. .bashrc から自動有効化の設定ブロックを削除
BASHRC_FILE="$HOME/.bashrc"
if [ -f "$BASHRC_FILE" ]; then
  echo "🧼 .bashrc を初期化しています（バックアップ: ${BASHRC_FILE}.bak）"

  # 古い or 新しい形式の .venv 自動有効化コードを削除
  sed -i.bak \
    -e "/^# === venv auto-activation for ${PROJECT_NAME} start ===$/,/^# === venv auto-activation for ${PROJECT_NAME} end ===$/d" \
    -e "/# === Auto activate .venv for Cloud Shell Editor/,/# === \/Auto activate ===/d" \
    "$BASHRC_FILE"
  echo "✅ .bashrc から自動 .venv 有効化の設定を削除しました"
else
  echo "ℹ️ .bashrc が見つかりませんでした。スキップします"
fi

# 3. PROMPT_COMMAND に残った呼び出しを削除
echo "🧹 自動有効化関数の呼び出しを PROMPT_COMMAND から削除中..."
ORPHAN_FUNC_CANDIDATES=(
  "auto_activate_venv"
  "_auto_manage_venv_for_${PROJECT_NAME//-/_}"
)

FILES_TO_CLEAN=("$HOME/.bashrc" "$HOME/.bash_profile")

for file_to_clean in "${FILES_TO_CLEAN[@]}"; do
  if [ -f "$file_to_clean" ]; then
    echo "🧼 ${file_to_clean} を確認・修正中..."
    for func_name in "${ORPHAN_FUNC_CANDIDATES[@]}"; do
      sed -i".bak_prompt_$(basename "$file_to_clean")" \
        -e "s|;${func_name};|;|g" \
        -e "s|${func_name};||g" \
        -e "s|;${func_name}||g" \
        -e "s|${func_name}||g" \
        "$file_to_clean"
    done
  fi
done

# 4. .bash_profile にある .bashrc 読み込み行も削除（必要であれば）
BASHRC_LINE='[ -f "$HOME/.bashrc" ] && source "$HOME/.bashrc"'
if grep -Fq "$BASHRC_LINE" ~/.bash_profile 2>/dev/null; then
  sed -i "\|$BASHRC_LINE|d" ~/.bash_profile
  echo "✅ .bash_profile から .bashrc 読み込み設定を削除しました"
fi

echo ""
echo "✅ リセット完了しました！"
