#!/bin/bash

# プロジェクトルート（カレントディレクトリ）を取得
PROJECT_DIR="$(pwd)"
SCRIPT_PATH="$PROJECT_DIR/prompts/prompt_generation/generate_app_prompt.py"

# スクリプト実行
python3 "$SCRIPT_PATH" --write-prompt
