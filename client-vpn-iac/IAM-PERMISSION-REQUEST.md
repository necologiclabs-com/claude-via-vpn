# IAM 権限追加依頼

## 対象ユーザー
- **IAM User**: `AABG-CF-Runner`
- **Account ID**: `<YOUR_ACCOUNT_ID>`
- **ARN**: `arn:aws:iam::<YOUR_ACCOUNT_ID>:user/AABG-CF-Runner`

## 目的
AWS Client VPN + VPC Endpoint (Bedrock) のインフラ構築のため、以下の権限が必要です。

## 現在のエラー
```
User: arn:aws:iam::<YOUR_ACCOUNT_ID>:user/AABG-CF-Runner is not authorized to perform: acm:ImportCertificate
```

## 必要な権限
以下のカスタムポリシーを `AABG-CF-Runner` にアタッチしてください。

### ポリシー名（推奨）
`AABG-Claude-Code-ClientVPN-Deploy`

### ポリシーJSON
ファイル: [iam-policy-required.json](iam-policy-required.json)

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "ACMCertificateManagement",
      "Effect": "Allow",
      "Action": [
        "acm:ImportCertificate",
        "acm:AddTagsToCertificate",
        "acm:DeleteCertificate",
        "acm:DescribeCertificate",
        "acm:ListCertificates",
        "acm:ListTagsForCertificate"
      ],
      "Resource": "*"
    },
    {
      "Sid": "EC2FullAccess",
      "Effect": "Allow",
      "Action": [
        "ec2:*"
      ],
      "Resource": "*"
    },
    {
      "Sid": "CloudFormationFullAccess",
      "Effect": "Allow",
      "Action": [
        "cloudformation:*"
      ],
      "Resource": "*"
    },
    {
      "Sid": "CloudWatchLogsAccess",
      "Effect": "Allow",
      "Action": [
        "logs:CreateLogGroup",
        "logs:CreateLogStream",
        "logs:PutLogEvents",
        "logs:DescribeLogGroups",
        "logs:DescribeLogStreams"
      ],
      "Resource": "*"
    }
  ]
}
```

## 設定手順（管理者向け）

### AWS Management Console
1. **IAM** → **Users** → **AABG-CF-Runner** を選択
2. **Permissions** タブ → **Add permissions** → **Create inline policy**
3. **JSON** タブに切り替え
4. 上記のポリシーJSONを貼り付け
5. ポリシー名: `AABG-Claude-Code-ClientVPN-Deploy`
6. **Create policy** をクリック

### AWS CLI
```bash
aws iam put-user-policy \
  --user-name AABG-CF-Runner \
  --policy-name AABG-Claude-Code-ClientVPN-Deploy \
  --policy-document file://iam-policy-required.json \
  --region ap-northeast-1
```

## 権限の範囲
- **ACM**: 証明書のインポート・管理（Client VPN の相互認証用）
- **EC2**: VPC、Subnet、Security Group、Client VPN Endpoint、VPC Endpoint の作成・管理
- **CloudFormation**: インフラのスタック管理
- **CloudWatch Logs**: Client VPN のログ出力用

## セキュリティ考慮事項
- すべてのリソースに `Owner: AABG-rei-yamamoto` と `Project: AABG-Claude-Code` タグが付与されます
- CloudFormation スタック名: `AABG-Claude-Code-ClientVPN`
- VPC CIDR: `10.100.0.0/16`（プライベートネットワーク）

## 参考
- プロジェクト: `c:\dev\vpn-main`
- ドキュメント: `client-vpn-iac/README.md`
