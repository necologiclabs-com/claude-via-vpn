#!/bin/bash
# SAM Local ラッパースクリプト
# Docker-outside-of-Docker 環境で sam local を正しく動作させるため、
# --docker-volume-basedir と --docker-network を自動設定する
#
# 使い方:
#   sam-local.sh invoke MyFunction
#   sam-local.sh start-api
#   sam-local.sh start-lambda

set -euo pipefail

if [ -z "${LOCAL_WORKSPACE_FOLDER:-}" ]; then
  echo "エラー: LOCAL_WORKSPACE_FOLDER が未設定です。DevContainer 内で実行してください。" >&2
  exit 1
fi

SUBCOMMAND="${1:-}"
if [ -z "$SUBCOMMAND" ]; then
  echo "使い方: sam-local.sh <invoke|start-api|start-lambda> [SAM options...]" >&2
  exit 1
fi

shift

sam local "$SUBCOMMAND" \
  --docker-volume-basedir "$LOCAL_WORKSPACE_FOLDER" \
  --docker-network claude-dev-net \
  "$@"
