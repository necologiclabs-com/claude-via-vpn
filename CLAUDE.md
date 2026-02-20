# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

AWS Client VPN + Dev Container environment for using Claude Code via AWS Bedrock. Two independent packages:

- **client-vpn-iac/**: CloudFormation-based IaC that creates VPC, VPC Endpoint, and Client VPN from scratch (admin use)
- **claude-code-devcontainer/**: Dev Container kit for developers using Claude Code through Bedrock VPC Endpoint

## Architecture

```
Developer PC (Windows/Mac)
  └─ Rancher Desktop (dockerd)
       └─ VS Code Dev Container (node:20-slim)
            ├─ OpenVPN (auto-connect on container start)
            │    └─ Client VPN Endpoint → VPC (10.100.0.0/16)
            │         └─ VPC Endpoint → Bedrock (PrivateLink)
            └─ Claude Code CLI
                 ├─ Auth: IAM Role (SigV4) — ~/.aws/ mount + AWS_PROFILE=claude-code
                 └─ Route: AWS_ENDPOINT_URL_BEDROCK_RUNTIME → VPN → VPC Endpoint → Bedrock

CloudFormation Stack (single template):
  ├─ VPC (10.100.0.0/16) + Private Subnet
  ├─ VPC Endpoint (com.amazonaws.ap-northeast-1.bedrock-runtime) — PrivateLink
  ├─ Client VPN Endpoint (mutual auth, split tunnel, 443/UDP)
  └─ IAM Role (BedrockAccessRole — bedrock:InvokeModel*)
```

## Package A: client-vpn-iac/

All scripts run inside Docker (ubuntu:24.04 + AWS CLI v2 + easy-rsa 3.2.2).

### Commands

```bash
# Full deploy (certs + VPC + VPC Endpoint + VPN + .ovpn)
docker compose run vpn-setup bash /scripts/deploy.sh

# Certificate generation only (for Management Console workflow)
docker compose run vpn-setup bash /scripts/generate-certs.sh

# Destroy all infrastructure
docker compose run vpn-setup bash /scripts/destroy.sh
```

### Key Files
- `cfn/client-vpn.yaml` — CloudFormation template (VPC, VPC Endpoint, Client VPN, IAM Role — all resources)
- `scripts/generate-certs.sh` — easy-rsa CA/server/client certs → ACM upload
- `scripts/deploy.sh` — Orchestrates cert generation, CFn deploy, .ovpn generation, VPC Endpoint DNS retrieval
- `scripts/destroy.sh` — Disassociates VPN subnets, deletes CFn stack

### Outputs (in output/)
- `certs/` — CA, server, client certificates and keys
- `cert-arns.env` — ACM certificate ARNs
- `client-config.ovpn` — Ready-to-use VPN client configuration
- `developer.env` — Template .env for developers (VPC Endpoint DNS pre-filled)
- `developer-aws-config.txt` — Sample ~/.aws/config and credentials for developers
- `deploy-outputs.env` — Endpoint ID, VPC Endpoint ID/DNS, Role ARN, VPN SG ID

## Package B: claude-code-devcontainer/

### Key Files
- `.devcontainer/devcontainer.json` — Dev Container config (NET_ADMIN, TUN device, VPN auto-connect, ~/.aws mount, AWS_PROFILE)
- `.devcontainer/Dockerfile` — node:20-slim with OpenVPN + Claude Code CLI
- `.devcontainer/scripts/connect-vpn.sh` — VPN auto-connect script (runs on container start)
- `.devcontainer/.env.example` — Template for AWS_ENDPOINT_URL_BEDROCK_RUNTIME
- `.devcontainer/vpn/client-config.ovpn` — VPN config file (git-ignored, provided by admin)

## Conventions

- **Language**: All README and script comments in Japanese
- **Tags**: Every AWS resource must have `Owner: AABG-rei-yamamoto` and `Project: AABG-Claude-Code`
- **CloudFormation stack name**: `AABG-Claude-Code-ClientVPN`
- **AWS profile**: `main`
- **Shell scripts**: bash, Linux-only (no PowerShell/bat), must run inside Docker containers
- **Bedrock auth**: IAM Role via `AWS_PROFILE` + `~/.aws/` mount (AssumeRole + SigV4)
- **Bedrock endpoint**: VPC Endpoint via `AWS_ENDPOINT_URL_BEDROCK_RUNTIME` (private connection)
- **Bedrock models**: `jp.anthropic.claude-sonnet-4-5-20250929-v1:0` (main), `jp.anthropic.claude-haiku-4-5-20251001-v1:0` (fast)
- **AWS region**: ap-northeast-1
