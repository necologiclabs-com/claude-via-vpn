FROM node:20-slim

# 必要パッケージのインストール（OpenVPN + Python + Docker CLI + ビルドツール）
RUN apt-get update && apt-get install -y --no-install-recommends \
    curl \
    jq \
    git \
    ca-certificates \
    openvpn \
    sudo \
    python3 \
    python3-pip \
    python3-venv \
    zip \
    unzip \
    gnupg \
    lsb-release \
    make \
    less \
    openssh-client \
    && rm -rf /var/lib/apt/lists/*

# Docker CLI のインストール（Docker-outside-of-Docker 用）
RUN install -m 0755 -d /etc/apt/keyrings \
    && curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc \
    && chmod a+r /etc/apt/keyrings/docker.asc \
    && echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/debian $(. /etc/os-release && echo "$VERSION_CODENAME") stable" > /etc/apt/sources.list.d/docker.list \
    && apt-get update \
    && apt-get install -y --no-install-recommends docker-ce-cli \
    && rm -rf /var/lib/apt/lists/*

# docker グループを作成し node ユーザーを追加（ホストのソケット共有用）
RUN groupadd -f docker && usermod -aG docker node

# AWS CLI v2 のインストール
RUN curl -fsSL "https://awscli.amazonaws.com/awscli-exe-linux-$(uname -m).zip" -o /tmp/awscliv2.zip \
    && unzip -q /tmp/awscliv2.zip -d /tmp \
    && /tmp/aws/install \
    && rm -rf /tmp/aws /tmp/awscliv2.zip

# AWS SAM CLI + Python 開発ツールのインストール
RUN pip3 install --break-system-packages aws-sam-cli boto3 cfn-lint

# node ユーザーに OpenVPN + Docker の sudo 権限を付与（パスワードなし）
RUN echo "node ALL=(ALL) NOPASSWD: /usr/sbin/openvpn, /usr/bin/kill, /usr/bin/cat" > /etc/sudoers.d/node-openvpn \
    && chmod 0440 /etc/sudoers.d/node-openvpn

# GitLab CLI (glab) のインストール
ARG GLAB_VERSION=1.85.1
RUN ARCH=$(dpkg --print-architecture) \
    && curl -fsSL "https://gitlab.com/gitlab-org/cli/-/releases/v${GLAB_VERSION}/downloads/glab_${GLAB_VERSION}_linux_${ARCH}.deb" -o /tmp/glab.deb \
    && dpkg -i /tmp/glab.deb \
    && rm /tmp/glab.deb

# git-secrets のインストール（AWS クレデンシャル誤コミット防止）
RUN git clone https://github.com/awslabs/git-secrets.git /tmp/git-secrets \
    && cd /tmp/git-secrets && make install \
    && rm -rf /tmp/git-secrets

# Claude Code CLI + TypeScript + AWS CDK のグローバルインストール
RUN npm install -g @anthropic-ai/claude-code typescript esbuild ts-node aws-cdk

# スクリプトの配置（CRLF → LF 変換）
COPY scripts/connect-vpn.sh /usr/local/bin/connect-vpn.sh
COPY scripts/start-local-services.sh /usr/local/bin/start-local-services.sh
COPY scripts/sam-local.sh /usr/local/bin/sam-local.sh
RUN sed -i 's/\r$//' /usr/local/bin/connect-vpn.sh /usr/local/bin/start-local-services.sh /usr/local/bin/sam-local.sh \
    && chmod +x /usr/local/bin/connect-vpn.sh /usr/local/bin/start-local-services.sh /usr/local/bin/sam-local.sh

# ディレクトリ作成（node ユーザー所有）
RUN mkdir -p /home/node/.claude \
    && chown -R node:node /home/node/.claude

# エンタープライズポリシーの配置（開発者による変更を防止）
COPY managed-settings.json /etc/claude-code/managed-settings.json
RUN chmod 444 /etc/claude-code/managed-settings.json

# --dangerously-skip-permissions を OS レベルで封じるラッパー
# 本来の claude シンボリックリンクを _claude-original にリネームし、
# ラッパースクリプトで引数をフィルタリングする
RUN mv /usr/local/bin/claude /usr/local/bin/_claude-original \
    && printf '#!/bin/bash\nfor arg in "$@"; do\n  case "$arg" in\n    --dangerously-skip-permissions)\n      echo "ERROR: --dangerously-skip-permissions はエンタープライズポリシーにより禁止されています。" >&2\n      exit 1\n      ;;\n  esac\ndone\nexec /usr/local/bin/_claude-original "$@"\n' > /usr/local/bin/claude \
    && chmod 755 /usr/local/bin/claude \
    && chown root:root /usr/local/bin/claude

USER node
WORKDIR /workspace
