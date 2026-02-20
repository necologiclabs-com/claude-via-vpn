# AWS Client VPN IaC

Claude Code 開発環境向けの VPC・VPC Endpoint (Bedrock)・Client VPN を一括構築する IaC パッケージです。

## 概要

1つの CloudFormation テンプレートで以下をすべて新規作成します:

```
CloudFormation スタック
├── VPC (10.100.0.0/16)
├── Private Subnet (10.100.1.0/24)
├── VPC Endpoint (bedrock-runtime) → Bedrock へのプライベート接続
└── Client VPN Endpoint (相互認証, Split Tunnel)
```

認証は **Bedrock API キー** (`AWS_BEARER_TOKEN_BEDROCK`) を使用します。EC2・IGW・IAM ロールは不要です。

## 前提条件

- Docker / Docker Compose が利用可能
- AWS CLI の認証情報が `~/.aws/` に設定済み（プロファイル: `main`）

### 必要な IAM 権限

- `acm:ImportCertificate`, `acm:AddTagsToCertificate`, `acm:DeleteCertificate`
- `ec2:*` (VPC, Subnet, SG, ClientVpn, VPCEndpoint)
- `cloudformation:*`
- `logs:CreateLogGroup`, `logs:CreateLogStream`

## 使い方

### 方法 A: CLI でワンコマンドデプロイ

```bash
docker compose run vpn-setup bash /scripts/deploy.sh
```

すべてが自動で実行されます:
1. easy-rsa で CA / サーバー / クライアント証明書を生成
2. ACM に証明書をアップロード
3. CloudFormation で VPC・VPC Endpoint・VPN を一括デプロイ
4. .ovpn クライアント設定ファイルを生成
5. 開発者向け .env テンプレートを生成（VPC Endpoint DNS 名入り）

### 方法 B: Management Console でデプロイ

#### ステップ 1: 証明書生成（CLI で実行）

```bash
docker compose run vpn-setup bash /scripts/generate-certs.sh
```

完了後、`output/cert-arns.env` に ACM ARN が保存されます。

#### ステップ 2: CloudFormation デプロイ（コンソール）

1. **CloudFormation** → **スタックの作成** → **新しいリソースを使用**
2. **テンプレートファイルのアップロード** → `cfn/client-vpn.yaml` を選択
3. スタック名: `AABG-Claude-Code-ClientVPN`
4. パラメータ入力:

| パラメータ | 値 |
|---|---|
| ServerCertificateArn | `cert-arns.env` の `SERVER_CERT_ARN` |
| ClientCertificateArn | `cert-arns.env` の `CLIENT_CERT_ARN` |
| その他 | デフォルト値のままで OK |

5. タグを追加: `Owner` = `AABG-rei-yamamoto`, `Project` = `AABG-Claude-Code`
6. **スタックの作成** を実行（10〜15 分）

#### ステップ 3: .ovpn ファイル生成

Outputs タブの `ClientVpnEndpointId` の値を確認し:

```bash
ENDPOINT_ID=cvpn-endpoint-xxxxxxxxx

docker compose run vpn-setup bash -c "
  aws ec2 export-client-vpn-client-configuration \
    --client-vpn-endpoint-id ${ENDPOINT_ID} \
    --output text --region ap-northeast-1 > /output/client-config.ovpn
  echo '' >> /output/client-config.ovpn
  echo '<cert>' >> /output/client-config.ovpn
  cat /output/certs/client1.domain.tld.crt >> /output/client-config.ovpn
  echo '</cert>' >> /output/client-config.ovpn
  echo '' >> /output/client-config.ovpn
  echo '<key>' >> /output/client-config.ovpn
  cat /output/certs/client1.domain.tld.key >> /output/client-config.ovpn
  echo '</key>' >> /output/client-config.ovpn
"
```

#### ステップ 4: VPC Endpoint DNS 名の取得

Outputs タブの `BedrockVpcEndpointId` の値を確認し:

```bash
VPCE_ID=vpce-xxxxxxxxx

aws ec2 describe-vpc-endpoints \
  --vpc-endpoint-ids ${VPCE_ID} \
  --query "VpcEndpoints[0].DnsEntries[0].DnsName" \
  --output text \
  --region ap-northeast-1
```

### 生成物の確認

```
output/
├── certs/                      # CA / サーバー / クライアント証明書・鍵
├── cert-arns.env               # ACM 証明書の ARN
├── client-config.ovpn          # VPN クライアント設定ファイル
├── developer.env               # 開発者向け .env テンプレート
└── deploy-outputs.env          # Endpoint ID, VPC Endpoint DNS 等
```

### デプロイ後の作業

開発者に以下を配布:
1. `output/client-config.ovpn` → AWS VPN Client にインポート
2. `output/developer.env` → `.devcontainer/.env` にコピー
3. Bedrock API キー → `.env` の `AWS_BEARER_TOKEN_BEDROCK` に設定

#### Bedrock API キーの生成

AWS コンソール → Amazon Bedrock → API keys → **長期キーを生成**

### 削除

```bash
docker compose run vpn-setup bash /scripts/destroy.sh
```

> ACM 証明書はスタック外リソースのため、手動削除が必要です。削除コマンドはスクリプト実行後に表示されます。

## CloudFormation パラメータ

| パラメータ | デフォルト | 説明 |
|---|---|---|
| ServerCertificateArn | (必須) | ACM サーバー証明書 ARN |
| ClientCertificateArn | (必須) | ACM クライアント証明書 ARN |
| VpcCidrBlock | 10.100.0.0/16 | VPC CIDR |
| SubnetCidrBlock | 10.100.1.0/24 | プライベートサブネット CIDR |
| ClientCidrBlock | 10.200.0.0/16 | VPN クライアント CIDR |
| OwnerTag | AABG-rei-yamamoto | Owner タグ |
| ProjectTag | AABG-Claude-Code | Project タグ |

## タグ

すべての AWS リソースに以下のタグが付与されます:

- `Owner`: AABG-rei-yamamoto
- `Project`: AABG-Claude-Code
