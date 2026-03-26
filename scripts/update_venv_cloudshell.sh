#!/bin/bash
set -e

# .venvがなければエラー
if [ ! -d .venv ]; then
  echo "❌ .venv が存在しません。scripts/init_cloudshell.sh を先に実行してください。"
  exit 1
fi

source .venv/bin/activate
pip install -r requirements.txt

echo "✅ .venv環境に最新のrequirements.txtを反映しました。"
