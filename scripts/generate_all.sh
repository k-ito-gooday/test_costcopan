#!/bin/bash

# プロジェクトルート（カレントディレクトリ）を取得
PROJECT_DIR="$(pwd)"
SCRIPT_PATH="$PROJECT_DIR/prompts/prompt_generation/generate_app_prompt.py"

echo "⬇️ .env を生成しています..."
python "$SCRIPT_PATH" --write-env

echo "⬇️ app_prompt.txt を生成しています..."
python "$SCRIPT_PATH" --write-prompt

echo "✅ 完了しました。"
