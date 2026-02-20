#!/bin/bash
# VPN 自動接続スクリプト
# Dev Container 起動時に自動実行される

set -euo pipefail

OVPN_FILE="/home/node/.vpn/client-config.ovpn"
OVPN_FIXED="/tmp/client-config.ovpn"
LOG_FILE="/tmp/openvpn.log"

# .ovpn ファイルの存在確認
if [ ! -f "$OVPN_FILE" ]; then
    echo "VPN 設定ファイルが見つかりません: $OVPN_FILE"
    echo "  .devcontainer/vpn/ に client-config.ovpn を配置してください"
    exit 0
fi

# 既に接続中の場合はスキップ
if pgrep -x openvpn > /dev/null 2>&1; then
    echo "VPN は既に接続中です"
    exit 0
fi

# CRLF → LF 変換してコピー
sed 's/\r$//' "$OVPN_FILE" > "$OVPN_FIXED"

echo "VPN に接続中..."
sudo /usr/sbin/openvpn --config "$OVPN_FIXED" --daemon --log "$LOG_FILE" --writepid /tmp/openvpn.pid
chmod 644 "$LOG_FILE" 2>/dev/null || true

# 接続完了を待機（最大 30 秒）
for i in $(seq 1 30); do
    if ip addr show tun0 > /dev/null 2>&1; then
        echo "VPN 接続完了"

        # AWS 認証情報の確認
        echo "AWS 認証情報を確認中..."
        if aws sts get-caller-identity --region ap-northeast-1 > /dev/null 2>&1; then
            CALLER_ARN=$(aws sts get-caller-identity --query "Arn" --output text --region ap-northeast-1 2>/dev/null || echo "不明")
            echo "AWS 認証 OK: ${CALLER_ARN}"
        else
            echo "警告: AWS 認証情報が見つかりません"
            echo "  ~/.aws/credentials と ~/.aws/config を確認してください"
            echo "  AWS_PROFILE: ${AWS_PROFILE:-未設定}"
        fi

        exit 0
    fi
    sleep 1
done

echo "VPN 接続がタイムアウトしました。ログを確認してください:"
echo "  cat $LOG_FILE"
# コンテナは使い続けられるよう exit 0 で終了
exit 0
