# アーキテクチャ構成図

## 全体構成図

```mermaid
graph TB
    subgraph Developer["開発者 PC（Windows / Mac）"]
        subgraph Rancher["Rancher Desktop（dockerd）"]
            subgraph DevContainer["VS Code Dev Container<br/>node:20-slim"]
                ClaudeCLI["Claude Code CLI"]
                OpenVPN["OpenVPN クライアント"]
                AWSCLI["AWS CLI v2"]
                SAM["AWS SAM CLI"]
                Docker["Docker CLI"]
            end
        end
        VSCode["VS Code + Dev Containers 拡張"]
    end

    subgraph AWS["AWS アカウント（ap-northeast-1）"]
        subgraph IAM["IAM"]
            User["IAM User<br/>AI-Developer<br/>（アクセスキー）"]
            Role["IAM Role<br/>BedrockAccessRole<br/>（bedrock:InvokeModel*）"]
        end

        subgraph VPC["VPC（10.100.0.0/16）"]
            subgraph Subnet["プライベートサブネット<br/>10.100.1.0/24"]
                VPCE["VPC Endpoint<br/>bedrock-runtime<br/>（PrivateLink）"]
            end
            CVE["Client VPN Endpoint<br/>UDP 443 / 相互証明書認証<br/>スプリットトンネル"]
        end

        ACM["ACM<br/>サーバー証明書<br/>クライアント証明書"]
        Bedrock["Amazon Bedrock<br/>Claude Sonnet 4.5 / Haiku 4.5<br/>（jp. プレフィックス）"]
    end

    VSCode -->|"Dev Containers:<br/>Reopen in Container"| DevContainer
    ClaudeCLI -->|"SigV4 署名リクエスト<br/>AWS_ENDPOINT_URL_BEDROCK_RUNTIME"| OpenVPN
    AWSCLI -->|"AssumeRole"| User
    User -->|"sts:AssumeRole"| Role
    OpenVPN ==>|"VPN トンネル<br/>（UDP 443）"| CVE
    CVE --- Subnet
    VPCE ==>|"PrivateLink"| Bedrock
    CVE -.->|"相互 TLS 認証"| ACM
    Role -->|"bedrock:InvokeModel*"| Bedrock

    style Developer fill:#e8f4fd,stroke:#2196F3
    style AWS fill:#fff3e0,stroke:#FF9800
    style VPC fill:#e8f5e9,stroke:#4CAF50
    style DevContainer fill:#f3e5f5,stroke:#9C27B0
    style Bedrock fill:#fff9c4,stroke:#FFC107
```

## ネットワーク構成図

```mermaid
graph LR
    subgraph DevPC["開発者 PC"]
        Container["Dev Container<br/>tun0 インターフェース"]
    end

    subgraph AWS_Net["AWS ネットワーク"]
        subgraph VPC_Net["VPC 10.100.0.0/16"]
            CVE_Net["Client VPN Endpoint<br/>クライアント CIDR: 10.200.0.0/16"]
            subgraph Private["プライベートサブネット<br/>10.100.1.0/24"]
                ENI["VPC Endpoint ENI<br/>（プライベート IP）"]
            end
            VPN_SG["VPN セキュリティグループ<br/>Ingress: 10.200.0.0/16 → All<br/>Egress: → 10.100.0.0/16"]
            EP_SG["Endpoint セキュリティグループ<br/>Ingress: VPN SG → 443"]
        end
        Bedrock_Net["Bedrock Runtime API"]
    end

    Container -->|"OpenVPN UDP 443<br/>相互証明書認証"| CVE_Net
    CVE_Net -->|"10.200.x.x 割当"| VPN_SG
    VPN_SG -->|"HTTPS 443"| EP_SG
    EP_SG --> ENI
    ENI -->|"PrivateLink"| Bedrock_Net

    style DevPC fill:#e3f2fd,stroke:#1565C0
    style VPC_Net fill:#e8f5e9,stroke:#2E7D32
    style Private fill:#c8e6c9,stroke:#388E3C
```

## 認証フロー

```mermaid
sequenceDiagram
    participant CLI as Claude Code CLI
    participant AWS as AWS SDK（SigV4）
    participant STS as AWS STS
    participant IAMUser as IAM User<br/>AI-Developer
    participant IAMRole as IAM Role<br/>BedrockAccessRole
    participant VPN as VPN トンネル
    participant VPCE as VPC Endpoint
    participant BR as Bedrock Runtime

    Note over CLI: AWS_PROFILE=claude-code
    CLI->>AWS: API リクエスト
    AWS->>IAMUser: アクセスキーで認証
    AWS->>STS: AssumeRole（BedrockAccessRole）
    STS-->>AWS: 一時認証情報（STS Token）
    AWS->>VPN: SigV4 署名リクエスト
    Note over VPN: AWS_ENDPOINT_URL_BEDROCK_RUNTIME<br/>→ VPC Endpoint DNS
    VPN->>VPCE: HTTPS（PrivateLink 経由）
    VPCE->>BR: bedrock:InvokeModel
    BR-->>VPCE: レスポンス
    VPCE-->>VPN: レスポンス
    VPN-->>CLI: モデル応答
```

## デプロイフロー（管理者）

```mermaid
flowchart TD
    A["deploy.sh 実行"] --> B["証明書生成<br/>（easy-rsa 3.2.2）"]
    B --> B1["CA 証明書"]
    B --> B2["サーバー証明書"]
    B --> B3["クライアント証明書"]

    B1 & B2 & B3 --> C["ACM アップロード"]
    C --> D["CloudFormation デプロイ<br/>スタック: AABG-Claude-Code-ClientVPN"]

    D --> D1["VPC + サブネット"]
    D --> D2["VPC Endpoint<br/>（Bedrock PrivateLink）"]
    D --> D3["Client VPN Endpoint"]
    D --> D4["IAM User + Role"]

    D1 & D2 & D3 & D4 --> E[".ovpn ファイル生成"]
    E --> F["開発者向けファイル出力"]

    F --> F1["client-config.ovpn"]
    F --> F2["developer.env"]
    F --> F3["developer-aws-config.txt"]
    F --> F4["deploy-outputs.env"]

    style A fill:#e3f2fd,stroke:#1565C0
    style D fill:#fff3e0,stroke:#FF9800
    style F fill:#e8f5e9,stroke:#4CAF50
```

## 開発者セットアップフロー

```mermaid
flowchart LR
    A["管理者からファイル受領"] --> B["ファイル配置"]
    B --> B1[".ovpn → .devcontainer/vpn/"]
    B --> B2[".env 設定<br/>AWS_ENDPOINT_URL_BEDROCK_RUNTIME"]
    B --> B3["aws/credentials 設定<br/>アクセスキー"]
    B --> B4["aws/config 設定<br/>AssumeRole プロファイル"]

    B1 & B2 & B3 & B4 --> C["VS Code で開く<br/>Reopen in Container"]
    C --> D["コンテナ起動"]
    D --> E["connect-vpn.sh<br/>自動実行"]
    E --> F{"VPN 接続<br/>成功？"}
    F -->|"Yes"| G["tun0 確認<br/>+ STS 認証テスト"]
    F -->|"No"| H["警告表示<br/>（コンテナは継続）"]
    G --> I["Claude Code 利用可能"]

    style A fill:#fff3e0,stroke:#FF9800
    style C fill:#e3f2fd,stroke:#1565C0
    style I fill:#e8f5e9,stroke:#4CAF50
```

## CloudFormation リソースマップ

```mermaid
graph TB
    subgraph Stack["CFn スタック: AABG-Claude-Code-ClientVPN"]
        subgraph Network["ネットワーク"]
            VPC["VPC<br/>10.100.0.0/16"]
            Subnet["PrivateSubnet<br/>10.100.1.0/24"]
            RT["RouteTable"]
            RTA["SubnetRouteTableAssociation"]
        end

        subgraph VPCEndpoint["VPC Endpoint"]
            VPCE_R["BedrockVpcEndpoint<br/>com.amazonaws.ap-northeast-1<br/>.bedrock-runtime"]
            EPSG["EndpointSecurityGroup<br/>Ingress: VPN SG → 443"]
        end

        subgraph ClientVPN["Client VPN"]
            CVE_R["ClientVpnEndpoint<br/>UDP 443 / 相互認証 / スプリットトンネル"]
            TNA["VpnTargetNetworkAssociation"]
            AuthRule["VpnAuthorizationRule<br/>→ 10.100.0.0/16"]
            VPNSG["VpnSecurityGroup<br/>Ingress: 10.200.0.0/16"]
        end

        subgraph IAM_R["IAM"]
            IAMUser["BedrockUser<br/>（AI-Developer）"]
            AccessKey["BedrockUserAccessKey"]
            IAMRole["BedrockAccessRole<br/>bedrock:InvokeModel*"]
        end
    end

    VPC --> Subnet
    Subnet --> RT
    RT --> RTA
    Subnet --> VPCE_R
    VPCE_R --- EPSG
    CVE_R --> TNA
    TNA --> Subnet
    CVE_R --> AuthRule
    CVE_R --- VPNSG
    VPNSG -.->|"参照"| EPSG
    IAMUser --> AccessKey
    IAMUser -.->|"AssumeRole"| IAMRole

    style Stack fill:#fafafa,stroke:#333
    style Network fill:#e8f5e9,stroke:#4CAF50
    style VPCEndpoint fill:#e3f2fd,stroke:#1565C0
    style ClientVPN fill:#fff3e0,stroke:#FF9800
    style IAM_R fill:#f3e5f5,stroke:#9C27B0
```
