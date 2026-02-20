#!/usr/bin/env bash
set -euo pipefail

# =============================================================================
# easy-rsa で CA / サーバー / クライアント証明書を生成し ACM にアップロード
# =============================================================================

OUTPUT_DIR="/output"
CERTS_DIR="${OUTPUT_DIR}/certs"
ARNS_FILE="${OUTPUT_DIR}/cert-arns.env"
PKI_DIR="/tmp/pki-work"

OWNER_TAG="AABG-rei-yamamoto"
PROJECT_TAG="AABG-Claude-Code"

# ディレクトリ準備
mkdir -p "${CERTS_DIR}"
rm -rf "${PKI_DIR}"
mkdir -p "${PKI_DIR}"

echo "========================================="
echo " 証明書生成を開始します"
echo "========================================="

# easy-rsa 初期化
export EASYRSA_PKI="${PKI_DIR}/pki"
export EASYRSA_BATCH=1
export EASYRSA_REQ_CN="AABG-Claude-Code-CA"

cd /opt/EasyRSA-${EASYRSA_VERSION}

echo "[1/4] PKI を初期化..."
./easyrsa init-pki

echo "[2/4] CA 証明書を生成..."
./easyrsa build-ca nopass

echo "[3/4] サーバー証明書を生成..."
# サーバー証明書用に CN を明示的に設定
export EASYRSA_REQ_CN="server.vpn.internal"
export EASYRSA_CERT_RENEW=0
./easyrsa --san=DNS:server.vpn.internal build-server-full server.vpn.internal nopass

echo "[4/4] クライアント証明書を生成..."
./easyrsa build-client-full client1.domain.tld nopass

# 証明書を output にコピー
echo "証明書を ${CERTS_DIR} にコピー..."
cp "${EASYRSA_PKI}/ca.crt"                                    "${CERTS_DIR}/ca.crt"
cp "${EASYRSA_PKI}/issued/server.vpn.internal.crt"            "${CERTS_DIR}/server.crt"
cp "${EASYRSA_PKI}/private/server.vpn.internal.key"           "${CERTS_DIR}/server.key"
cp "${EASYRSA_PKI}/issued/client1.domain.tld.crt"             "${CERTS_DIR}/client1.domain.tld.crt"
cp "${EASYRSA_PKI}/private/client1.domain.tld.key"            "${CERTS_DIR}/client1.domain.tld.key"

echo ""
echo "========================================="
echo " ACM にアップロードします"
echo "========================================="

# サーバー証明書を ACM にアップロード
echo "[1/2] サーバー証明書をアップロード..."
SERVER_CERT_ARN=$(aws acm import-certificate \
    --certificate fileb://"${CERTS_DIR}/server.crt" \
    --private-key fileb://"${CERTS_DIR}/server.key" \
    --certificate-chain fileb://"${CERTS_DIR}/ca.crt" \
    --tags "Key=Owner,Value=${OWNER_TAG}" "Key=Project,Value=${PROJECT_TAG}" \
    --region "${AWS_REGION}" \
    --query 'CertificateArn' \
    --output text)
echo "  サーバー証明書 ARN: ${SERVER_CERT_ARN}"

# クライアント証明書を ACM にアップロード
echo "[2/2] クライアント証明書をアップロード..."
CLIENT_CERT_ARN=$(aws acm import-certificate \
    --certificate fileb://"${CERTS_DIR}/client1.domain.tld.crt" \
    --private-key fileb://"${CERTS_DIR}/client1.domain.tld.key" \
    --certificate-chain fileb://"${CERTS_DIR}/ca.crt" \
    --tags "Key=Owner,Value=${OWNER_TAG}" "Key=Project,Value=${PROJECT_TAG}" \
    --region "${AWS_REGION}" \
    --query 'CertificateArn' \
    --output text)
echo "  クライアント証明書 ARN: ${CLIENT_CERT_ARN}"

# ARN をファイルに保存
cat > "${ARNS_FILE}" <<EOF
SERVER_CERT_ARN=${SERVER_CERT_ARN}
CLIENT_CERT_ARN=${CLIENT_CERT_ARN}
EOF

echo ""
echo "========================================="
echo " 証明書生成・アップロード完了"
echo "========================================="
echo " ARN ファイル: ${ARNS_FILE}"
echo " 証明書ディレクトリ: ${CERTS_DIR}"
