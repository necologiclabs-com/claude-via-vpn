FROM ubuntu:24.04

# 必要パッケージのインストール
RUN apt-get update && apt-get install -y --no-install-recommends \
    curl \
    unzip \
    jq \
    openssl \
    ca-certificates \
    less \
    groff \
    && rm -rf /var/lib/apt/lists/*

# AWS CLI v2 インストール
RUN curl -fsSL "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o /tmp/awscliv2.zip \
    && unzip -q /tmp/awscliv2.zip -d /tmp \
    && /tmp/aws/install \
    && rm -rf /tmp/aws /tmp/awscliv2.zip

# easy-rsa 3.2.2 インストール（Linux版 .tgz）
ENV EASYRSA_VERSION=3.2.2
RUN curl -fsSL "https://github.com/OpenVPN/easy-rsa/releases/download/v${EASYRSA_VERSION}/EasyRSA-${EASYRSA_VERSION}.tgz" \
    -o /tmp/easyrsa.tgz \
    && tar xzf /tmp/easyrsa.tgz -C /opt \
    && ln -s /opt/EasyRSA-${EASYRSA_VERSION}/easyrsa /usr/local/bin/easyrsa \
    && rm /tmp/easyrsa.tgz

# スクリプト配置（CRLF → LF 変換）
COPY scripts/ /scripts/
RUN sed -i 's/\r$//' /scripts/*.sh && chmod +x /scripts/*.sh

WORKDIR /work
