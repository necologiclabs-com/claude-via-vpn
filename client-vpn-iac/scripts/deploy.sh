#!/usr/bin/env bash
set -euo pipefail

# =============================================================================
# CloudFormation デプロイ + .ovpn 生成 + VPC Endpoint DNS 取得
# VPC・VPC Endpoint・Client VPN をすべて新規作成（EC2 不要）
# =============================================================================

OUTPUT_DIR="/output"
ARNS_FILE="${OUTPUT_DIR}/cert-arns.env"
CFN_TEMPLATE="/cfn/client-vpn.yaml"
STACK_NAME="AABG-Claude-Code-ClientVPN"

OWNER_TAG="AABG-rei-yamamoto"
PROJECT_TAG="AABG-Claude-Code"

# 必須環境変数チェック
for var in AWS_REGION; do
    if [ -z "${!var:-}" ]; then
        echo "エラー: 環境変数 ${var} が設定されていません" >&2
        exit 1
    fi
done

echo "========================================="
echo " デプロイを開始します"
echo "========================================="
echo " AWS_REGION:   ${AWS_REGION}"
echo " VPC_CIDR:     ${VPC_CIDR}"
echo " CLIENT_CIDR:  ${CLIENT_CIDR}"
echo "========================================="

# ステップ1: 証明書生成
echo ""
echo "[ステップ 1/3] 証明書生成・ACM アップロード"
echo "-----------------------------------------"
bash /scripts/generate-certs.sh

# ステップ2: CloudFormation デプロイ
echo ""
echo "[ステップ 2/3] CloudFormation デプロイ"
echo "-----------------------------------------"

# cert-arns.env 読み込み
source "${ARNS_FILE}"
echo "  サーバー証明書 ARN:   ${SERVER_CERT_ARN}"
echo "  クライアント証明書 ARN: ${CLIENT_CERT_ARN}"

# CloudWatch LogGroup と LogStream を事前作成
# （CloudFormation の自動タグが CloudWatch Logs と非互換のため）
echo "  CloudWatch Logs を作成中..."
LOG_GROUP_NAME="/aws/client-vpn/${STACK_NAME}"

aws logs create-log-group \
    --log-group-name "${LOG_GROUP_NAME}" \
    --region "${AWS_REGION}" 2>/dev/null || echo "    LogGroup は既に存在します"

aws logs put-retention-policy \
    --log-group-name "${LOG_GROUP_NAME}" \
    --retention-in-days 30 \
    --region "${AWS_REGION}" 2>/dev/null || true

aws logs create-log-stream \
    --log-group-name "${LOG_GROUP_NAME}" \
    --log-stream-name "connection-log" \
    --region "${AWS_REGION}" 2>/dev/null || echo "    LogStream は既に存在します"

echo "  CloudFormation スタックをデプロイ中..."
echo "  ※ VPC・VPC Endpoint・VPN の作成に 10〜15 分かかります"
aws cloudformation deploy \
    --template-file "${CFN_TEMPLATE}" \
    --stack-name "${STACK_NAME}" \
    --capabilities CAPABILITY_NAMED_IAM \
    --parameter-overrides \
        ServerCertificateArn="${SERVER_CERT_ARN}" \
        ClientCertificateArn="${CLIENT_CERT_ARN}" \
        ClientCidrBlock="${CLIENT_CIDR}" \
        VpcCidrBlock="${VPC_CIDR}" \
        OwnerTag="${OWNER_TAG}" \
        ProjectTag="${PROJECT_TAG}" \
    --no-fail-on-empty-changeset \
    --region "${AWS_REGION}"
# Note: Stack-level tags removed to avoid CloudWatch Logs tag propagation issues
# Tags are applied at resource level in the template

echo "  スタックデプロイ完了"

# スタック出力を取得
get_output() {
    aws cloudformation describe-stacks \
        --stack-name "${STACK_NAME}" \
        --query "Stacks[0].Outputs[?OutputKey=='${1}'].OutputValue" \
        --output text \
        --region "${AWS_REGION}"
}

ENDPOINT_ID=$(get_output "ClientVpnEndpointId")
VPN_SG_ID=$(get_output "VpnSecurityGroupId")
VPCE_ID=$(get_output "BedrockVpcEndpointId")
ROLE_ARN=$(get_output "BedrockAccessRoleArn")

# VPC Endpoint の DNS 名を取得
VPCE_DNS=$(aws ec2 describe-vpc-endpoints \
    --vpc-endpoint-ids "${VPCE_ID}" \
    --query "VpcEndpoints[0].DnsEntries[0].DnsName" \
    --output text \
    --region "${AWS_REGION}")

echo "  Endpoint ID:        ${ENDPOINT_ID}"
echo "  VPN SG ID:          ${VPN_SG_ID}"
echo "  VPC Endpoint ID:    ${VPCE_ID}"
echo "  VPC Endpoint DNS:   ${VPCE_DNS}"
echo "  Bedrock Role ARN:  ${ROLE_ARN}"

# デプロイ出力を保存
cat > "${OUTPUT_DIR}/deploy-outputs.env" <<EOF
ENDPOINT_ID=${ENDPOINT_ID}
VPN_SG_ID=${VPN_SG_ID}
VPCE_ID=${VPCE_ID}
VPCE_DNS=${VPCE_DNS}
ROLE_ARN=${ROLE_ARN}
STACK_NAME=${STACK_NAME}
EOF

# ステップ3: .ovpn 生成
echo ""
echo "[ステップ 3/3] .ovpn クライアント設定ファイル生成"
echo "-----------------------------------------"

OVPN_FILE="${OUTPUT_DIR}/client-config.ovpn"
CERTS_DIR="${OUTPUT_DIR}/certs"

# ベース設定をエクスポート
aws ec2 export-client-vpn-client-configuration \
    --client-vpn-endpoint-id "${ENDPOINT_ID}" \
    --output text \
    --region "${AWS_REGION}" \
    > "${OVPN_FILE}"

# クライアント証明書・鍵を .ovpn に追記
echo "" >> "${OVPN_FILE}"
echo "<cert>" >> "${OVPN_FILE}"
cat "${CERTS_DIR}/client1.domain.tld.crt" >> "${OVPN_FILE}"
echo "</cert>" >> "${OVPN_FILE}"

echo "" >> "${OVPN_FILE}"
echo "<key>" >> "${OVPN_FILE}"
cat "${CERTS_DIR}/client1.domain.tld.key" >> "${OVPN_FILE}"
echo "</key>" >> "${OVPN_FILE}"

echo "  .ovpn ファイル: ${OVPN_FILE}"

# 開発者向け .env サンプルを生成
cat > "${OUTPUT_DIR}/developer.env" <<EOF
# Claude Code Dev Container 用環境変数
# .devcontainer/.env にコピーしてください
AWS_ENDPOINT_URL_BEDROCK_RUNTIME=https://${VPCE_DNS}
EOF

# 開発者向け AWS 設定サンプルを生成
cat > "${OUTPUT_DIR}/developer-aws-config.txt" <<EOF
# === ~/.aws/config に追加 ===
[profile claude-code]
role_arn = ${ROLE_ARN}
source_profile = claude-code-base
region = ap-northeast-1

# === ~/.aws/credentials に追加 ===
[claude-code-base]
aws_access_key_id = <管理者から通知されたアクセスキー ID>
aws_secret_access_key = <管理者から通知されたシークレットアクセスキー>
EOF

echo ""
echo "========================================="
echo " デプロイ完了"
echo "========================================="
echo ""
echo " 生成物:"
echo "   - ${OVPN_FILE}                (VPN クライアント設定)"
echo "   - ${OUTPUT_DIR}/developer.env        (Dev Container 用 .env テンプレート)"
echo "   - ${OUTPUT_DIR}/deploy-outputs.env"
echo "   - ${OUTPUT_DIR}/cert-arns.env"
echo ""
echo " 開発者に配布するもの:"
echo "   1. output/client-config.ovpn              → .devcontainer/vpn/ に配置"
echo "   2. output/developer.env                   → .devcontainer/.env にコピー"
echo "   3. output/developer-aws-config.txt        → ~/.aws/ 設定の参考"
echo "   4. IAM ユーザーのアクセスキー             → ~/.aws/credentials に設定"
echo ""
echo " IAM ユーザーの作成（管理者が実施）:"
echo "   1. IAM ユーザーを作成し、アクセスキーを発行"
echo "   2. sts:AssumeRole 権限を付与（対象: ${ROLE_ARN}）"
echo "   3. 開発者にアクセスキーとロール ARN を通知"
