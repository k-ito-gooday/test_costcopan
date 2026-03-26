import os, json, base64, tempfile, re
from pathlib import Path
from google.cloud import secretmanager
from dotenv import load_dotenv

"""
Secret Manager ユーティリティ
==============================

このモジュールは GCP のシークレット管理と環境変数展開を統合的に扱うラッパーです。

【主な機能】
- 本番環境（ENVIRONMENT≠development）では Google Cloud Secret Manager からシークレットを取得し、環境変数として展開します。
- 開発環境（ENVIRONMENT=development）では .env ファイルや既存の環境変数から値を取得します。
- サービスアカウント認証情報（JSON/BASE64/パス）を自動判定し、任意の環境変数名に設定可能です（デフォルトは GOOGLE_APPLICATION_CREDENTIALS）。
- KEY=VALUE形式・JSON形式どちらのシークレットにも対応します。
- 必要なキーのみ取得、全キー取得、環境変数への一括展開など柔軟なユーティリティ関数を提供します。

【環境ごとの挙動】
| ENVIRONMENT   | シークレット取得元         | key_list=None の場合の挙動 |
|---------------|---------------------------|---------------------------|
| development   | .env → os.environ         | すべての環境変数を返す     |
| その他        | Secret Manager            | シークレット内の全キーを返す|

【使い方例】
--------------------------------------------------
# 0. 共通処理、必ずデフォルト値は'production'とする（"config/.env"ファイルが存在しない場合は本番環境）
from dotenv import load_dotenv
load_dotenv(dotenv_path="config/.env")
ENVIRONMENT = os.environ.get('ENVIRONMENT', 'production')

# 1. すべてのシークレットを取得
all_secrets = get_multiple_secrets('my-app-secrets')

# 2. 一部のキーだけ取得
subset = get_multiple_secrets('my-app-secrets', ['PROJECT_ID', 'REGION'])

# 3. プロセス環境変数へ展開
load_secrets_to_env('my-app-secrets')                       # 全キー
load_secrets_to_env('my-app-secrets', ['SESSION_SECRET'])   # 指定キー
--------------------------------------------------

【重要】
- アプリ側は「本番・開発」を意識せず、同じAPI（get_multiple_secrets等）を呼び出すだけでOKです。
- ENVIRONMENT=developmentの場合はGCP APIにはアクセスせず、.envや環境変数のみを参照します。
- 本番環境では自動的にSecret Manager APIを利用します。
- どちらの環境でも安全に同じコードで動作します。

【Secret Manager に保存するフォーマット】
--------------------------------------------------
# KEY=VALUE 形式（dotenv 風）
PROJECT_ID=citizen-dev-poc
REGION=asia-northeast1
SERVICE_NAME=bigquery-demo3
GOOGLE_APPLICATION_CREDENTIALS_BASE64=...
BQ_DATASET_ID=sandbox
BQ_TABLE_ID=areastaff

# JSON 形式
{
  "PROJECT_ID": "citizen-dev-poc",
  "REGION": "asia-northeast1",
  "SERVICE_NAME": "bigquery-demo3",
  "GOOGLE_APPLICATION_CREDENTIALS_BASE64": "...",
  "BQ_DATASET_ID": "sandbox",
  "BQ_TABLE_ID": "areastaff"
}
--------------------------------------------------

【補足】
- サービスアカウント JSON など長いバイナリは BASE64 で保存し、*_BASE64 というキー名にすることで自動デコード＆一時ファイル化されます。
- Secret Manager のプロジェクトIDは「シークレットが保存されているGCPプロジェクト」を指します。BigQuery等のリソースプロジェクトとは別になる場合があります。
- KEY=VALUE形式の場合は # で始まるコメント行は無視されます。
- 例外時は空dictを返すなど、APIエラー時の安全性も考慮しています。
"""

_B64_RE = re.compile(r"^[A-Za-z0-9+/=_\-]{100,}$")

def _to_file(content: bytes | str) -> str:
    """
    文字列またはbytesを一時ファイル（.json）として保存し、そのパスを返す。
    サービスアカウント認証情報の一時展開などに利用。

    Args:
        content (bytes | str): 保存したい内容。bytesまたは文字列。

    Returns:
        str: 作成された一時ファイルのパス
    """
    tf = tempfile.NamedTemporaryFile(delete=False, suffix=".json")
    tf.write(content if isinstance(content, bytes) else content.encode())
    tf.close()
    return tf.name

def resolve_sa_credentials(*candidates: str | None, target_env_var: str = "GOOGLE_APPLICATION_CREDENTIALS") -> None:
    """
    サービスアカウント認証情報の自動判定・展開。
    - 候補（環境変数名・パス・BASE64・JSON）を順に評価し、
      指定された環境変数（デフォルト: GOOGLE_APPLICATION_CREDENTIALS）に最適なパスをセット。
    - BASE64の場合はデコードして一時ファイル化。
    - JSONの場合は一時ファイル化。
    - ファイルパスの場合は絶対パス化してセット。
    - 既にGOOGLE_APPLICATION_CREDENTIALSがセット済みなら何もしない。

    Args:
        *candidates (str | None): 評価する候補のリスト。環境変数名やファイルパスなど。
        target_env_var (str): 最終的に設定する環境変数名（デフォルト: "GOOGLE_APPLICATION_CREDENTIALS"）

    Returns:
        None
    """
    if os.getenv(target_env_var):
        return  # 既に確定

    # 優先順位: *_CREDENTIALS_BASE64 → *_BASE64 → *_CREDENTIALS
    cand = [c for c in candidates if c] + [
        k for k in os.environ
        if k.endswith(("_CREDENTIALS_BASE64", "_BASE64", "_CREDENTIALS"))
    ]

    proj_root = Path(__file__).resolve().parents[2]

    for var in cand:
        val = os.getenv(var, var)  # env に無ければそのまま評価

        # A. BASE64
        if var.endswith("_BASE64") or _B64_RE.fullmatch(val or ""):
            try:
                os.environ[target_env_var] = _to_file(base64.b64decode(val))
                print(f"[secret_manager] SA (base64) ← {var}")
                return
            except Exception:
                continue

        # B. インライン JSON
        if val.strip().startswith("{"):
            os.environ[target_env_var] = _to_file(val)
            print(f"[secret_manager] SA (inline JSON) ← {var}")
            return

        # C. ファイルパス
        p = Path(val if Path(val).is_absolute() else proj_root / val.lstrip("./"))
        if p.is_file():
            os.environ[target_env_var] = str(p)
            print(f"[secret_manager] SA (file) ← {var} → {p}")
            return

def get_env_info(secret_name):
    """
    指定したシークレット名から認証情報（JSON形式）を取得。
    - 本番環境: Secret Managerから取得
    - 開発環境: .envファイルまたはローカルファイルから取得
    - 取得失敗時は例外をraise

    Args:
        secret_name (str): シークレット名

    Returns:
        dict: 認証情報のJSONオブジェクト

    Raises:
        Exception: シークレットの取得に失敗した場合にエラーをスロー
    """
    # 環境変数を読み込み
    load_dotenv(dotenv_path="config/.env")
    
    # 開発環境かどうかを判定
    environment = os.getenv('ENVIRONMENT', 'production')
    
    # 開発環境の場合は.envファイルまたはローカルファイルから読み取り
    if environment == 'development':
        resolve_sa_credentials(os.getenv("PREFER_SA_ENV"))
        try:
            # サービスアカウントファイルのパスを取得
            credentials_path = os.getenv('GOOGLE_APPLICATION_CREDENTIALS')
            
            if credentials_path and os.path.exists(credentials_path):
                with open(credentials_path, 'r') as f:
                    return json.load(f)
            else:
                # .envファイルから直接認証情報を取得（フォールバック）
                return {
                    'type': 'service_account',
                    'project_id': os.getenv('PROJECT_ID'),
                    'private_key_id': os.getenv('PRIVATE_KEY_ID', ''),
                    'private_key': os.getenv('PRIVATE_KEY', '').replace('\\n', '\n'),
                    'client_email': os.getenv('CLIENT_EMAIL', ''),
                    'client_id': os.getenv('CLIENT_ID', ''),
                    'auth_uri': 'https://accounts.google.com/o/oauth2/auth',
                    'token_uri': 'https://oauth2.googleapis.com/token',
                    'auth_provider_x509_cert_url': 'https://www.googleapis.com/oauth2/v1/certs'
                }
                
        except Exception as error:
            print(f'Failed to load credentials from local file: {error}')
            # 開発環境でも認証情報が見つからない場合はダミー情報を返す
            return {
                'type': 'service_account',
                'project_id': os.getenv('PROJECT_ID', 'development-project'),
                'private_key': '',
                'client_email': 'dev@example.com'
            }
    
    # 本番環境の場合は Secret Manager から取得
    try:
        client = secretmanager.SecretManagerServiceClient()
        
        # プロジェクトID、シークレット名、バージョン（latest）を用いてリソース名を組み立てる
        project_id = os.environ.get('GOOGLE_CLOUD_PROJECT') or os.environ.get('PROJECT_ID')
        resource_name = f"projects/{project_id}/secrets/{secret_name}/versions/latest"
        
        # Secret Manager からリソース名に該当するシークレットの最新バージョンを取得
        response = client.access_secret_version(request={"name": resource_name})
        
        # ペイロード（認証情報のJSON文字列）を UTF-8 文字列に変換
        payload = response.payload.data.decode('UTF-8')
        
        # JSON 文字列をパースして辞書に変換し返す
        return json.loads(payload)
        
    except Exception as error:
        print(f'Failed to access secret "{secret_name}": {error}')
        raise error


def get_cloud_run_project_id():
    """
    Cloud Run環境でGCPプロジェクトIDをメタデータサービスから取得。
    - Cloud Run上でのみ有効。
    - 取得失敗時はNoneを返す。

    Returns:
        str | None: プロジェクトID
    """
    try:
        import requests
        # Cloud Run metadata service からプロジェクトIDを取得
        metadata_url = "http://metadata.google.internal/computeMetadata/v1/project/project-id"
        headers = {"Metadata-Flavor": "Google"}
        
        response = requests.get(metadata_url, headers=headers, timeout=5)
        if response.status_code == 200:
            project_id = response.text.strip()
            print(f"Retrieved project ID from metadata service: {project_id}")
            return project_id
    except Exception as e:
        print(f"Failed to get project ID from metadata service: {e}")
    
    return None

def get_multiple_secrets(secret_name: str | None = None,
                         key_list: list[str] | None = None) -> dict:
    """
    Secret Managerまたは環境変数から複数のキー・値ペアを取得。
    - 本番環境: Secret Managerから取得（KEY=VALUE形式/JSON形式両対応）
    - 開発環境: .envやos.environから取得
    - key_list指定時はそのキーのみ返す

    Args:
        secret_name (str | None): シークレット名。省略時はSECRET_ID環境変数
        key_list (list[str] | None): 取得したいキーのリスト

    Returns:
        dict: 取得したキー・値ペア
    """
    # ────────────────────────────────────────────────────────────────
    # .env を読み込む
    # ────────────────────────────────────────────────────────────────
    load_dotenv(dotenv_path="config/.env")

    # ────────────────────────────────────────────────────────────────
    # シークレット名の決定
    # ────────────────────────────────────────────────────────────────
    if not secret_name:
        if os.getenv("ENVIRONMENT", "production") == "production":
            secret_name = os.getenv("SECRET_ID")
            if not secret_name:
                print("SECRET_ID env var not set and no secret_name provided")
                return {}
        else:
            # 開発環境の場合は secret_name を None のまま進める（os.environ から取得するため問題なし）
            pass

    env = os.getenv("ENVIRONMENT", "production")

    # ===================================================================
    #  開発環境（ENVIRONMENT=development）
    # ===================================================================
    if env == "development":
        try:
            if key_list:
                # 指定キーのみ返す
                return {k: v for k in key_list if (v := os.getenv(k)) is not None}
            # すべて返す（必要ならフィルタで絞り込む）
            return dict(os.environ)
        except Exception as e:
            print(f"[dev] failed to load secrets: {e}")
            return {}

    # ===================================================================
    #  本番環境（ENVIRONMENT≠development）
    # ===================================================================
    try:
        client = secretmanager.SecretManagerServiceClient()
        project_id = os.getenv("GOOGLE_CLOUD_PROJECT")
        if not project_id:
            project_id = os.getenv("PROJECT_ID")
        if not project_id:
            project_id = get_cloud_run_project_id()
        if not project_id:
            raise RuntimeError("Project ID could not be determined")

        resource_name = f"projects/{project_id}/secrets/{secret_name}/versions/latest"
        response = client.access_secret_version(request={"name": resource_name})
        payload = response.payload.data.decode("utf-8")

        # JSON or KEY=VALUE 判定
        try:
            secrets_dict: dict[str, str] = json.loads(payload)
        except Exception:
            secrets_dict = {}
            for line in payload.strip().splitlines():
                if "=" in line and not line.lstrip().startswith("#"):
                    k, v = line.split("=", 1)
                    secrets_dict[k.strip()] = v.strip()

        if key_list:
            return {k: secrets_dict[k] for k in key_list if k in secrets_dict}
        return secrets_dict

    except Exception as error:
        print(f'Failed to access secrets "{secret_name}": {error}')
        return {}  # 例外時は空dictを返す


def get_secret_value(secret_name, key=None):
    """
    シークレットから値を取得するヘルパー関数。
    - key指定時はそのキーのみ返す
    - 省略時は全体（dict）を返す

    Args:
        secret_name (str): シークレット名
        key (str, optional): 取得したいキー

    Returns:
        str | dict | None: キーの値または全体
    """
    try:
        secret_data = get_env_info(secret_name)
        
        if key and isinstance(secret_data, dict):
            return secret_data.get(key)
        
        return secret_data
        
    except Exception as error:
        print(f'Failed to get secret value for "{secret_name}": {error}')
        return None


def get_specific_secrets(secret_name=None, keys=None):
    """
    Secret Managerから特定のキーのみ取得。
    - secret_name省略時はSECRET_ID環境変数
    - keysで取得したいキーを指定

    Args:
        secret_name (str, optional): シークレット名
        keys (list, optional): 取得したいキーのリスト

    Returns:
        dict: 指定キーの値ペア
    """
    try:
        return get_multiple_secrets(secret_name, keys)
    except Exception as error:
        secret_display = secret_name or os.getenv('SECRET_ID', 'unknown')
        print(f'Failed to get specific secrets for "{secret_display}": {error}')
        return {}


def load_secrets_to_env(secret_name=None, key_list=None, sa_env_var="GOOGLE_APPLICATION_CREDENTIALS"):
    """
    シークレット値を環境変数として展開します。
    - secret_name を省略した場合は環境変数 SECRET_ID を使用します。
    - key_list を指定すると、そのキーのみを展開します。
    - 展開後、自動的にサービスアカウント認証情報を判定して
      sa_env_var で指定された環境変数（デフォルト: GOOGLE_APPLICATION_CREDENTIALS）に設定します。

    Args:
        secret_name (str, optional): 使用するシークレットの名前（省略時は SECRET_ID）
        key_list (list, optional): 展開対象のキーのリスト（省略時は全キー）
        sa_env_var (str, optional): サービスアカウント認証情報を設定する環境変数名（デフォルト: "GOOGLE_APPLICATION_CREDENTIALS"）

    Returns:
        dict: 展開された環境変数の辞書
    """
    try:
        secrets = get_multiple_secrets(secret_name, key_list)
        
        # 環境変数として設定
        for key, value in secrets.items():
            os.environ[key] = str(value)

        resolve_sa_credentials(target_env_var=sa_env_var)      # 取り込んだ環境変数をもとに SA を決定
        
        secret_display = secret_name or os.getenv('SECRET_ID', 'unknown')
        print(f'Loaded {len(secrets)} secrets from "{secret_display}" to environment variables')
        return secrets
        
    except Exception as error:
        secret_display = secret_name or os.getenv('SECRET_ID', 'unknown')
        print(f'Failed to load secrets to environment from "{secret_display}": {error}')
        return {}
