#!/bin/bash
set -e

PROJECT_DIR="$(pwd)"
PROJECT_NAME="$(basename "$PROJECT_DIR")"
VENV_PATH="$PROJECT_DIR/.venv"

echo "🚀 Cloud Shell 用 .venv 初期化スクリプト"
echo "📁 プロジェクト: $PROJECT_NAME"
echo "📂 ディレクトリ: $PROJECT_DIR"
echo ""

# 🔁 毎回クリーンにする（他プロジェクトの影響を避ける）
RESET_SCRIPT="$PROJECT_DIR/scripts/reset_cloudshell_env.sh"

if [ -f "$RESET_SCRIPT" ]; then
  chmod +x "$RESET_SCRIPT"
  echo "♻️  リセットスクリプトを実行します: $RESET_SCRIPT"
  "$RESET_SCRIPT"
else
  echo "⚠️ リセットスクリプトが見つかりませんでした: $RESET_SCRIPT"
fi


# 🔧 .venv 作成
if [ ! -d "$VENV_PATH" ]; then
  echo "🔧 .venv を作成中..."
  python3 -m venv "$VENV_PATH"
else
  echo "🔁 .venv はすでに存在します"
fi

# 有効化して依存インストール
echo "💡 .venv を有効化中..."
source "$VENV_PATH/bin/activate"

if [ -f requirements.txt ]; then
  echo "📦 requirements.txt をインストール中..."
  pip install -r requirements.txt
else
  echo "⚠️ requirements.txt が見つかりません。スキップします。"
fi

echo ""

# === .bashrc に auto_activate_venv 関数 & cd フック & PROMPT_COMMAND を追加 ===
MARKER="# === Auto activate .venv for Cloud Shell Editor (universal): $PROJECT_NAME ==="
if ! grep -Fq "$MARKER" ~/.bashrc; then
  {
    echo ""
    echo "$MARKER"
    echo 'export VENV_ACTIVE=""'
    echo 'function auto_activate_venv() {'
    echo '  local dir="$PWD"'
    echo '  local root=""'
    echo '  while [[ "$dir" != "/" ]]; do'
    echo '    if [[ -f "$dir/.venv/bin/activate" ]]; then'
    echo '      root="$dir"; break'
    echo '    fi'
    echo '    dir="$(dirname "$dir")"'
    echo '  done'
    echo '  local venv_path="$root/.venv"'
    echo '  if [[ -n "$root" ]]; then'
    echo '    if [[ -z "$VIRTUAL_ENV" ]]; then'
    echo '      source "$venv_path/bin/activate"'
    echo '      export VENV_ACTIVE="$venv_path"'
    echo '      echo "[.venv] auto-activated from $venv_path"'
    echo '    fi'
    echo '  elif [[ -n "$VIRTUAL_ENV" && -n "$VENV_ACTIVE" && $(type -t deactivate) == "function" ]]; then'
    echo '    deactivate'
    echo '    unset VENV_ACTIVE'
    echo '    echo "[.venv] auto-deactivated"'
    echo '  fi'
    echo '}'
    echo ''
    echo '# cd 時も即時反映'
    echo 'function cd() { builtin cd "$@" || return; auto_activate_venv; }'
    echo ''
    echo '# PROMPT_COMMAND に追加（ログイン時にも対応）'
    echo 'if [[ "$PROMPT_COMMAND" != *"auto_activate_venv"* ]]; then'
    echo '  PROMPT_COMMAND="auto_activate_venv;$PROMPT_COMMAND"'
    echo 'fi'
    echo "$MARKER end"
  } >> ~/.bashrc
  echo "✅ .bashrc に自動有効化ロジックを追加しました"
else
  echo "ℹ️  .bashrc はすでに設定済みです"
fi

# .bash_profile に .bashrc 読み込みを追加
BASHRC_LINE='[ -f "$HOME/.bashrc" ] && source "$HOME/.bashrc"'
if ! grep -Fq "$BASHRC_LINE" ~/.bash_profile 2>/dev/null; then
  echo "$BASHRC_LINE" >> ~/.bash_profile
  echo "✅ .bash_profile に .bashrc を読み込む設定を追加しました"
fi

# ✅ 有効化確認
echo ""
echo "🔍 仮想環境が有効か確認中..."
if python -c "import sys; exit(0 if sys.prefix != sys.base_prefix else 1)"; then
  echo "✅ 仮想環境が有効になりました！"
  # echo "⚠️ 必ず以下のいずれかを実行してください："
  # echo ""
  # echo "  ① ターミナルで次のコマンドを実行："
  # echo "     source ~/.bashrc"
  # echo "  ② ターミナルを閉じて Cloud Shell エディタを再起動 → プロジェクトに移動"
  # echo ""
else
  echo "❌ 仮想環境が Python レベルで有効になっていません！"
  echo ""
  echo "これは想定外のエラーです。サポートに連絡してください："
  echo ""
  exit 1
fi