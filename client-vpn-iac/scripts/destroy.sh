#!/usr/bin/env bash
set -euo pipefail

# =============================================================================
# スタック削除（VPC・VPC Endpoint・VPN 含む全リソース）
# =============================================================================

OUTPUT_DIR="/output"
STACK_NAME="AABG-Claude-Code-ClientVPN"

echo "========================================="
echo " スタック削除を開始します"
echo "========================================="
echo " スタック名:  ${STACK_NAME}"
echo " リージョン:  ${AWS_REGION}"
echo " ※ VPC・VPC Endpoint・VPN をすべて削除します"
echo "========================================="

# Endpoint ID を取得
ENDPOINT_ID=$(aws cloudformation describe-stacks \
    --stack-name "${STACK_NAME}" \
    --query "Stacks[0].Outputs[?OutputKey=='ClientVpnEndpointId'].OutputValue" \
    --output text \
    --region "${AWS_REGION}" 2>/dev/null || echo "")

if [ -z "${ENDPOINT_ID}" ] || [ "${ENDPOINT_ID}" = "None" ]; then
    echo "警告: スタックまたは Endpoint ID が見つかりません"
    echo "スタック削除を直接試みます..."
else
    echo "[1/4] サブネットアソシエーションを解除..."

    # すべてのアソシエーションを取得して解除
    ASSOCIATIONS=$(aws ec2 describe-client-vpn-target-networks \
        --client-vpn-endpoint-id "${ENDPOINT_ID}" \
        --query "ClientVpnTargetNetworks[].AssociationId" \
        --output text \
        --region "${AWS_REGION}" 2>/dev/null || echo "")

    if [ -n "${ASSOCIATIONS}" ] && [ "${ASSOCIATIONS}" != "None" ]; then
        for ASSOC_ID in ${ASSOCIATIONS}; do
            echo "  アソシエーション解除: ${ASSOC_ID}"
            aws ec2 disassociate-client-vpn-target-network \
                --client-vpn-endpoint-id "${ENDPOINT_ID}" \
                --association-id "${ASSOC_ID}" \
                --region "${AWS_REGION}" || true
        done

        echo "[2/4] アソシエーション解除完了を待機中（60秒）..."
        sleep 60
    else
        echo "  アクティブなアソシエーションはありません"
    fi
fi

echo "[3/4] CloudFormation スタックを削除..."
aws cloudformation delete-stack \
    --stack-name "${STACK_NAME}" \
    --region "${AWS_REGION}"

echo "  スタック削除完了を待機中（VPC・VPC Endpoint 含む全リソースの削除に数分かかります）..."
aws cloudformation wait stack-delete-complete \
    --stack-name "${STACK_NAME}" \
    --region "${AWS_REGION}"

echo "[4/4] スタック削除完了"

echo ""
echo "========================================="
echo " 削除完了"
echo "========================================="
echo ""
echo " 手動で削除が必要なリソース:"
echo "   - ACM 証明書（サーバー / クライアント）"
echo ""
echo " ACM 証明書の削除手順:"
echo "   1. AWS コンソール → Certificate Manager を開く"
echo "   2. リージョン: ${AWS_REGION}"
echo "   3. Owner=AABG-rei-yamamoto タグの証明書を選択"
echo "   4. 「削除」を実行"
echo ""
echo " または CLI で削除:"
if [ -f "${OUTPUT_DIR}/cert-arns.env" ]; then
    source "${OUTPUT_DIR}/cert-arns.env"
    echo "   aws acm delete-certificate --certificate-arn ${SERVER_CERT_ARN} --region ${AWS_REGION}"
    echo "   aws acm delete-certificate --certificate-arn ${CLIENT_CERT_ARN} --region ${AWS_REGION}"
else
    echo "   cert-arns.env が見つかりません。AWS コンソールから手動で削除してください。"
fi
