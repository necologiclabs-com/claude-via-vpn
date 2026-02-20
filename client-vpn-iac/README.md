# AWS Client VPN IaC（管理者向けデプロイ手順）

Claude Code 開発環境向けの VPC・VPC Endpoint (Bedrock)・Client VPN・IAM を一括構築する IaC パッケージです。

## アーキテクチャ

```
CloudFormation スタック (AABG-Claude-Code-ClientVPN)
├── VPC (10.100.0.0/16) + Private Subnet
├── VPC Endpoint (bedrock-runtime) ─── PrivateLink で Bedrock に接続
├── Client VPN Endpoint (相互認証, Split Tunnel)
├── IAM User: AI-Developer (AppID) ─── アクセスキー発行
│     └─ sts:AssumeRole のみ許可
└── IAM Role: BedrockAccessRole
      └─ bedrock:InvokeModel* を許可
```

認証フロー: `AI-Developer (アクセスキー)` → `sts:AssumeRole` → `BedrockAccessRole` → Bedrock

## 前提条件

| 項目 | 詳細 |
|---|---|
| AWS アカウント | ap-northeast-1 リージョン |
| デプロイ用 IAM ユーザー | CloudFormation + EC2 + ACM + IAM + CloudWatch Logs 権限 |
| Docker / Docker Compose | 証明書生成に使用 |

### デプロイ用 IAM ユーザーに必要な権限

`iam-policy-required.json` を参照。以下が必要:

- `acm:ImportCertificate`, `acm:AddTagsToCertificate`, `acm:DeleteCertificate`
- `ec2:*`（VPC, Subnet, SG, ClientVpn, VPCEndpoint）
- `cloudformation:*`
- `iam:*`（IAM User, Role, Policy の作成）
- `logs:CreateLogGroup`, `logs:CreateLogStream`

---

## デプロイ手順（Management Console）

### ステップ 1: 証明書の生成と ACM アップロード

Client VPN の相互認証に必要な CA / サーバー / クライアント証明書を生成します。

```bash
cd client-vpn-iac
docker compose run vpn-setup bash /scripts/generate-certs.sh
```

完了後、以下が生成されます:

```
output/
├── certs/
│   ├── ca.crt                     # CA 証明書
│   ├── server.crt / server.key    # サーバー証明書・鍵
│   └── client1.domain.tld.crt/key # クライアント証明書・鍵
└── cert-arns.env                  # ACM 証明書の ARN
```

`cert-arns.env` に保存された ARN をメモします:

```bash
cat output/cert-arns.env
# SERVER_CERT_ARN=arn:aws:acm:ap-northeast-1:xxxx:certificate/xxxx
# CLIENT_CERT_ARN=arn:aws:acm:ap-northeast-1:xxxx:certificate/xxxx
```

### ステップ 2: CloudWatch Logs の事前作成

CloudFormation の自動タグが CloudWatch Logs と非互換のため、手動で作成します。

```bash
aws logs create-log-group \
  --log-group-name "/aws/client-vpn/AABG-Claude-Code-ClientVPN" \
  --region ap-northeast-1

aws logs create-log-stream \
  --log-group-name "/aws/client-vpn/AABG-Claude-Code-ClientVPN" \
  --log-stream-name "connection-log" \
  --region ap-northeast-1
```

### ステップ 3: CloudFormation デプロイ

1. **CloudFormation** → **スタックの作成** → **新しいリソースを使用**
2. **テンプレートファイルのアップロード** → `cfn/client-vpn.yaml` を選択
3. スタック名: `AABG-Claude-Code-ClientVPN`
4. パラメータ入力:

| パラメータ | 値 |
|---|---|
| ServerCertificateArn | `cert-arns.env` の `SERVER_CERT_ARN` |
| ClientCertificateArn | `cert-arns.env` の `CLIENT_CERT_ARN` |
| VpcCidrBlock | `10.100.0.0/16`（デフォルト） |
| SubnetCidrBlock | `10.100.1.0/24`（デフォルト） |
| ClientCidrBlock | `10.200.0.0/16`（デフォルト） |

5. **IAM リソースの作成を許可** にチェック（`CAPABILITY_NAMED_IAM`）
6. **スタックの作成** を実行

> 所要時間: 約 10〜15 分（VPC Endpoint と Client VPN の作成が主要因）

### ステップ 4: Outputs の確認

スタック作成後、**Outputs** タブで以下を確認:

| Output | 用途 |
|---|---|
| `ClientVpnEndpointId` | .ovpn 生成に使用 |
| `BedrockVpcEndpointId` | VPC Endpoint DNS 名の取得に使用 |
| `BedrockAccessRoleArn` | 開発者の `aws/config` に設定 |
| `BedrockUserAccessKeyId` | 開発者の `aws/credentials` に設定 |
| `BedrockUserSecretAccessKey` | 開発者の `aws/credentials` に設定 |

### ステップ 5: .ovpn クライアント設定ファイルの生成

Outputs の `ClientVpnEndpointId` を使用:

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

### ステップ 6: VPC Endpoint DNS 名の取得

Outputs の `BedrockVpcEndpointId` を使用:

```bash
VPCE_ID=vpce-xxxxxxxxx

aws ec2 describe-vpc-endpoints \
  --vpc-endpoint-ids ${VPCE_ID} \
  --query "VpcEndpoints[0].DnsEntries[0].DnsName" \
  --output text \
  --region ap-northeast-1
```

---

## 開発者への配布物

デプロイ完了後、以下を開発者に配布します:

| 配布物 | 配置先 | 取得元 |
|---|---|---|
| `client-config.ovpn` | `.devcontainer/vpn/` | ステップ 5 で生成 |
| VPC Endpoint DNS 名 | `.devcontainer/.env` | ステップ 6 で取得 |
| アクセスキー ID | `.devcontainer/aws/credentials` | Outputs: `BedrockUserAccessKeyId` |
| シークレットアクセスキー | `.devcontainer/aws/credentials` | Outputs: `BedrockUserSecretAccessKey` |
| ロール ARN | `.devcontainer/aws/config` | Outputs: `BedrockAccessRoleArn` |

---

## CLI ワンコマンドデプロイ（代替方法）

Management Console を使わずに CLI で一括デプロイする場合:

```bash
docker compose run vpn-setup bash /scripts/deploy.sh
```

証明書生成 → CloudFormation デプロイ → .ovpn 生成 → DNS 取得がすべて自動で実行されます。

---

## 削除手順

```bash
docker compose run vpn-setup bash /scripts/destroy.sh
```

> ACM 証明書はスタック外リソースのため、手動削除が必要です。削除コマンドはスクリプト実行後に表示されます。

---

## CloudFormation パラメータ一覧

| パラメータ | デフォルト | 説明 |
|---|---|---|
| ServerCertificateArn | (必須) | ACM サーバー証明書 ARN |
| ClientCertificateArn | (必須) | ACM クライアント証明書 ARN |
| VpcCidrBlock | 10.100.0.0/16 | VPC CIDR |
| SubnetCidrBlock | 10.100.1.0/24 | プライベートサブネット CIDR |
| ClientCidrBlock | 10.200.0.0/16 | VPN クライアント CIDR |
| OwnerTag | AABG-rei-yamamoto | Owner タグ |
| ProjectTag | AABG-Claude-Code | Project タグ |

## CloudFormation リソース一覧

| リソース | タイプ | 説明 |
|---|---|---|
| Vpc | EC2::VPC | プライベート VPC |
| PrivateSubnet | EC2::Subnet | プライベートサブネット |
| PrivateRouteTable | EC2::RouteTable | ルートテーブル |
| EndpointSecurityGroup | EC2::SecurityGroup | VPC Endpoint 用 SG |
| BedrockVpcEndpoint | EC2::VPCEndpoint | Bedrock Runtime PrivateLink |
| VpnSecurityGroup | EC2::SecurityGroup | Client VPN 用 SG |
| ClientVpnEndpoint | EC2::ClientVpnEndpoint | VPN エンドポイント |
| VpnTargetNetworkAssociation | EC2::ClientVpnTargetNetworkAssociation | サブネット関連付け |
| VpnAuthorizationRule | EC2::ClientVpnAuthorizationRule | VPC アクセス許可 |
| BedrockUser | IAM::User | Bedrock 実行用ユーザー (AI-Developer) |
| BedrockUserAccessKey | IAM::AccessKey | アクセスキー |
| BedrockAccessRole | IAM::Role | Bedrock InvokeModel 権限を持つロール |

## タグ

すべての AWS リソースに以下のタグが付与されます:

- `Owner`: AABG-rei-yamamoto
- `Project`: AABG-Claude-Code
