# Claude Code Dev Container（開発者向けセットアップ手順）

AWS Bedrock 経由で Claude Code を利用するための Dev Container 開発環境キットです。
VPN 接続もコンテナ内で自動実行されるため、ローカル PC へのソフトウェア追加は不要です。

## アーキテクチャ

```
開発者 PC (Windows/Mac)
  └─ Rancher Desktop (dockerd)
       └─ VS Code Dev Container (node:20-slim)
            ├─ OpenVPN (コンテナ起動時に自動接続)
            │    └─ Client VPN → VPC (10.100.0.0/16)
            │         └─ VPC Endpoint → Bedrock (PrivateLink)
            │
            └─ Claude Code (CLI + VS Code 拡張)
                 ├─ 認証: IAM AssumeRole (AI-Developer → BedrockAccessRole)
                 └─ 経路: VPN → VPC Endpoint → Bedrock
```

## 前提条件

| 項目 | 詳細 |
|---|---|
| Rancher Desktop | dockerd エンジンで起動済み |
| VS Code | Dev Containers 拡張（`ms-vscode-remote.remote-containers`）インストール済み |

> AWS VPN Client のインストールは **不要** です。VPN はコンテナ内の OpenVPN で接続します。

## 管理者から受け取るもの

| 配布物 | 説明 |
|---|---|
| `client-config.ovpn` | VPN 設定ファイル（証明書・鍵が埋め込み済み） |
| VPC Endpoint DNS 名 | Bedrock 接続先 URL |
| アクセスキー ID | IAM ユーザー `AI-Developer` のアクセスキー |
| シークレットアクセスキー | IAM ユーザー `AI-Developer` のシークレットキー |
| ロール ARN | `BedrockAccessRole` の ARN |

---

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

### 3. AWS 認証情報の設定

#### 3a. credentials ファイルの作成

```bash
cp .devcontainer/aws/credentials.example .devcontainer/aws/credentials
```

`.devcontainer/aws/credentials` を編集:

```ini
[bedrock-user]
aws_access_key_id = <管理者から受け取ったアクセスキー ID>
aws_secret_access_key = <管理者から受け取ったシークレットアクセスキー>
```

#### 3b. config ファイルの編集

`.devcontainer/aws/config` のロール ARN を管理者から受け取った値に置換:

```ini
[profile claude-code]
role_arn = <管理者から受け取ったロール ARN>
source_profile = bedrock-user
region = ap-northeast-1
```

### 4. 環境変数の設定

```bash
cp .devcontainer/.env.example .devcontainer/.env
```

`.devcontainer/.env` を編集:

```
AWS_ENDPOINT_URL_BEDROCK_RUNTIME=https://<管理者から通知された VPC Endpoint DNS 名>
```

### 5. Dev Container の起動

1. VS Code でこのフォルダを開く
2. コマンドパレット（`Ctrl+Shift+P`）→ **Dev Containers: Reopen in Container**
3. コンテナのビルドと VPN 自動接続が行われる

> 初回のビルドは数分かかります。2 回目以降はキャッシュが効きます。

### 6. 動作確認

コンテナ起動後、ターミナルで以下を確認:

```bash
# VPN 接続の確認
ip addr show tun0

# AWS 認証の確認（AssumeRole が通ること）
aws sts get-caller-identity

# Claude Code CLI の起動
claude
```

---

## 日常操作

### 毎日の作業開始時

1. Rancher Desktop が起動していることを確認
2. VS Code で Dev Container を起動（または再接続）
3. VPN は自動接続されるのでそのまま `claude` コマンドを実行

> VPN 接続はコンテナ起動時に自動で行われます。手動操作は不要です。

### Claude Code の使い方

```bash
# CLI で使用
claude

# VS Code 拡張からも使用可能（サイドバーの Claude アイコン）
# モデルは自動的に jp.anthropic.claude-sonnet-4-5-20250929-v1:0 が使用されます
```

---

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
├── aws/
│   ├── config                 # AWS CLI プロファイル設定（AssumeRole）
│   ├── credentials.example    # 認証情報テンプレート
│   └── credentials            # 認証情報（git 管理外）
├── vpn/
│   └── client-config.ovpn     # VPN 設定ファイル（git 管理外）
├── .env.example               # 環境変数テンプレート
└── .env                       # 環境変数（git 管理外）
```

### git 管理外のファイル（`.gitignore`）

| ファイル | 内容 |
|---|---|
| `.devcontainer/.env` | VPC Endpoint DNS 名 |
| `.devcontainer/vpn/` | VPN 設定ファイル（証明書・鍵が含まれる） |
| `.devcontainer/aws/credentials` | AWS アクセスキー |

---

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

---

## AWS ローカル開発（Lambda / DynamoDB Local）

### DynamoDB Local の起動

```bash
# ローカルサービスを起動
start-local-services.sh

# 接続テスト
aws dynamodb list-tables --endpoint-url $DYNAMODB_LOCAL_ENDPOINT --region ap-northeast-1 --no-sign-request
```

### SAM Local（Lambda ローカル実行）

Docker-outside-of-Docker 環境では `sam local` に追加オプションが必要です。
ラッパースクリプト `sam-local.sh` を使用してください:

```bash
sam-local.sh invoke MyFunction
sam-local.sh start-api
```

> `sam local` を直接使用すると、ボリュームマッピングの問題で失敗します。必ず `sam-local.sh` を使用してください。

---

## トラブルシューティング

### VPN 接続エラー

**症状**: コンテナ起動時に「VPN 接続がタイムアウトしました」と表示される

```bash
# VPN ログの確認
cat /tmp/openvpn.log

# VPN 接続状態の確認
ip addr show tun0

# 手動で VPN に再接続
connect-vpn.sh
```

**チェックリスト**:
- `.devcontainer/vpn/client-config.ovpn` が配置されているか
- `.ovpn` ファイルの内容が正しいか（管理者に確認）

### AWS 認証エラー

**症状**: `An error occurred (AccessDenied)` または `Unable to assume role`

```bash
# 現在の認証情報を確認
aws sts get-caller-identity

# AssumeRole を手動テスト
aws sts assume-role \
  --role-arn <ロール ARN> \
  --role-session-name test \
  --profile bedrock-user
```

**チェックリスト**:
- `.devcontainer/aws/credentials` にアクセスキーが設定されているか
- `.devcontainer/aws/config` のロール ARN が正しいか
- `source_profile = bedrock-user` が credentials のプロファイル名と一致しているか

### Bedrock 接続エラー

**症状**: Claude Code から Bedrock に接続できない

```bash
# VPN 経由で VPC Endpoint に到達可能か
curl -s -o /dev/null -w "%{http_code}" $AWS_ENDPOINT_URL_BEDROCK_RUNTIME

# 環境変数の確認
env | grep -E "BEDROCK|AWS_|ANTHROPIC"
```

**チェックリスト**:
- VPN が接続中か（`ip addr show tun0`）
- `.devcontainer/.env` に `AWS_ENDPOINT_URL_BEDROCK_RUNTIME` が設定されているか
- Bedrock モデルへのアクセスが有効化されているか（管理者に確認）

### VS Code 拡張でモデルエラーが出る

**症状**: `API Error (us.anthropic.claude-...)` のようにリージョンプレフィックスが `us.` になる

`devcontainer.json` の VS Code 設定で `claudeCode.selectedModel` と `claudeCode.environmentVariables` が正しく設定されていることを確認してください。コンテナをリビルド（`Dev Containers: Rebuild Container`）して反映させます。

### Dev Container のリビルド

設定変更後やトラブル時:

コマンドパレット → **Dev Containers: Rebuild Container**
