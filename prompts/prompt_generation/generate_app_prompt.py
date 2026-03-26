#!/usr/bin/env python3
# coding: utf-8

import argparse
import re
import sys
from pathlib import Path

def parse_args():
    parser = argparse.ArgumentParser(
        description="Generate .env and/or app_prompt.txt from BusinessPrompt.md"
    )
    parser.add_argument(
        "--write-env",
        action="store_true",
        help="Extract the '## 6. 環境変数' section from BusinessPrompt.md and write to config/.env"
    )
    parser.add_argument(
        "--write-prompt",
        action="store_true",
        help="Merge BusinessPrompt.md, system requirements, and env into prompts/app_prompt.txt"
    )
    return parser.parse_args()

def read_business():
    biz = Path("prompts/business_requirements/BusinessPrompt.md")
    if not biz.exists():
        print(f"Error: {biz} not found.", file=sys.stderr)
        sys.exit(1)
    return biz.read_text(encoding="utf-8")

def extract_env_section(biz_text: str) -> str:
    pattern = r"##\s*6\. 環境変数[\s\S]*?```(?:env)?\s*\n([\s\S]*?)\n```"
    m = re.search(pattern, biz_text)
    return m.group(1).strip() if m else ""

def extract_ui_flag(biz_text: str) -> bool:
    # 行ごとに処理して、コメントでない行から UIあり: true/false を探す
    for line in biz_text.splitlines():
        line = line.strip()
        if line.startswith("#"):  # コメント行をスキップ
            continue
        m = re.match(r"UIあり:\s*(true|false)", line, re.IGNORECASE)
        if m:
            return m.group(1).lower() == "true"
    return True

def write_env_file(env_text: str):
    config = Path("config")
    config.mkdir(exist_ok=True)
    env_file = config / ".env"
    env_file.write_text(env_text + "\n", encoding="utf-8")
    print(f"Wrote environment variables to {env_file}")

def read_system_requirements(use_ui: bool) -> str:
    filename = "SystemRequirementsWithUI.md" if use_ui else "SystemRequirementsWithoutUI.md"
    sys_file = Path("prompts/system_requirements") / filename
    if not sys_file.exists():
        print(f"Error: {sys_file} not found.", file=sys.stderr)
        sys.exit(1)
    return sys_file.read_text(encoding="utf-8")

def generate_prompt(biz_text: str, sys_text: str, env_text: str, use_ui: bool) -> str:
    prompt = re.sub(r"##\s*6\. 環境変数[\s\S]*?```", "", biz_text)
    if use_ui:
        prompt = prompt.replace(
            "<<system_requirements/SystemRequirementsWithUI.md>>", sys_text
        ).replace(
            "<<system_requirements/SystemRequirementsWithoutUI.md>>", ""
        )
    else:
        prompt = prompt.replace(
            "<<system_requirements/SystemRequirementsWithUI.md>>", ""
        ).replace(
            "<<system_requirements/SystemRequirementsWithoutUI.md>>", sys_text
        )
    if env_text:
        prompt = f"## 環境変数\n```\n{env_text}\n```\n\n" + prompt
    return prompt

def write_prompt_file(prompt: str):
    out = Path("prompts/app_prompt.txt")
    out.write_text(prompt, encoding="utf-8")
    print(f"Wrote merged prompt to {out}")

def main():
    args = parse_args()
    biz_text = read_business()
    env_text = extract_env_section(biz_text)
    use_ui = extract_ui_flag(biz_text)

    if args.write_env:
        write_env_file(env_text)

    if args.write_prompt:
        sys_text = read_system_requirements(use_ui)
        prompt = generate_prompt(biz_text, sys_text, env_text, use_ui)
        write_prompt_file(prompt)

    if not (args.write_env or args.write_prompt):
        print("No action specified. Use --write-env and/or --write-prompt.", file=sys.stderr)
        sys.exit(1)

if __name__ == "__main__":
    main()
