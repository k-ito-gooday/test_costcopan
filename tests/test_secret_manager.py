import sys
import os

sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..")))
import tempfile
import base64
import json
import pytest
from unittest.mock import patch, MagicMock
from app.utils import secret_manager

# -------------------------------------------------------------
# get_multiple_secrets: 開発環境（ENVIRONMENT=development）
# -------------------------------------------------------------
def test_get_multiple_secrets_development(monkeypatch):
    """
    開発環境では .env や os.environ の値のみ取得されることを確認。
    key_list指定時はそのキーのみ返す。
    """
    monkeypatch.setenv("ENVIRONMENT", "development")
    monkeypatch.setenv("SECRET_ID", "dummy")  # ← 追加
    monkeypatch.setenv("FOO", "bar")
    monkeypatch.setenv("BUZZ", "fizz")
    result = secret_manager.get_multiple_secrets(key_list=["FOO", "BUZZ"])
    assert result == {"FOO": "bar", "BUZZ": "fizz"}

# -------------------------------------------------------------
# get_multiple_secrets: 本番環境（ENVIRONMENT=production）
# -------------------------------------------------------------
@patch("app.utils.secret_manager.secretmanager.SecretManagerServiceClient")
def test_get_multiple_secrets_production(mock_client, monkeypatch):
    """
    本番環境では Secret Manager から取得し、KEY=VALUE形式を正しくパースできることを確認。
    """
    monkeypatch.setenv("ENVIRONMENT", "production")
    monkeypatch.setenv("GOOGLE_CLOUD_PROJECT", "dummy-project")
    payload = "FOO=bar\nBUZZ=fizz\n# comment line\n"
    mock_instance = MagicMock()
    mock_instance.access_secret_version.return_value.payload.data.decode.return_value = payload
    mock_client.return_value = mock_instance
    result = secret_manager.get_multiple_secrets("dummy-secret")
    assert result["FOO"] == "bar"
    assert result["BUZZ"] == "fizz"
    assert "# comment line" not in result

# -------------------------------------------------------------
# resolve_sa_credentials: BASE64, JSON, ファイルパスの自動判定
# -------------------------------------------------------------
def test_resolve_sa_credentials_base64(monkeypatch):
    """
    BASE64認証情報が環境変数にある場合、自動的に一時ファイル化されることを確認。
    """
    monkeypatch.delenv("GOOGLE_APPLICATION_CREDENTIALS", raising=False)
    monkeypatch.delenv("GOOGLE_BQ_CREDENTIALS", raising=False)
    monkeypatch.delenv("GOOGLE_BQ_CREDENTIALS_BASE64", raising=False)

    dummy_json = json.dumps({"type": "service_account", "project_id": "test-project"})
    b64 = base64.b64encode(dummy_json.encode()).decode()
    monkeypatch.setenv("GOOGLE_BQ_CREDENTIALS_BASE64", b64)

    # 再度呼ぶと確実にこのテスト用値を使用
    secret_manager.resolve_sa_credentials()

    cred_path = os.getenv("GOOGLE_APPLICATION_CREDENTIALS")
    assert cred_path and os.path.isfile(cred_path)
    with open(cred_path) as f:
        loaded = json.load(f)
    assert loaded["project_id"] == "test-project"
    os.remove(cred_path)

# -------------------------------------------------------------
# resolve_sa_credentials: インラインJSON
# -------------------------------------------------------------
def test_resolve_sa_credentials_inline_json(monkeypatch):
    """
    インラインJSON認証情報が環境変数にある場合、自動的に一時ファイル化されることを確認。
    """
    monkeypatch.delenv("GOOGLE_APPLICATION_CREDENTIALS", raising=False)
    dummy_json = json.dumps({"type": "service_account", "project_id": "inline-project"})
    monkeypatch.setenv("GOOGLE_BQ_CREDENTIALS", dummy_json)
    secret_manager.resolve_sa_credentials()
    cred_path = os.getenv("GOOGLE_APPLICATION_CREDENTIALS")
    assert cred_path and os.path.isfile(cred_path)
    with open(cred_path) as f:
        loaded = json.load(f)
    assert loaded["project_id"] == "inline-project"
    os.remove(cred_path)

# -------------------------------------------------------------
# resolve_sa_credentials: ファイルパス
# -------------------------------------------------------------
def test_resolve_sa_credentials_file_path(monkeypatch):
    """
    ファイルパスが環境変数にある場合、そのパスがGOOGLE_APPLICATION_CREDENTIALSにセットされることを確認。
    """
    monkeypatch.delenv("GOOGLE_APPLICATION_CREDENTIALS", raising=False)
    with tempfile.NamedTemporaryFile(mode="w", suffix=".json", delete=False) as tf:
        tf.write(json.dumps({"type": "service_account", "project_id": "file-project"}))
        tf.flush()
        monkeypatch.setenv("GOOGLE_BQ_CREDENTIALS", tf.name)
        secret_manager.resolve_sa_credentials()
        cred_path = os.getenv("GOOGLE_APPLICATION_CREDENTIALS")
        assert cred_path == tf.name
        with open(cred_path) as f:
            loaded = json.load(f)
        assert loaded["project_id"] == "file-project"
    os.remove(tf.name)

# -------------------------------------------------------------
# load_secrets_to_env: 環境変数展開の確認
# -------------------------------------------------------------
def test_load_secrets_to_env(monkeypatch):
    """
    load_secrets_to_envで指定キーが環境変数に展開されることを確認。
    """
    monkeypatch.setenv("ENVIRONMENT", "development")
    monkeypatch.setenv("FOO", "bar")
    monkeypatch.setenv("BUZZ", "fizz")
    secret_manager.load_secrets_to_env(key_list=["FOO", "BUZZ"])
    assert os.getenv("FOO") == "bar"
    assert os.getenv("BUZZ") == "fizz"
