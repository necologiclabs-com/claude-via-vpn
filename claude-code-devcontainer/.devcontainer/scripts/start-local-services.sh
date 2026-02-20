#!/bin/bash
# ローカル開発サービス（DynamoDB Local 等）の起動スクリプト
# DevContainer 内から実行する

set -euo pipefail

COMPOSE_FILE="/home/node/.devcontainer/docker-compose.local.yml"

# docker-compose.local.yml が DevContainer 内にマウントされていない場合のフォールバック
if [ ! -f "$COMPOSE_FILE" ]; then
  COMPOSE_FILE="$(dirname "$(readlink -f "$0")")/../docker-compose.local.yml"
fi

echo "=== ローカル開発サービスを起動します ==="

docker compose -f "$COMPOSE_FILE" up -d

echo ""
echo "=== 起動完了 ==="
echo "DynamoDB Local: $DYNAMODB_LOCAL_ENDPOINT"
echo ""
echo "接続テスト:"
echo "  aws dynamodb list-tables --endpoint-url \$DYNAMODB_LOCAL_ENDPOINT --region ap-northeast-1 --no-sign-request"
echo ""
echo "停止:"
echo "  docker compose -f $COMPOSE_FILE down"
