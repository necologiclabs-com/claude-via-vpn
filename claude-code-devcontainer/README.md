# Claude Code Dev Container（Bedrock 版）

AWS Bedrock 経由で Claude Code を利用するための Dev Container 開発環境キットです。
VPN 接続もコンテナ内で自動実行されるため、ローカル PC へのソフトウェア追加は不要です。

## アーキテクチャ

```
開発者 PC (Windows/Mac)
  └─ Rancher Desktop (dockerd)
       └─ VS Code Dev Container (node:20-slim)
            ├─ OpenVPN (コンテナ起動時に自動接続)
            │    └─ AWS Client VPN Endpoint
            │         └─ VPC (10.100.0.0/16)
            │              └─ VPC Endpoint (bedrock-runtime)
            │                   └─ AWS Bedrock (プライベート接続)
            │
            └─ Claude Code CLI
                 ├─ 認証: AWS_BEARER_TOKEN_BEDROCK (API キー)
                 └─ 経路: AWS_ENDPOINT_URL_BEDROCK_RUNTIME → VPN → VPC Endpoint
```

## 前提条件

| 項目 | 詳細 |
|---|---|
| Rancher Desktop | dockerd エンジンで起動済み |
| VS Code | Dev Containers 拡張（ms-vscode-remote.remote-containers）インストール済み |

> AWS VPN Client のインストールは不要です。VPN はコンテナ内の OpenVPN で接続します。

## 管理者から受け取るもの

| ファイル / 情報 | 用途 |
|---|---|
| `client-config.ovpn` | VPN 設定ファイル |
| VPC Endpoint DNS 名 | Bedrock 接続先 |
| Bedrock API キー | 認証用 |

## セットアップ手順

### 1. リポジトリのクローン

```bash
git clone <repository-url>
cd claude-code-devcontainer
```

### 2. VPN 設定ファイルの配置

管理者から受け取った `.ovpn` ファイルを配置:

```bash
mkdir -p .devcontainer/vpn
cp /path/to/client-config.ovpn .devcontainer/vpn/client-config.ovpn
```

### 3. 環境変数の設定

```bash
cp .devcontainer/.env.example .devcontainer/.env
```

`.devcontainer/.env` を編集:

```
AWS_BEARER_TOKEN_BEDROCK=<管理者から受け取った Bedrock API キー>
AWS_ENDPOINT_URL_BEDROCK_RUNTIME=https://<管理者から通知された VPC Endpoint DNS 名>
```

### 4. Dev Container の起動

1. VS Code でこのフォルダを開く
2. コマンドパレット → `Dev Containers: Reopen in Container` を実行
3. コンテナのビルドと VPN 自動接続が行われる

### 5. Claude Code の利用

ターミナルで `claude` コマンドを実行:

```bash
claude
```

## 日常操作

### 毎日の作業開始時

1. Rancher Desktop が起動していることを確認
2. VS Code で Dev Container を起動（または再接続）
3. VPN は自動接続されるのでそのまま `claude` コマンドを実行

> VPN 接続はコンテナ起動時に自動で行われます。手動操作は不要です。

## プリインストール済みツール

| カテゴリ | ツール |
|---|---|
| AWS CLI / IaC | AWS CLI v2, SAM CLI, CDK, cfn-lint |
| 言語 / ランタイム | Node.js 20, Python 3, TypeScript, esbuild, ts-node |
| Python パッケージ | boto3 |
| コンテナ | Docker CLI（ホスト Docker ソケット共有） |
| Git | git, GitLab CLI (glab), git-secrets |
| ビルド / ユーティリティ | make, zip/unzip, curl, jq, less, openssh-client |
| AI | Claude Code CLI |

## AWS ローカル開発（Lambda / DynamoDB Local）

### DynamoDB Local の起動

```bash
# ローカルサービスを起動
start-local-services.sh

# 接続テスト
aws dynamodb list-tables --endpoint-url $DYNAMODB_LOCAL_ENDPOINT --region ap-northeast-1 --no-sign-request

# テーブル作成の例
aws dynamodb create-table \
  --table-name MyTable \
  --attribute-definitions AttributeName=PK,AttributeType=S \
  --key-schema AttributeName=PK,KeyType=HASH \
  --billing-mode PAY_PER_REQUEST \
  --endpoint-url $DYNAMODB_LOCAL_ENDPOINT \
  --region ap-northeast-1 \
  --no-sign-request
```

> アプリケーションコードでは環境変数 `DYNAMODB_LOCAL_ENDPOINT`（`http://dynamodb-local:8000`）を DynamoDB のエンドポイントとして使用してください。

### SAM Local（Lambda ローカル実行）

Docker-outside-of-Docker 環境では、`sam local` に追加のオプションが必要です。
ラッパースクリプト `sam-local.sh` を使用してください:

```bash
# Lambda 関数のローカル実行
sam-local.sh invoke MyFunction

# ローカル API Gateway の起動
sam-local.sh start-api

# イベントファイルを指定して実行
sam-local.sh invoke MyFunction -e events/test.json
```

> **注意**: `sam local` を直接使用すると、ボリュームマッピングの問題で失敗します。必ず `sam-local.sh` を使用してください。

### ローカルサービスの停止

```bash
docker compose -f /home/node/.devcontainer/docker-compose.local.yml down
```

## ファイル構成

```
.devcontainer/
├── Dockerfile                 # node:20-slim + 開発ツール一式
├── devcontainer.json          # Dev Container 設定
├── docker-compose.local.yml   # ローカル開発サービス（DynamoDB Local 等）
├── managed-settings.json      # Claude Code エンタープライズポリシー
├── scripts/
│   ├── connect-vpn.sh         # VPN 自動接続スクリプト
│   ├── start-local-services.sh  # ローカルサービス起動ヘルパー
│   └── sam-local.sh           # SAM Local ラッパー（パスマッピング対応）
├── .env.example               # 環境変数テンプレート
├── .env                       # 環境変数（git 管理外）
└── vpn/                       # VPN 設定ファイル（git 管理外）
    └── client-config.ovpn
```

## トラブルシューティング

### VPN 接続エラー

**症状**: コンテナ起動時に「VPN 接続がタイムアウトしました」と表示される

**確認事項**:
```bash
# VPN ログの確認
cat /tmp/openvpn.log

# VPN 接続状態の確認
ip addr show tun0

# 手動で VPN に再接続
connect-vpn.sh
```

**チェックリスト**:
- [ ] `.devcontainer/vpn/client-config.ovpn` が配置されているか
- [ ] `.ovpn` ファイルの内容が正しいか（管理者に確認）

### Bedrock 接続エラー

**症状**: Claude Code から Bedrock に接続できない

**確認事項**:
```bash
# VPN 経由で VPC Endpoint に到達可能か
curl -s -o /dev/null -w "%{http_code}" $AWS_ENDPOINT_URL_BEDROCK_RUNTIME

# 環境変数の確認
env | grep -E "BEDROCK|AWS_"
```

**チェックリスト**:
- [ ] VPN が接続中か（`ip addr show tun0` で確認）
- [ ] `.devcontainer/.env` に `AWS_BEARER_TOKEN_BEDROCK` が設定されているか
- [ ] `.devcontainer/.env` に `AWS_ENDPOINT_URL_BEDROCK_RUNTIME` が設定されているか

### API キー期限切れ

**症状**: 認証エラー

管理者に新しい Bedrock API キーの発行を依頼し、`.devcontainer/.env` の `AWS_BEARER_TOKEN_BEDROCK` を更新してください。

### Dev Container のリビルド

設定変更後やトラブル時:

1. コマンドパレット → `Dev Containers: Rebuild Container`
