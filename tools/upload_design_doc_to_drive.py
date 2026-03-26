"""
FastAPI 設計書を Google Drive にアップロードするユーティリティ。

目的:
  - GitHub Teams を取得し、Drive ルート配下に `ROOT/チーム名/リポジトリ名` を自動生成
  - チーム名が取得できない場合は警告ログを出し、「その他」配下に保存
  - GitHub Actions では WIF（Workload Identity Federation）で取得した ADC を使い Drive API にアクセス（JSON 鍵不要）
"""
from __future__ import annotations

import argparse
import json
import logging
from pathlib import Path
from typing import Any
import urllib.error
import urllib.request

import google.auth
from dotenv import load_dotenv
from googleapiclient.discovery import build
from googleapiclient.http import MediaFileUpload

from app.utils import secret_manager

DRIVE_SCOPE = "https://www.googleapis.com/auth/drive"

LOGGER = logging.getLogger(__name__)


def load_project_metadata(env_path: Path | str = "config/.env") -> tuple[list[str], str]:
    """
    .env を読み込み（存在する場合のみ）、GitHub Actions の環境変数から必要な値を取得する。
    GITHUB_REPOSITORY のリポジトリ名を SERVICE_NAME 相当として扱う。

    Returns:
        tuple[list[str], str]: (team_names, service_name)
    """
    env_file = Path(env_path)
    if env_file.exists():
        # .env を最優先するため override=True
        load_dotenv(env_file, override=True)

    secrets = secret_manager.get_multiple_secrets(
        key_list=[
            "GITHUB_REPOSITORY",
            "GITHUB_TEAM_TOKEN",
            "GITHUB_TOKEN",
            "GITHUB_API_URL",
        ]
    )
    repo = (secrets.get("GITHUB_REPOSITORY") or "").strip()
    token = (secrets.get("GITHUB_TEAM_TOKEN") or secrets.get("GITHUB_TOKEN") or "").strip()
    api_url = (secrets.get("GITHUB_API_URL") or "https://api.github.com").strip()

    if not repo:
        raise RuntimeError("GITHUB_REPOSITORY を取得できませんでした。")

    # リポジトリ名を SERVICE_NAME 相当として扱う
    service_name = repo.rsplit("/", 1)[-1].strip()
    if not service_name:
        raise RuntimeError("リポジトリ名が空のため SERVICE_NAME を決定できませんでした。")

    team_names = resolve_team_names(repo or None, token or None, api_url)
    return team_names, service_name


def _escape_query_value(value: str) -> str:
    """Drive API のクエリでシングルクォートを安全に扱うためのエスケープ。"""
    return value.replace("'", "\\'")


def fetch_repo_teams(repo: str, token: str, api_url: str) -> list[dict[str, Any]]:
    """
    GitHub API からリポジトリの Teams 一覧を取得する。

    Returns:
        list[dict[str, Any]]: Teams の配列
    """
    normalized_api_url = api_url.rstrip("/")
    url = f"{normalized_api_url}/repos/{repo}/teams"
    req = urllib.request.Request(
        url,
        headers={
            "Accept": "application/vnd.github+json",
            "Authorization": f"Bearer {token}",
            "User-Agent": "citizen-dev-template",
        },
    )
    try:
        with urllib.request.urlopen(req, timeout=10) as resp:
            data = json.load(resp)
    except urllib.error.HTTPError as err:
        raise RuntimeError(
            f"GitHub Teams の取得に失敗しました。status={err.code}（read:org 権限を確認してください）"
        ) from err
    except urllib.error.URLError as err:
        raise RuntimeError(f"GitHub Teams の取得に失敗しました。network={err.reason}") from err

    if not isinstance(data, list):
        raise RuntimeError("GitHub Teams のレスポンス形式が想定外です。")

    return data


def select_team_names(teams: list[dict[str, Any]]) -> list[str]:
    """
    Teams 一覧からフォルダ名に使うチーム名を決定する。

    Returns:
        list[str]: 採用するチーム名の一覧
    """
    names = [
        team.get("name") or team.get("slug")
        for team in teams
        if team.get("name") or team.get("slug")
    ]
    if not names:
        raise RuntimeError("GitHub Teams が空でした。リポジトリにチームが紐づいているか確認してください。")

    # 複数チームの順序を安定させるため名前で昇順ソートし、重複は除外する
    unique_names: list[str] = []
    seen = set()
    for name in names:
        key = name.lower()
        if key in seen:
            continue
        seen.add(key)
        unique_names.append(name)

    unique_names.sort(key=str.lower)
    if len(unique_names) > 1:
        LOGGER.info("複数チームが見つかったため、全チームに保存します: %s", ", ".join(unique_names))
    return unique_names


def resolve_team_names(repo: str | None, token: str | None, api_url: str) -> list[str]:
    """
    GitHub API からチーム名を解決し、失敗時は None を返す。

    Returns:
        list[str]: チーム名の一覧、取得失敗時は空配列
    """
    if not repo:
        LOGGER.warning("GITHUB_REPOSITORY が取得できませんでした。")
        return []

    if not token:
        LOGGER.warning("GITHUB_TEAM_TOKEN が未設定です。read:org 権限を付与したトークンを設定してください。")
        return []

    try:
        teams = fetch_repo_teams(repo, token, api_url)
        return select_team_names(teams)
    except Exception as err:  # noqa: BLE001
        LOGGER.warning("%s", err)
        return []


def _configure_logging() -> None:
    """CLI 実行時のログ出力を設定する。"""
    if not logging.getLogger().handlers:
        logging.basicConfig(level=logging.INFO, format="%(levelname)s: %(message)s")


def build_drive_service() -> Any:
    """ADC（WIF で払い出された資格情報）を用いて Drive API クライアントを生成する。"""
    credentials, _ = google.auth.default(scopes=[DRIVE_SCOPE])
    return build("drive", "v3", credentials=credentials, cache_discovery=False)


def get_folder_name(service: Any, folder_id: str) -> str:
    """
    フォルダIDから名前を取得する。
    `DRIVE_ROOT_ID` を「全体ルート」または「部署フォルダ（PROJECT_ID）」のどちらとして渡されたか判定するために利用する。
    """
    meta = (
        service.files()
        .get(fileId=folder_id, fields="name", supportsAllDrives=True)
        .execute()
    )
    name = (meta.get("name") or "").strip()
    if not name:
        raise RuntimeError("Drive フォルダ名の取得に失敗しました。")
    return name


def ensure_folder(service: Any, name: str, parent_id: str) -> str:
    """
    指定した親フォルダ配下に name のフォルダを確実に作成し、フォルダ ID を返す。
    既存があればそれを再利用する。
    """
    query = (
        f"name = '{_escape_query_value(name)}' "
        f"and mimeType = 'application/vnd.google-apps.folder' "
        f"and '{parent_id}' in parents and trashed = false"
    )
    existing = (
        service.files()
        .list(
            q=query,
            fields="files(id, name)",
            pageSize=1,
            includeItemsFromAllDrives=True,
            supportsAllDrives=True,
        )
        .execute()
        .get("files", [])
    )
    if existing:
        return existing[0]["id"]

    created = (
        service.files()
        .create(
            body={
                "name": name,
                "mimeType": "application/vnd.google-apps.folder",
                "parents": [parent_id],
            },
            fields="id",
            supportsAllDrives=True,
        )
        .execute()
    )
    return created["id"]


def upload_design_doc(service: Any, file_path: Path, parent_id: str) -> str:
    """
    設計書 HTML を Drive にアップロードする。
    同名ファイルが存在する場合は上書きし、ファイル ID を返す。
    """
    if not file_path.is_file():
        raise FileNotFoundError(f"指定された設計書が見つかりません: {file_path}")

    file_name = file_path.name
    query = (
        f"name = '{_escape_query_value(file_name)}' "
        f"and '{parent_id}' in parents and trashed = false"
    )
    existing = (
        service.files()
        .list(
            q=query,
            fields="files(id, name)",
            pageSize=1,
            includeItemsFromAllDrives=True,
            supportsAllDrives=True,
        )
        .execute()
        .get("files", [])
    )

    media = MediaFileUpload(str(file_path), mimetype="text/html", resumable=False)
    if existing:
        file_id = existing[0]["id"]
        service.files().update(fileId=file_id, media_body=media, supportsAllDrives=True).execute()
        return file_id

    created = (
        service.files()
        .create(
            body={"name": file_name, "parents": [parent_id]},
            media_body=media,
            fields="id",
            supportsAllDrives=True,
        )
        .execute()
    )
    return created["id"]


def resolve_drive_root_id(cli_value: str | None) -> str:
    """
    Drive ルートフォルダIDを決定する。
    - CLI 引数が最優先
    - 未指定の場合は環境変数 DRIVE_ROOT_ID を参照
    """
    if cli_value and cli_value.strip():
        return cli_value.strip()
    secrets = secret_manager.get_multiple_secrets(key_list=["DRIVE_ROOT_ID"])
    env_value = (secrets.get("DRIVE_ROOT_ID") or "").strip()
    if env_value:
        return env_value
    raise RuntimeError("DRIVE_ROOT_ID が未設定です。GitHub Variables（推奨）または環境変数で設定してください。")


def resolve_department_folder_id(service: Any, drive_root_id: str, project_id: str) -> str:
    """
    部署フォルダID（PROJECT_ID のフォルダ）を決定する。

    想定する運用:
      1) Org Variables の DRIVE_ROOT_ID を「全体ルート（設計書ルート）」に設定
      2) 厳密に部署分離したい場合は、Repo Variables の DRIVE_ROOT_ID を「部署フォルダ（PROJECT_ID）のID」で上書き

    この関数は両方の運用に対応するために、
      - 指定された DRIVE_ROOT_ID のフォルダ名が PROJECT_ID と同じなら「それ自体が部署フォルダ」
      - それ以外なら「全体ルート配下に PROJECT_ID フォルダを作成/再利用」
    という判定を行う。
    """
    root_name = get_folder_name(service, drive_root_id)
    if root_name == project_id:
        return drive_root_id
    return ensure_folder(service, project_id, drive_root_id)


def main() -> None:
    """CLI エントリポイント。FastAPI 設計書を Drive に保存する。"""
    _configure_logging()
    parser = argparse.ArgumentParser(description="FastAPI 設計書を Google Drive にアップロードします。")
    parser.add_argument(
        "--file",
        default="docs/api/index.html",
        help="アップロードする設計書 HTML のパス（デフォルト: docs/api/index.html）",
    )
    parser.add_argument(
        "--drive-root-id",
        default=None,
        help="アップロード先のルートフォルダ ID（未指定の場合は環境変数 DRIVE_ROOT_ID を参照）",
    )
    parser.add_argument(
        "--env",
        default="config/.env",
        help="ENVIRONMENT を読み取る .env パス（デフォルト: config/.env）",
    )
    args = parser.parse_args()

    team_names, service_name = load_project_metadata(args.env)
    if not team_names:
        # チーム名が取得できない場合は「その他」にフォールバックする
        LOGGER.warning("チーム名が取得できなかったため、\"その他\" 配下に保存します。")
        team_names = ["その他"]

    drive_root_id = resolve_drive_root_id(args.drive_root_id)
    drive = build_drive_service()

    file_path = Path(args.file)
    for team_name in team_names:
        LOGGER.info("Drive への保存を開始します: チーム=%s / プロジェクト=%s", team_name, service_name)
        team_folder_id = ensure_folder(drive, team_name, drive_root_id)
        project_folder_id = ensure_folder(drive, service_name, team_folder_id)
        file_id = upload_design_doc(drive, file_path, project_folder_id)

        print(f"✅ 設計書をアップロードしました: https://drive.google.com/file/d/{file_id}/view")
        print(f"配置パス: {drive_root_id} / {team_name} / {service_name} / {file_path.name}")


if __name__ == "__main__":
    main()
