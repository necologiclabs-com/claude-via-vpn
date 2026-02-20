#!/usr/bin/env bash
set -euo pipefail

# =============================================================================
# MFA認証で一時認証情報を取得し、mainプロファイルに設定
# IAM User: AABG-CF-Runner
# Account: <YOUR_ACCOUNT_ID>
# =============================================================================

ACCOUNT_ID="<YOUR_ACCOUNT_ID>"
IAM_USER="AABG-CF-Runner"
PROFILE_LONG_TERM="main-long-term"
PROFILE_MAIN="main"

echo "========================================="
echo " MFA認証 - 一時認証情報取得"
echo "========================================="
echo " IAM User: ${IAM_USER}"
echo " Account:  ${ACCOUNT_ID}"
echo "========================================="

# MFA ARN を取得（環境変数 > 自動取得の順）
echo ""
echo "[1/4] MFAデバイスARNを取得中..."

if [ -n "${MFA_DEVICE_ARN:-}" ]; then
    # 環境変数で指定された場合
    MFA_SERIAL="${MFA_DEVICE_ARN}"
    echo "  MFA ARN: ${MFA_SERIAL} (環境変数から取得)"
else
    # 自動取得を試みる
    MFA_SERIAL=$(aws iam list-mfa-devices \
        --user-name "${IAM_USER}" \
        --profile "${PROFILE_LONG_TERM}" \
        --query 'MFADevices[0].SerialNumber' \
        --output text 2>/dev/null || echo "")

    if [ -z "$MFA_SERIAL" ] || [ "$MFA_SERIAL" = "None" ]; then
        # 自動取得失敗時はデフォルトARNを使用
        MFA_SERIAL="arn:aws:iam::${ACCOUNT_ID}:mfa/${IAM_USER}"
        echo "  ⚠️  自動取得失敗（権限不足）- デフォルトARNを使用します"
        echo "  MFA ARN: ${MFA_SERIAL}"
        echo ""
        echo "  ※ MFA ARNが異なる場合は、環境変数で指定してください:"
        echo "     export MFA_DEVICE_ARN='arn:aws:iam::<YOUR_ACCOUNT_ID>:mfa/<YOUR_IAM_USER>'"
    else
        echo "  MFA ARN: ${MFA_SERIAL} (自動取得)"
    fi
fi

# MFAコード入力
echo ""
echo "[2/4] MFAコードを入力してください"
read -p "MFAコード (6桁): " MFA_CODE

if [ -z "$MFA_CODE" ] || [ ${#MFA_CODE} -ne 6 ]; then
    echo "エラー: 有効な6桁のMFAコードを入力してください" >&2
    exit 1
fi

# 一時認証情報を取得（12時間有効）
echo ""
echo "[3/4] 一時認証情報を取得中（12時間有効）..."
CREDENTIALS=$(aws sts get-session-token \
    --serial-number "${MFA_SERIAL}" \
    --token-code "${MFA_CODE}" \
    --profile "${PROFILE_LONG_TERM}" \
    --duration-seconds 43200 \
    --output json 2>&1)

if [ $? -ne 0 ]; then
    echo "エラー: 一時認証情報の取得に失敗しました" >&2
    echo "${CREDENTIALS}" >&2
    exit 1
fi

# jq なしでJSONをパース（grep + sed）
ACCESS_KEY=$(echo "$CREDENTIALS" | grep -o '"AccessKeyId"[[:space:]]*:[[:space:]]*"[^"]*"' | sed 's/.*"\([^"]*\)".*/\1/')
SECRET_KEY=$(echo "$CREDENTIALS" | grep -o '"SecretAccessKey"[[:space:]]*:[[:space:]]*"[^"]*"' | sed 's/.*"\([^"]*\)".*/\1/')
SESSION_TOKEN=$(echo "$CREDENTIALS" | grep -o '"SessionToken"[[:space:]]*:[[:space:]]*"[^"]*"' | sed 's/.*"\([^"]*\)".*/\1/')
EXPIRATION=$(echo "$CREDENTIALS" | grep -o '"Expiration"[[:space:]]*:[[:space:]]*"[^"]*"' | sed 's/.*"\([^"]*\)".*/\1/')

# ~/.aws/credentials の [main] プロファイルを更新
echo ""
echo "[4/4] ~/.aws/credentials の [${PROFILE_MAIN}] プロファイルを更新中..."

# バックアップ
cp ~/.aws/credentials ~/.aws/credentials.backup.$(date +%Y%m%d_%H%M%S)

# [main] セクションを削除して再作成
grep -v "^\[${PROFILE_MAIN}\]" ~/.aws/credentials | \
    awk -v profile="${PROFILE_MAIN}" '
        /^\[/ { in_main=0 }
        /^\['"${PROFILE_MAIN}"'\]/ { in_main=1; next }
        !in_main { print }
    ' > ~/.aws/credentials.tmp

cat >> ~/.aws/credentials.tmp <<EOF

[${PROFILE_MAIN}]
aws_access_key_id = ${ACCESS_KEY}
aws_secret_access_key = ${SECRET_KEY}
aws_session_token = ${SESSION_TOKEN}
# Expires: ${EXPIRATION}
EOF

mv ~/.aws/credentials.tmp ~/.aws/credentials

echo ""
echo "========================================="
echo " ✅ 一時認証情報を設定しました"
echo "========================================="
echo " プロファイル: ${PROFILE_MAIN}"
echo " 有効期限:     ${EXPIRATION}"
echo "========================================="
echo ""
echo "Docker実行コマンド:"
echo "  cd client-vpn-iac"
echo "  docker compose run vpn-setup bash /scripts/deploy.sh"
echo ""
