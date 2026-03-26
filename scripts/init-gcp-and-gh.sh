#!/usr/bin/env bash
set -euo pipefail

#========================================
# Unified Setup: Artifact Registry, WIF, GitHub Secrets & Secret Manager
#========================================

# カラー設定
RED='\033[0;31m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[0;33m'
NC='\033[0m'

# スクリプト＆プロジェクトルート
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="${SCRIPT_DIR}/.."
ENV_FILE="${PROJECT_ROOT}/config/.env"

echo -e "${BLUE}=== Unified Setup: Complete GCP & GitHub Integration ===${NC}"

# 必要CLIチェック
echo -e "\n${BLUE}=== Checking required tools ===${NC}"
tools=(gcloud gh)
for cmd in "${tools[@]}"; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo -e "${RED}Error: '$cmd' が見つかりません。${NC}"
    echo -e "${YELLOW}マニュアル「ステップ9：GCP & GitHub 初期設定」の"
    echo -e "『GitHub CLI 認証手順（Cloud Shell 初回ログイン用）』を実行してください。${NC}"
    exit 1
  fi
done
echo -e "${GREEN}✓ All required tools are installed${NC}"

# 環境変数ロード
echo -e "\n${BLUE}=== Loading environment variables ===${NC}"
if [ ! -f "$ENV_FILE" ]; then
  echo -e "${RED}Error: ${ENV_FILE} not found.${NC}"
  exit 1
fi

set -a
# shellcheck disable=SC1090
source "$ENV_FILE"
set +a

# GitHub Repo取得
GITHUB_REPO=$(gh repo view --json nameWithOwner -q .nameWithOwner 2>/dev/null || echo "")

echo -e "${GREEN}Loaded:${NC}"
echo -e "  PROJECT_ID=${PROJECT_ID:-unset}"
echo -e "  REGION=${REGION:-unset}"
echo -e "  SERVICE_NAME=${SERVICE_NAME:-unset}"
echo -e "  GOOGLE_APPLICATION_CREDENTIALS=${GOOGLE_APPLICATION_CREDENTIALS:-unset}"
echo -e "  GitHub Repo=${GITHUB_REPO:-not detected}"

# バリデーション
echo -e "\n${BLUE}=== Validating configuration ===${NC}"
valid=true

# PROJECT_ID
if [[ -z "$PROJECT_ID" || ! "$PROJECT_ID" =~ ^[a-z][a-z0-9-]*[a-z0-9]$ ]]; then
  echo -e "${RED}✗ Invalid PROJECT_ID: ${PROJECT_ID}${NC}"
  valid=false
else
  echo -e "${GREEN}✓ PROJECT_ID: ${PROJECT_ID}${NC}"
fi

# REGION
if [[ -z "$REGION" || ! "$REGION" =~ ^[a-z]+-[a-z]+[0-9]+$ ]]; then
  echo -e "${RED}✗ Invalid REGION: ${REGION}${NC}"
  valid=false
else
  echo -e "${GREEN}✓ REGION: ${REGION}${NC}"
fi

# SERVICE_NAME
if [[ -z "$SERVICE_NAME" || ! "$SERVICE_NAME" =~ ^[a-z][a-z0-9-]*[a-z0-9]$ ]]; then
  echo -e "${RED}✗ Invalid SERVICE_NAME: ${SERVICE_NAME}${NC}"
  valid=false
else
  echo -e "${GREEN}✓ SERVICE_NAME: ${SERVICE_NAME}${NC}"
fi

# 開発環境向けの命名規則を決定（明示指定がなければ本番名 + "_dev"）
# Cloud Run/Artifact Registry の制約上、サービス名は "_" を使えないため "-" に正規化する
DEV_RESOURCE_SUFFIX="${DEV_RESOURCE_SUFFIX:-_dev}"
PROJECT_ID_DEV_VALUE="${PROJECT_ID_DEV:-$PROJECT_ID}"
REGION_DEV_VALUE="${REGION_DEV:-$REGION}"

SERVICE_NAME_DEV_RAW="${SERVICE_NAME_DEV:-${SERVICE_NAME}${DEV_RESOURCE_SUFFIX}}"
SERVICE_NAME_DEV_VALUE="${SERVICE_NAME_DEV_RAW//_/-}"
if [[ "$SERVICE_NAME_DEV_RAW" != "$SERVICE_NAME_DEV_VALUE" ]]; then
  echo -e "${YELLOW}! SERVICE_NAME_DEV '${SERVICE_NAME_DEV_RAW}' は Cloud Run 命名制約に合わせて '${SERVICE_NAME_DEV_VALUE}' を使用します${NC}"
fi

if [[ -z "$SERVICE_NAME_DEV_VALUE" || ! "$SERVICE_NAME_DEV_VALUE" =~ ^[a-z][a-z0-9-]*[a-z0-9]$ ]]; then
  echo -e "${RED}✗ Invalid SERVICE_NAME_DEV: ${SERVICE_NAME_DEV_VALUE}${NC}"
  valid=false
else
  echo -e "${GREEN}✓ SERVICE_NAME_DEV: ${SERVICE_NAME_DEV_VALUE}${NC}"
fi

SECRET_ID="${SERVICE_NAME}"
SECRET_ID_DEV_VALUE="${SECRET_ID_DEV:-$SERVICE_NAME_DEV_VALUE}"

# GOOGLE_APPLICATION_CREDENTIALS: JSON or file
GOOGLE_CREDENTIALS_TYPE=""
GOOGLE_CREDENTIALS_PATH=""
if [[ -n "${GOOGLE_APPLICATION_CREDENTIALS:-}" ]]; then
  val="${GOOGLE_APPLICATION_CREDENTIALS}"
  if [[ "$val" =~ ^\{ ]]; then
    echo -e "${GREEN}✓ GOOGLE_APPLICATION_CREDENTIALS: JSON content${NC}"
    GOOGLE_CREDENTIALS_TYPE="json"
  else
    path="${PROJECT_ROOT}/${val#./}"
    if [[ -f "$path" ]]; then
      echo -e "${GREEN}✓ GOOGLE_APPLICATION_CREDENTIALS: File at ${path}${NC}"
      GOOGLE_CREDENTIALS_TYPE="file"
      GOOGLE_CREDENTIALS_PATH="$path"
    else
      echo -e "${RED}✗ GOOGLE_APPLICATION_CREDENTIALS: Neither valid JSON nor file: ${val}${NC}"
      valid=false
    fi
  fi
fi

# エラーチェック
if [[ "$valid" == false ]]; then
  echo -e "\n${RED}Validation failed. Please fix the errors above.${NC}" >&2
  exit 1
fi

# 認証チェック
echo -e "\n${BLUE}=== Checking Google Cloud authentication ===${NC}"
# gcloud のアクティブアカウント文字列を安全に取得
get_active_gcloud_account() {
    local account_raw
    account_raw="$(gcloud auth list --filter=status:ACTIVE --format="value(account)" 2>/dev/null || true)"
    printf '%s' "$account_raw" | head -n 1 | tr -d '\r\n'
}

ACTIVE_ACCOUNT="$(get_active_gcloud_account)"
if [ -z "$ACTIVE_ACCOUNT" ]; then
    echo -e "${RED}❌ Not authenticated with Google Cloud${NC}"
    echo -e "${YELLOW}Please authenticate:${NC}"
    gcloud auth login

    # 認証後に再確認し、空なら失敗扱い
    ACTIVE_ACCOUNT="$(get_active_gcloud_account)"
    if [ -z "$ACTIVE_ACCOUNT" ]; then
        echo -e "${RED}❌ Authentication failed${NC}"
        exit 1
    fi
fi

echo -e "${GREEN}✓ Authenticated as: $ACTIVE_ACCOUNT${NC}"

# プロジェクト設定
echo -e "\n${BLUE}=== Setting up Google Cloud project ===${NC}"
gcloud config set project "$PROJECT_ID"

# プロジェクトへのアクセス確認
if ! gcloud projects describe "$PROJECT_ID" &>/dev/null; then
    echo -e "${RED}❌ Cannot access project: $PROJECT_ID${NC}"
    echo -e "${YELLOW}Please ensure you have access to this project${NC}"
    exit 1
fi
echo -e "${GREEN}✓ Project access confirmed${NC}"

# GitHub CLI 認証を安全に確認するための関数
# GH_TOKEN がある場合は非対話でログインを試行し、ない場合は手動手順を案内して失敗終了する。
ensure_github_auth() {
  if gh auth status -h github.com >/dev/null 2>&1; then
    return 0
  fi

  if [ -n "${GH_TOKEN:-}" ]; then
    echo -e "${YELLOW}GH_TOKEN を使用して GitHub CLI へ非対話ログインを試行します...${NC}"
    if printf '%s' "${GH_TOKEN}" | gh auth login --hostname github.com --with-token >/dev/null 2>&1; then
      if gh auth status -h github.com >/dev/null 2>&1; then
        return 0
      fi
    fi
    echo -e "${RED}❌ GH_TOKEN での GitHub 認証に失敗しました。トークン権限を確認してください。${NC}"
    return 1
  fi

  echo -e "${RED}Error: GitHub CLI が未認証です。${NC}"
  echo -e "${YELLOW}Cloud Shell ではブラウザ自動起動が失敗しやすいため、次のいずれかで認証してください。${NC}"
  echo -e "  1) 手動デバイス認証: gh auth login --hostname github.com --web"
  echo -e "  2) トークン認証: printf '%s' \"\$GH_TOKEN\" | gh auth login --hostname github.com --with-token"
  return 1
}

# GitHub CLI 認証チェック
echo -e "\n${BLUE}=== Checking GitHub CLI authentication ===${NC}"
if ! ensure_github_auth; then
  exit 1
fi
echo -e "${GREEN}✓ GitHub CLI authenticated${NC}"

# プロジェクト番号を取得
PROJECT_NUMBER=$(gcloud projects describe "$PROJECT_ID" --format="value(projectNumber)")

#----------------------------------------
# 1. Artifact Registry 作成
#----------------------------------------
echo -e "\n${BLUE}=== Setting up Artifact Registry ===${NC}"

ensure_artifact_registry_repo() {
  local target_project_id="$1"
  local target_region="$2"
  local target_repo_name="$3"

  gcloud services enable artifactregistry.googleapis.com --project="$target_project_id" --quiet || true

  if gcloud artifacts repositories describe "$target_repo_name" \
    --location="$target_region" \
    --project="$target_project_id" >/dev/null 2>&1; then
    echo -e "${GREEN}✓ Artifact Registry '${target_repo_name}' already exists in ${target_region} (${target_project_id})${NC}"
  else
    echo -e "${YELLOW}Creating Artifact Registry '${target_repo_name}' in ${target_region} (${target_project_id})...${NC}"
    gcloud artifacts repositories create "$target_repo_name" \
      --repository-format=docker \
      --location="$target_region" \
      --project="$target_project_id" \
      --description="Docker repository for ${target_project_id} in ${target_region}" || {
        echo -e "${RED}Failed to create Artifact Registry.${NC}" >&2
        exit 1
      }
    echo -e "${GREEN}✓ Created Artifact Registry '${target_repo_name}' in ${target_region} (${target_project_id})${NC}"
  fi
}

REPO_NAME="$SERVICE_NAME"
ensure_artifact_registry_repo "$PROJECT_ID" "$REGION" "$REPO_NAME"

if [[ "$PROJECT_ID_DEV_VALUE" != "$PROJECT_ID" || "$REGION_DEV_VALUE" != "$REGION" || "$SERVICE_NAME_DEV_VALUE" != "$SERVICE_NAME" ]]; then
  ensure_artifact_registry_repo "$PROJECT_ID_DEV_VALUE" "$REGION_DEV_VALUE" "$SERVICE_NAME_DEV_VALUE"
fi

#----------------------------------------
# 2. Workload Identity Federation セットアップ
#----------------------------------------
echo -e "\n${BLUE}=== Setting up Workload Identity Federation ===${NC}"

# API有効化
echo -e "${YELLOW}Enabling required APIs...${NC}"
echo "Enabling IAM Service Account Credentials API..."
gcloud services enable iamcredentials.googleapis.com --quiet
echo "Enabling Security Token Service API..."
gcloud services enable sts.googleapis.com --quiet
echo "Enabling Cloud Resource Manager API..."
gcloud services enable cloudresourcemanager.googleapis.com --quiet

# デプロイに必要な追加API
echo "Enabling Binary Authorization API..."
gcloud services enable binaryauthorization.googleapis.com --quiet
echo "Enabling Cloud Build API..."
gcloud services enable cloudbuild.googleapis.com --quiet
echo "Enabling Cloud Run API..."
gcloud services enable run.googleapis.com --quiet
echo "Enabling Container Registry API..."
gcloud services enable containerregistry.googleapis.com --quiet
echo "Enabling Identity-Aware Proxy API..."
gcloud services enable iap.googleapis.com --quiet
echo "Enabling Cloud KMS API..."
gcloud services enable cloudkms.googleapis.com --quiet

echo -e "${GREEN}✓ All required APIs enabled${NC}"

# WIF設定（SERVICE_NAMEを使用して統一）
POOL_NAME="${SERVICE_NAME}-pool"
PROVIDER_NAME="${SERVICE_NAME}-provider"
SA_NAME="${SERVICE_NAME}-sa"
SA_EMAIL="${SA_NAME}@${PROJECT_ID}.iam.gserviceaccount.com"
WIF_SERVICE_ACCOUNT_DEV_VALUE="${WIF_SERVICE_ACCOUNT_DEV:-$SA_EMAIL}"

echo -e "\n${BLUE}WIF Configuration:${NC}"
echo -e "  Pool Name: $POOL_NAME"
echo -e "  Provider Name: $PROVIDER_NAME"
echo -e "  Service Account: $SA_EMAIL"

# ステップ1: 現在の状態を確認
echo -e "\n${YELLOW}Step 1: 現在の状態を確認...${NC}"

# プールの状態を確認
echo -e "\n${BLUE}Checking pool status...${NC}"
echo "Executing: gcloud iam workload-identity-pools describe $POOL_NAME --location=global --project=$PROJECT_ID"

# タイムアウト付きでコマンド実行
POOL_STATE=""
if command -v timeout >/dev/null 2>&1; then
    # Linux/macOSでtimeoutコマンドが利用可能な場合
    POOL_STATE=$(timeout 30 gcloud iam workload-identity-pools describe "$POOL_NAME" \
        --location="global" \
        --project="$PROJECT_ID" \
        --format="value(state)" 2>/dev/null || echo "TIMEOUT_OR_ERROR")
else
    # timeoutコマンドが利用できない場合
    POOL_STATE=$(gcloud iam workload-identity-pools describe "$POOL_NAME" \
        --location="global" \
        --project="$PROJECT_ID" \
        --format="value(state)" 2>/dev/null || echo "ERROR")
fi

echo "Pool state result: '$POOL_STATE'"

if [ "$POOL_STATE" = "ACTIVE" ]; then
    echo -e "${GREEN}✓ Pool exists and is active: $POOL_NAME${NC}"
    POOL_EXISTS=true
elif [ "$POOL_STATE" = "DELETED" ]; then
    echo -e "${YELLOW}! Pool exists but is deleted, will recreate with same name: $POOL_NAME${NC}"
    POOL_EXISTS=false
elif [ -z "$POOL_STATE" ]; then
    echo -e "${YELLOW}! Pool does not exist: $POOL_NAME${NC}"
    POOL_EXISTS=false
else
    echo -e "${YELLOW}! Pool state: $POOL_STATE, treating as non-existent${NC}"
    POOL_EXISTS=false
fi

# プロバイダーの一覧を確認
PROVIDER_EXISTS=false
if [ "$POOL_EXISTS" = true ]; then
    echo -e "\n${BLUE}Checking providers...${NC}"
    PROVIDER_STATE=$(gcloud iam workload-identity-pools providers describe "$PROVIDER_NAME" \
        --workload-identity-pool="$POOL_NAME" \
        --location="global" \
        --project="$PROJECT_ID" \
        --format="value(state)" 2>/dev/null)
    
    if [ "$PROVIDER_STATE" = "ACTIVE" ]; then
        echo -e "${GREEN}✓ Provider exists and is active: $PROVIDER_NAME${NC}"
        PROVIDER_EXISTS=true
    else
        echo -e "${YELLOW}! Provider does not exist: $PROVIDER_NAME${NC}"
        PROVIDER_EXISTS=false
    fi
fi

# ステップ2: 既存リソースの処理戦略を決定
echo -e "\n${YELLOW}Step 2: 既存リソース処理戦略を決定...${NC}"
if [ "$POOL_EXISTS" = true ] && [ "$PROVIDER_EXISTS" = true ]; then
    echo -e "${GREEN}✓ プールとプロバイダーが既に存在します。作成処理をスキップして紐付けのみ実行します。${NC}"
    SKIP_POOL_CREATION=true
    SKIP_PROVIDER_CREATION=true
elif [ "$POOL_EXISTS" = true ] && [ "$PROVIDER_EXISTS" = false ]; then
    echo -e "${YELLOW}! プールは存在しますが、プロバイダーが存在しません。既存プールにプロバイダーを新規作成します。${NC}"
    SKIP_POOL_CREATION=true
    SKIP_PROVIDER_CREATION=false
elif [ "$POOL_EXISTS" = false ]; then
    echo -e "${YELLOW}! プールが存在しません。プールとプロバイダーを新規作成します。${NC}"
    SKIP_POOL_CREATION=false
    SKIP_PROVIDER_CREATION=false
else
    echo -e "${YELLOW}! 予期しない状態です。通常の作成処理を実行します。${NC}"
    SKIP_POOL_CREATION=false
    SKIP_PROVIDER_CREATION=false
fi

# ステップ3: サービスアカウントの確認/作成
echo -e "\n${YELLOW}Step 3: サービスアカウントの設定...${NC}"
if ! gcloud iam service-accounts describe "$SA_EMAIL" --project="$PROJECT_ID" &>/dev/null; then
    echo "Creating service account..."
    gcloud iam service-accounts create "$SA_NAME" \
        --display-name="${SERVICE_NAME}" \
        --project="$PROJECT_ID"
fi

echo -e "${GREEN}✓ Service account ready: $SA_EMAIL${NC}"

# ステップ4: プール作成処理
if [ "$SKIP_POOL_CREATION" = false ]; then
    echo -e "\n${YELLOW}Step 4: プールを新規作成中...${NC}"
    echo "Creating workload identity pool: $POOL_NAME"

    # プール作成を実行し、既に存在する場合のエラーをハンドリング
    CREATE_RESULT=$(gcloud iam workload-identity-pools create "$POOL_NAME" \
        --location="global" \
        --display-name="${SERVICE_NAME}" \
        --project="$PROJECT_ID" 2>&1)
    CREATE_EXIT_CODE=$?
    
    if [ $CREATE_EXIT_CODE -eq 0 ]; then
        echo "Waiting for pool creation..."
        sleep 10
        echo -e "${GREEN}✓ プール作成完了: $POOL_NAME${NC}"
    else
        # ALREADY_EXISTSエラーの場合は既存として処理
        if echo "$CREATE_RESULT" | grep -q "ALREADY_EXISTS"; then
            echo -e "${YELLOW}プールが既に存在するようです。既存状態を確認中...${NC}"
            
            # 既存プールの状態確認
            EXISTING_POOL_STATE=$(gcloud iam workload-identity-pools describe "$POOL_NAME" \
                --location="global" \
                --project="$PROJECT_ID" \
                --format="value(state)" 2>&1)
            DESCRIBE_EXIT_CODE=$?
            
            if [ $DESCRIBE_EXIT_CODE -eq 0 ] && [ "$EXISTING_POOL_STATE" = "ACTIVE" ]; then
                echo -e "${GREEN}✓ プールは既に存在し、アクティブです: $POOL_NAME${NC}"
                POOL_EXISTS=true
                SKIP_POOL_CREATION=true
            elif [ $DESCRIBE_EXIT_CODE -eq 0 ] && [ -n "$EXISTING_POOL_STATE" ]; then
                echo -e "${YELLOW}! プールは存在しますが、状態が予期しないものです: $EXISTING_POOL_STATE${NC}"
                echo -e "${YELLOW}続行しますが、プロバイダー作成時に問題が発生する可能性があります。${NC}"
                POOL_EXISTS=true
                SKIP_POOL_CREATION=true
            else
                echo -e "${RED}❌ プールの状態確認に失敗しました${NC}"
                echo "確認エラー: $EXISTING_POOL_STATE"
                exit 1
            fi
        else
            echo -e "${RED}❌ プール作成に失敗しました（既存以外のエラー）${NC}"
            echo "エラー内容: $CREATE_RESULT"
            exit 1
        fi
    fi
else
    echo -e "\n${GREEN}Step 4: プールは既に存在しています。作成をスキップします。${NC}"
    echo -e "   既存プール: $POOL_NAME"
fi

# ステップ5: プロバイダー作成処理
if [ "$SKIP_PROVIDER_CREATION" = false ]; then
    echo -e "\n${YELLOW}Step 5: プロバイダーを新規作成中...${NC}"
    echo "Creating provider in pool: $POOL_NAME"
    echo "Provider name: $PROVIDER_NAME"
    
    # プールの存在を再確認（Step 4で状態が変わった可能性があるため）
    CURRENT_POOL_STATE=$(gcloud iam workload-identity-pools describe "$POOL_NAME" \
        --location="global" \
        --project="$PROJECT_ID" \
        --format="value(state)" 2>/dev/null)
    
    if [ "$CURRENT_POOL_STATE" != "ACTIVE" ]; then
        echo -e "${RED}❌ プールが見つからないか、アクティブではありません: $POOL_NAME${NC}"
        echo -e "${YELLOW}プール状態: $CURRENT_POOL_STATE${NC}"
        exit 1
    fi
    
    # GitHub リポジトリが設定されている場合は属性条件付きで作成
    if [ -n "$GITHUB_REPO" ]; then
        echo "Creating provider with GitHub repository condition: $GITHUB_REPO"
        if gcloud iam workload-identity-pools providers create-oidc "$PROVIDER_NAME" \
            --workload-identity-pool="$POOL_NAME" \
            --location="global" \
            --project="$PROJECT_ID" \
            --issuer-uri="https://token.actions.githubusercontent.com" \
            --attribute-mapping="google.subject=assertion.sub,attribute.repository=assertion.repository,attribute.actor=assertion.actor,attribute.aud=assertion.aud" \
            --attribute-condition="assertion.repository=='${GITHUB_REPO}'" 2>/dev/null; then
            echo -e "${GREEN}✓ プロバイダー作成完了（リポジトリ条件付き）: $PROVIDER_NAME${NC}"
        else
            echo -e "${YELLOW}リポジトリ条件付き作成に失敗。条件なしで再試行中...${NC}"
            if gcloud iam workload-identity-pools providers create-oidc "$PROVIDER_NAME" \
                --workload-identity-pool="$POOL_NAME" \
                --location="global" \
                --project="$PROJECT_ID" \
                --issuer-uri="https://token.actions.githubusercontent.com" \
                --attribute-mapping="google.subject=assertion.sub,attribute.repository=assertion.repository,attribute.actor=assertion.actor,attribute.aud=assertion.aud" 2>/dev/null; then
                echo -e "${GREEN}✓ プロバイダー作成完了（条件なし）: $PROVIDER_NAME${NC}"
            else
                # 既存チェック
                EXISTING_PROVIDER_STATE=$(gcloud iam workload-identity-pools providers describe "$PROVIDER_NAME" \
                    --workload-identity-pool="$POOL_NAME" \
                    --location="global" \
                    --project="$PROJECT_ID" \
                    --format="value(state)" 2>/dev/null)
                
                if [ "$EXISTING_PROVIDER_STATE" = "ACTIVE" ]; then
                    echo -e "${GREEN}✓ プロバイダーは既に存在していました: $PROVIDER_NAME${NC}"
                else
                    echo -e "${RED}❌ プロバイダー作成に失敗しました${NC}"
                    exit 1
                fi
            fi
        fi
    else
        echo "Creating provider without repository condition (GitHub repo not detected)"
        if gcloud iam workload-identity-pools providers create-oidc "$PROVIDER_NAME" \
            --workload-identity-pool="$POOL_NAME" \
            --location="global" \
            --project="$PROJECT_ID" \
            --issuer-uri="https://token.actions.githubusercontent.com" \
            --attribute-mapping="google.subject=assertion.sub,attribute.repository=assertion.repository,attribute.actor=assertion.actor,attribute.aud=assertion.aud" 2>/dev/null; then
            echo -e "${GREEN}✓ プロバイダー作成完了（条件なし）: $PROVIDER_NAME${NC}"
        else
            # 既存チェック
            EXISTING_PROVIDER_STATE=$(gcloud iam workload-identity-pools providers describe "$PROVIDER_NAME" \
                --workload-identity-pool="$POOL_NAME" \
                --location="global" \
                --project="$PROJECT_ID" \
                --format="value(state)" 2>/dev/null)
            
            if [ "$EXISTING_PROVIDER_STATE" = "ACTIVE" ]; then
                echo -e "${GREEN}✓ プロバイダーは既に存在していました: $PROVIDER_NAME${NC}"
            else
                echo -e "${RED}❌ プロバイダー作成に失敗しました${NC}"
                exit 1
            fi
        fi
    fi
else
    echo -e "\n${GREEN}Step 5: プロバイダーは既に存在しています。作成をスキップします。${NC}"
    echo -e "   既存プロバイダー: $PROVIDER_NAME (Pool: $POOL_NAME)"
fi

# ステップ6: IAMバインディングを追加
echo -e "\n${YELLOW}Step 6: IAMバインディングを追加...${NC}"

# まず、サービスアカウントに必要な権限を付与
ROLES=(
    "roles/run.admin"
    "roles/run.developer"
    "roles/cloudbuild.builds.editor"
    "roles/secretmanager.secretAccessor"
    "roles/artifactregistry.writer"
    "roles/bigquery.dataViewer"
    "roles/bigquery.metadataViewer"
    "roles/cloudsql.client"
    "roles/iam.serviceAccountUser"
    "roles/storage.admin"
    "roles/iap.admin"
    "roles/resourcemanager.projectIamAdmin"
    "roles/iam.workloadIdentityUser"
)
for role in "${ROLES[@]}"; do
    echo "Granting $role..."
    gcloud projects add-iam-policy-binding "$PROJECT_ID" \
        --member="serviceAccount:$SA_EMAIL" \
        --role="$role" \
        --quiet
done

# Workload Identityバインディングを追加（GitHub Repo全体に対して）
if [ -n "$GITHUB_REPO" ]; then
    echo "Adding Workload Identity binding for repository: $GITHUB_REPO"
    gcloud iam service-accounts add-iam-policy-binding "$SA_EMAIL" \
        --project="$PROJECT_ID" \
        --role="roles/iam.workloadIdentityUser" \
        --member="principalSet://iam.googleapis.com/projects/${PROJECT_NUMBER}/locations/global/workloadIdentityPools/${POOL_NAME}/*"
else
    echo -e "${YELLOW}! GitHub repo not detected, using wildcard binding${NC}"
    gcloud iam service-accounts add-iam-policy-binding "$SA_EMAIL" \
        --project="$PROJECT_ID" \
        --role="roles/iam.workloadIdentityUser" \
        --member="principalSet://iam.googleapis.com/projects/${PROJECT_NUMBER}/locations/global/workloadIdentityPools/${POOL_NAME}/*"
fi

echo -e "${GREEN}✓ WIF IAM bindings configured${NC}"

# ステップ7: Workload Identity Provider の attribute condition チェックと修正
echo -e "\n${YELLOW}Step 7: Workload Identity Provider設定の確認と修正...${NC}"

# 現在のattribute conditionを取得
echo "Checking current attribute condition..."
CURRENT_CONDITION=$(gcloud iam workload-identity-pools providers describe "$PROVIDER_NAME" \
    --workload-identity-pool="$POOL_NAME" \
    --location="global" \
    --project="$PROJECT_ID" \
    --format="value(attributeCondition)" 2>/dev/null || echo "")

EXPECTED_CONDITION="assertion.repository=='${GITHUB_REPO}'"

echo "Current condition: '$CURRENT_CONDITION'"
echo "Expected condition: '$EXPECTED_CONDITION'"

if [ "$CURRENT_CONDITION" = "$EXPECTED_CONDITION" ]; then
    echo -e "${GREEN}✓ Attribute condition is correctly set${NC}"
else
    echo -e "${YELLOW}! Attribute condition needs to be updated${NC}"
    echo "Updating Workload Identity Provider attribute condition..."
    
    if gcloud iam workload-identity-pools providers update-oidc "$PROVIDER_NAME" \
        --workload-identity-pool="$POOL_NAME" \
        --location="global" \
        --project="$PROJECT_ID" \
        --attribute-condition="$EXPECTED_CONDITION" 2>/dev/null; then
        echo -e "${GREEN}✓ Attribute condition updated successfully${NC}"
        
        # 更新後の確認
        echo "Waiting for update to propagate..."
        sleep 5
        
        UPDATED_CONDITION=$(gcloud iam workload-identity-pools providers describe "$PROVIDER_NAME" \
            --workload-identity-pool="$POOL_NAME" \
            --location="global" \
            --project="$PROJECT_ID" \
            --format="value(attributeCondition)" 2>/dev/null || echo "")
        
        if [ "$UPDATED_CONDITION" = "$EXPECTED_CONDITION" ]; then
            echo -e "${GREEN}✓ Attribute condition verification successful${NC}"
        else
            echo -e "${YELLOW}! Attribute condition verification failed. Manual check may be needed.${NC}"
        fi
    else
        echo -e "${RED}❌ Failed to update attribute condition${NC}"
        echo -e "${YELLOW}Please manually update the attribute condition in GCP Console:${NC}"
        echo -e "  Pool: $POOL_NAME"
        echo -e "  Provider: $PROVIDER_NAME"
        echo -e "  Condition: $EXPECTED_CONDITION"
    fi
fi

# ステップ8: サービスアカウントのIAMポリシー確認
echo -e "\n${YELLOW}Step 8: サービスアカウントIAMポリシーの確認...${NC}"
echo "Checking IAM policy for service account: $SA_EMAIL"

IAM_POLICY=$(gcloud iam service-accounts get-iam-policy "$SA_EMAIL" --project="$PROJECT_ID" --format="json" 2>/dev/null || echo "{}")

if [ "$IAM_POLICY" != "{}" ]; then
    WIF_BINDINGS=$(echo "$IAM_POLICY" | jq -r '.bindings[]? | select(.role=="roles/iam.workloadIdentityUser") | .members[]?' 2>/dev/null || echo "")
    
    if [ -n "$WIF_BINDINGS" ]; then
        echo -e "${GREEN}✓ Workload Identity bindings found:${NC}"
        echo "$WIF_BINDINGS" | while read -r binding; do
            echo "  - $binding"
        done
    else
        echo -e "${YELLOW}! No Workload Identity bindings found${NC}"
    fi
else
    echo -e "${YELLOW}! Could not retrieve IAM policy${NC}"
fi

echo -e "${GREEN}✓ Workload Identity configuration verification completed${NC}"

#----------------------------------------
# 3. Secret Manager 設定
#----------------------------------------
echo -e "\n${BLUE}=== Setting up Secret Manager ===${NC}"

# Secret Manager API有効化
echo -e "${YELLOW}Enabling Secret Manager API...${NC}"
if gcloud services enable secretmanager.googleapis.com --quiet; then
    echo -e "${GREEN}✓ Secret Manager API enabled${NC}"
else
    echo -e "${RED}❌ Failed to enable Secret Manager API${NC}"
    exit 1
fi

# 一時ファイル作成
echo -e "${YELLOW}Creating temporary file for secret content...${NC}"
TEMP_FILE=$(mktemp)
trap "rm -f $TEMP_FILE" EXIT
echo "Temporary file: $TEMP_FILE"

#----------------------------------------
# JSON 認証情報を base64 化（./config/.secrets/*.json を全取得）
#----------------------------------------
echo -e "${YELLOW}Converting all ./config/.secrets/*.json files to base64...${NC}"

# .env を走査し「値が ./config/.secrets/～.json の行」だけ抽出
while IFS='=' read -r var value; do
  # 空行・コメント行を除外
  [[ -z "$var" || "$var" =~ ^[[:space:]]*# ]] && continue

  # 前後の空白・クォートを落として値を正規化
  value=$(echo "$value" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' -e 's/^["'"'"']//' -e 's/["'"'"']$//')

  # パスが ./config/.secrets/xxx.json なら対象
  if [[ "$value" == ./config/.secrets/*.json ]]; then
    file_path="${PROJECT_ROOT}/${value#./}"   # 絶対パスへ変換

    if [[ -f "$file_path" ]]; then
      echo "  • $var  →  $file_path"
      b64=$(base64 -w 0 "$file_path")
      echo "${var}_BASE64=${b64}" >> "$TEMP_FILE"
    else
      echo -e "${YELLOW}  ! File not found, skipped: ${file_path}${NC}"
    fi
  fi
done < "$ENV_FILE"

echo -e "${GREEN}✓ All matching credential files (if any) converted & appended${NC}"

# .env の中身を追記（コメント・空行除外）
echo -e "${YELLOW}Adding environment variables to secret...${NC}"
if [[ -f "$ENV_FILE" ]]; then
    # ENVIRONMENT行を除外して追記
    ENV_CONTENT=$(grep -v '^#' "$ENV_FILE" | grep -v '^[[:space:]]*$' | grep -v '^ENVIRONMENT=' || true)
    if [[ -n "$ENV_CONTENT" ]]; then
        echo "$ENV_CONTENT" >> "$TEMP_FILE"
        echo "ENVIRONMENT=production" >> "$TEMP_FILE"   # 必ずproductionで上書き
        echo -e "${GREEN}✓ Environment variables added (ENVIRONMENT=production enforced)${NC}"
    else
        echo -e "${YELLOW}! No environment variables found in .env file${NC}"
    fi
else
    echo -e "${RED}❌ .env file not found: $ENV_FILE${NC}"
    exit 1
fi

# Secret内容の確認
echo -e "\n${BLUE}Secret content preview:${NC}"
echo "--- First 5 lines ---"
head -5 "$TEMP_FILE" | sed 's/=.*/=***/'
echo "--- Total lines: $(wc -l < "$TEMP_FILE") ---"

# Secret Manager に登録（production / development）
upsert_secret_and_bindings() {
  local target_secret_id="$1"
  local target_project_id="$2"
  local target_wif_service_account="$3"
  local target_project_number=""
  local default_compute_sa=""

  echo -e "\n${YELLOW}Creating/updating Secret Manager: ${target_secret_id} (project=${target_project_id})${NC}"

  if gcloud secrets describe "$target_secret_id" --project="$target_project_id" &>/dev/null; then
    echo -e "${YELLOW}Secret exists, updating with new version...${NC}"
    if gcloud secrets versions add "$target_secret_id" --data-file="$TEMP_FILE" --project="$target_project_id"; then
      echo -e "${GREEN}✓ Secret updated successfully${NC}"
    else
      echo -e "${RED}❌ Failed to update secret${NC}"
      exit 1
    fi
  else
    echo -e "${YELLOW}Creating new secret...${NC}"
    if gcloud secrets create "$target_secret_id" \
      --replication-policy="automatic" \
      --data-file="$TEMP_FILE" \
      --project="$target_project_id"; then
      echo -e "${GREEN}✓ Secret created successfully${NC}"
    else
      echo -e "${RED}❌ Failed to create secret${NC}"
      exit 1
    fi
  fi

  echo -e "${YELLOW}Setting up IAM permissions for Secret Manager...${NC}"
  target_project_number=$(gcloud projects describe "$target_project_id" --format="value(projectNumber)")
  default_compute_sa="${target_project_number}-compute@developer.gserviceaccount.com"

  echo "Granting Secret Manager access to: $default_compute_sa"
  if gcloud secrets add-iam-policy-binding "$target_secret_id" \
    --member="serviceAccount:${default_compute_sa}" \
    --role="roles/secretmanager.secretAccessor" \
    --project="$target_project_id" \
    --quiet; then
      echo -e "${GREEN}✓ Default service account permissions granted${NC}"
  else
      echo -e "${RED}❌ Failed to grant permissions to default service account${NC}"
      exit 1
  fi

  echo "Granting Secret Manager access to: $target_wif_service_account"
  if gcloud secrets add-iam-policy-binding "$target_secret_id" \
    --member="serviceAccount:${target_wif_service_account}" \
    --role="roles/secretmanager.secretAccessor" \
    --project="$target_project_id" \
    --quiet; then
      echo -e "${GREEN}✓ WIF service account permissions granted${NC}"
  else
      echo -e "${RED}❌ Failed to grant permissions to WIF service account${NC}"
      exit 1
  fi
}

upsert_secret_and_bindings "$SECRET_ID" "$PROJECT_ID" "$SA_EMAIL"

if [[ "$SECRET_ID_DEV_VALUE" != "$SECRET_ID" || "$PROJECT_ID_DEV_VALUE" != "$PROJECT_ID" || "$WIF_SERVICE_ACCOUNT_DEV_VALUE" != "$SA_EMAIL" ]]; then
  upsert_secret_and_bindings "$SECRET_ID_DEV_VALUE" "$PROJECT_ID_DEV_VALUE" "$WIF_SERVICE_ACCOUNT_DEV_VALUE"
fi

echo -e "${GREEN}✓ Secret Manager completely configured${NC}"

#----------------------------------------
# 4. GitHub Secrets 設定
#----------------------------------------
echo -e "\n${BLUE}=== Setting up GitHub Secrets ===${NC}"
# GitHub CLI 認証チェック
if ! ensure_github_auth; then
  exit 1
fi

# GitHub repo確認
echo -e "${YELLOW}Checking GitHub repository...${NC}"
if [ -z "$GITHUB_REPO" ]; then
    echo -e "${RED}Error: GitHub repo を取得できませんでした。${NC}" >&2
    echo -e "${YELLOW}現在のディレクトリでgh repo viewを実行します...${NC}"
    gh repo view || {
        echo -e "${RED}❌ GitHub repositoryにアクセスできません${NC}"
        echo -e "${YELLOW}対処方法:${NC}"
        echo -e "1. 正しいGitHubリポジトリディレクトリにいることを確認してください"
        echo -e "2. gh auth loginで認証していることを確認してください"
        echo -e "3. リポジトリがGitHubに存在することを確認してください"
        exit 1
    }
else
    echo -e "${GREEN}✓ Target GitHub repo: ${GITHUB_REPO}${NC}"
fi

# WIF Provider設定値を生成
WIF_PROVIDER="projects/${PROJECT_NUMBER}/locations/global/workloadIdentityPools/${POOL_NAME}/providers/${PROVIDER_NAME}"
VPC_CONNECTOR_VALUE="${VPC_CONNECTOR:-gooday-serverless}"

# 開発環境用の上書き変数
WIF_PROVIDER_DEV_VALUE="${WIF_PROVIDER_DEV:-$WIF_PROVIDER}"
VPC_CONNECTOR_DEV_VALUE="${VPC_CONNECTOR_DEV:-$VPC_CONNECTOR_VALUE}"
ENVIRONMENT_PRODUCTION_VALUE="${ENVIRONMENT_PRODUCTION:-production}"
ENVIRONMENT_DEVELOPMENT_VALUE="${ENVIRONMENT_DEVELOPMENT:-development}"
GOOGLE_APPLICATION_CREDENTIALS_REF="projects/${PROJECT_ID}/secrets/${SECRET_ID}/versions/latest"
GOOGLE_APPLICATION_CREDENTIALS_REF_DEV="projects/${PROJECT_ID_DEV_VALUE}/secrets/${SECRET_ID_DEV_VALUE}/versions/latest"

# GitHub Secret 登録関数（repo / environment 共通）
set_github_secret() {
  local secret_name="$1"
  local secret_value="$2"
  local target_env="${3:-}"

  if [[ -z "$target_env" ]]; then
    echo "Setting ${secret_name} (repository)..."
    if echo -n "$secret_value" | gh secret set "$secret_name" --repo "$GITHUB_REPO"; then
      echo -e "${GREEN}✓ Set ${secret_name} (repository)${NC}"
    else
      echo -e "${RED}❌ Failed to set ${secret_name} (repository)${NC}"
      exit 1
    fi
    return
  fi

  echo "Setting ${secret_name} (${target_env})..."
  if echo -n "$secret_value" | gh secret set "$secret_name" --repo "$GITHUB_REPO" --env "$target_env"; then
    echo -e "${GREEN}✓ Set ${secret_name} (${target_env})${NC}"
  else
    echo -e "${RED}❌ Failed to set ${secret_name} (${target_env})${NC}"
    exit 1
  fi
}

# GitHub Environment 作成/更新（存在しない場合もここで作成）
ensure_github_environment() {
  local env_name="$1"

  echo "Ensuring GitHub Environment: ${env_name}"
  if gh api \
    --method PUT \
    -H "Accept: application/vnd.github+json" \
    "repos/${GITHUB_REPO}/environments/${env_name}" >/dev/null; then
    echo -e "${GREEN}✓ Environment ready: ${env_name}${NC}"
  else
    echo -e "${RED}❌ Failed to ensure environment: ${env_name}${NC}"
    exit 1
  fi
}

echo -e "\n${BLUE}GitHub Secrets to be set:${NC}"
echo -e "  PROJECT_ID: $PROJECT_ID"
echo -e "  REGION: $REGION"
echo -e "  SERVICE_NAME: $SERVICE_NAME"
echo -e "  SERVICE_NAME(development): $SERVICE_NAME_DEV_VALUE"
echo -e "  ENVIRONMENT(production): ${ENVIRONMENT_PRODUCTION_VALUE}"
echo -e "  ENVIRONMENT(development): ${ENVIRONMENT_DEVELOPMENT_VALUE}"
echo -e "  SECRET_ID: $SECRET_ID"
echo -e "  SECRET_ID(development): ${SECRET_ID_DEV_VALUE}"
echo -e "  WIF_PROVIDER: $WIF_PROVIDER"
echo -e "  WIF_SERVICE_ACCOUNT: $SA_EMAIL"
echo -e "  VPC_CONNECTOR: $VPC_CONNECTOR_VALUE"
echo -e "  ENABLE_IAP: false"

echo -e "\n${YELLOW}Setting up GitHub Secrets...${NC}"

# 既存互換: リポジトリ全体のSecrets登録を継続
set_github_secret "PROJECT_ID" "$PROJECT_ID"
set_github_secret "REGION" "$REGION"
set_github_secret "SERVICE_NAME" "$SERVICE_NAME"
set_github_secret "ENVIRONMENT" "$ENVIRONMENT_PRODUCTION_VALUE"
set_github_secret "SECRET_ID" "$SECRET_ID"
set_github_secret "WIF_PROVIDER" "$WIF_PROVIDER"
set_github_secret "WIF_SERVICE_ACCOUNT" "$SA_EMAIL"
set_github_secret "VPC_CONNECTOR" "$VPC_CONNECTOR_VALUE"
set_github_secret "ENABLE_IAP" "false"
set_github_secret "GOOGLE_APPLICATION_CREDENTIALS" "$GOOGLE_APPLICATION_CREDENTIALS_REF"

# deploy.yml の環境分離に合わせて Environment Secrets を登録
ensure_github_environment "production"
ensure_github_environment "development"

# production Environment
set_github_secret "PROJECT_ID" "$PROJECT_ID" "production"
set_github_secret "REGION" "$REGION" "production"
set_github_secret "SERVICE_NAME" "$SERVICE_NAME" "production"
set_github_secret "ENVIRONMENT" "$ENVIRONMENT_PRODUCTION_VALUE" "production"
set_github_secret "SECRET_ID" "$SECRET_ID" "production"
set_github_secret "WIF_PROVIDER" "$WIF_PROVIDER" "production"
set_github_secret "WIF_SERVICE_ACCOUNT" "$SA_EMAIL" "production"
set_github_secret "VPC_CONNECTOR" "$VPC_CONNECTOR_VALUE" "production"
set_github_secret "ENABLE_IAP" "false" "production"
set_github_secret "GOOGLE_APPLICATION_CREDENTIALS" "$GOOGLE_APPLICATION_CREDENTIALS_REF" "production"

# development Environment（*_DEV 変数があれば優先）
set_github_secret "PROJECT_ID" "$PROJECT_ID_DEV_VALUE" "development"
set_github_secret "REGION" "$REGION_DEV_VALUE" "development"
set_github_secret "SERVICE_NAME" "$SERVICE_NAME_DEV_VALUE" "development"
set_github_secret "ENVIRONMENT" "$ENVIRONMENT_DEVELOPMENT_VALUE" "development"
set_github_secret "SECRET_ID" "$SECRET_ID_DEV_VALUE" "development"
set_github_secret "WIF_PROVIDER" "$WIF_PROVIDER_DEV_VALUE" "development"
set_github_secret "WIF_SERVICE_ACCOUNT" "$WIF_SERVICE_ACCOUNT_DEV_VALUE" "development"
set_github_secret "VPC_CONNECTOR" "$VPC_CONNECTOR_DEV_VALUE" "development"
set_github_secret "ENABLE_IAP" "false" "development"
set_github_secret "GOOGLE_APPLICATION_CREDENTIALS" "$GOOGLE_APPLICATION_CREDENTIALS_REF_DEV" "development"

echo -e "${GREEN}✓ All GitHub Secrets configured successfully (repository + environments)${NC}"

#----------------------------------------
# 5. deploy.yml の更新
#----------------------------------------
DEPLOY_YML="${PROJECT_ROOT}/.github/workflows/deploy.yml"

if [[ -f "$DEPLOY_YML" ]]; then
  echo -e "\n${BLUE}=== Updating deploy.yml ===${NC}"
  
  # バックアップ作成
  cp "$DEPLOY_YML" "${DEPLOY_YML}.bak"
  
  # deploy.ymlにSecret Manager統合ステップが存在しない場合は追加
  if ! grep -q "Load secrets from Secret Manager" "$DEPLOY_YML"; then
    echo -e "${YELLOW}Adding Secret Manager integration to deploy.yml...${NC}"
    
    # 一時ファイルを作成して新しい内容を書き込む
    TMP_YML=$(mktemp)
    
    awk '
    /- name: Configure Docker/ {
      print "    - name: Load secrets from Secret Manager"
      print "      id: secrets"
      print "      uses: google-github-actions/get-secretmanager-secrets@v2"
      print "      with:"
      print "        secrets: |"
      print "          app_config:${{ secrets.GOOGLE_APPLICATION_CREDENTIALS }}"
      print ""
      print "    - name: Parse and set environment variables"
      print "      run: |"
      print "        # Parse the secret and export as environment variables"
      print "        echo \"${{ steps.secrets.outputs.app_config }}\" | while IFS=\"=\" read -r key value; do"
      print "          echo \"${key}=${value}\" >> $GITHUB_ENV"
      print "        done"
      print ""
    }
    { print }
    ' "$DEPLOY_YML" > "$TMP_YML"
    
    mv "$TMP_YML" "$DEPLOY_YML"
    echo -e "${GREEN}✓ Updated deploy.yml with Secret Manager integration${NC}"
  else
    echo -e "${GREEN}✓ deploy.yml already has Secret Manager integration${NC}"
  fi
fi

#----------------------------------------
# サマリー表示
#----------------------------------------
echo -e "\n${GREEN}=== Setup completed successfully! ===${NC}"
echo -e "\n${BLUE}Summary:${NC}"
echo -e "  ${GREEN}✓${NC} Artifact Registry: ${REPO_NAME} in ${REGION}"
echo -e "  ${GREEN}✓${NC} Artifact Registry (development): ${SERVICE_NAME_DEV_VALUE} in ${REGION_DEV_VALUE} (${PROJECT_ID_DEV_VALUE})"
echo -e "  ${GREEN}✓${NC} Workload Identity Federation: Pool & Provider configured"
echo -e "  ${GREEN}✓${NC} Secret Manager: ${SECRET_ID}"
echo -e "  ${GREEN}✓${NC} Secret Manager (development): ${SECRET_ID_DEV_VALUE} (${PROJECT_ID_DEV_VALUE})"
echo -e "  ${GREEN}✓${NC} GitHub Secrets: Complete configuration set"
echo -e "  ${GREEN}✓${NC} IAM: Permissions configured for WIF and Cloud Run"

echo -e "\n${BLUE}Workload Identity Federation:${NC}"
if [ "$SKIP_POOL_CREATION" = true ]; then
    echo -e "  プール: ${GREEN}既存を使用${NC} ($POOL_NAME)"
else
    echo -e "  プール: ${YELLOW}新規作成${NC} ($POOL_NAME)"
fi

if [ "$SKIP_PROVIDER_CREATION" = true ]; then
    echo -e "  プロバイダー: ${GREEN}既存を使用${NC} ($PROVIDER_NAME)"
else
    echo -e "  プロバイダー: ${YELLOW}新規作成${NC} ($PROVIDER_NAME)"
fi

echo -e "\n${BLUE}GitHub Secrets configured:${NC}"
echo -e "  - PROJECT_ID"
echo -e "  - REGION"
echo -e "  - SERVICE_NAME"
echo -e "  - ENVIRONMENT"
echo -e "  - SECRET_ID"
echo -e "  - WIF_PROVIDER"
echo -e "  - WIF_SERVICE_ACCOUNT"
echo -e "  - ENABLE_IAP"
echo -e "  - GOOGLE_APPLICATION_CREDENTIALS (Secret Manager reference)"

echo -e "\n${BLUE}Secret Manager contains:${NC}"
echo -e "  - All environment variables from .env"
if [[ "$GOOGLE_CREDENTIALS_TYPE" == "file" ]]; then
  echo -e "  - GOOGLE_APPLICATION_CREDENTIALS_BASE64 (converted from file)"
fi

echo -e "\n${BLUE}WIF Configuration:${NC}"
echo -e "  WIF_PROVIDER=${WIF_PROVIDER}"
echo -e "  WIF_SERVICE_ACCOUNT=${SA_EMAIL}"

echo -e "\n${BLUE}確認用コマンド:${NC}"
echo "# プールの確認"
echo "gcloud iam workload-identity-pools describe $POOL_NAME --location=global --project=$PROJECT_ID"
echo ""
echo "# プロバイダーの確認"
echo "gcloud iam workload-identity-pools providers describe $PROVIDER_NAME --workload-identity-pool=$POOL_NAME --location=global --project=$PROJECT_ID"
echo ""
echo "# サービスアカウントの権限確認"
echo "gcloud iam service-accounts get-iam-policy $SA_EMAIL --project=$PROJECT_ID"

echo -e "\n${YELLOW}Next steps:${NC}"
echo -e "1. Commit and push the updated deploy.yml"
echo -e "2. Your GitHub Actions workflow will use WIF authentication"
echo -e "3. Cloud Run will have access to all secrets via Secret Manager"
echo -e "4. WIF eliminates the need for service account keys"

echo -e "\n${GREEN}All done! 🎉${NC}"
