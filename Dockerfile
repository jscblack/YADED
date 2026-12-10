# Ubuntu base image version; override with --build-arg UBUNTU_VERSION=<version>
ARG UBUNTU_VERSION=24.04
ARG UV_IMAGE=ghcr.io/astral-sh/uv:latest

FROM ${UV_IMAGE} AS uv
FROM ubuntu:${UBUNTU_VERSION}

SHELL ["/bin/bash", "-o", "pipefail", "-c"]

# Metadata
LABEL org.opencontainers.image.authors="jscblack@china" \
      org.opencontainers.image.source="https://github.com/jscblack/YADED" \
      org.opencontainers.image.description="Yet Another Development Environment in Docker"

# Set environment variables
ARG DEBIAN_FRONTEND=noninteractive
ENV TZ=Asia/Shanghai
ENV LANG=en_US.UTF-8
ENV LC_ALL=en_US.UTF-8
ENV PATH="/root/.local/bin:${PATH}"

# Define the package lists for easy maintenance
# Base packages
ARG BASE_PACKAGES="\
    ca-certificates \
    locales \
    apt-utils \
    openssh-client \
    openssh-server \
    tzdata"

# Network tools
ARG NETWORK_PACKAGES="\
    iputils-ping \
    net-tools \
    iproute2 \
    traceroute"

# Compiler tools
ARG COMPILER_PACKAGES="\
    build-essential \
    gdb \
    cmake"

# Python & MCP runtime basics
ARG PYTHON_PACKAGES="\
    python3 \
    python3-venv \
    python3-pip"

# AI Agent & terminal search/inspection utilities
ARG AI_CLI_PACKAGES="\
    ripgrep \
    fd-find \
    jq \
    less \
    file \
    tree \
    rsync"

# Remote session persistence & monitoring
ARG REMOTE_DEV_PACKAGES="\
    tmux \
    htop \
    procps"

# Miscellaneous tools
ARG MISC_PACKAGES="\
    curl \
    git \
    zip \
    unzip \
    vim \
    nano"

# LLVM dependencies
ARG LLVM_DEPENDENCIES="\
    lsb-release \
    wget \
    software-properties-common \
    gnupg"

# ZSH shell
ARG ZSH_PACKAGES="\
    zsh"

# Base Environment Setup
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        $BASE_PACKAGES \
        $NETWORK_PACKAGES \
        $COMPILER_PACKAGES \
        $PYTHON_PACKAGES \
        $AI_CLI_PACKAGES \
        $REMOTE_DEV_PACKAGES \
        $MISC_PACKAGES \
        $LLVM_DEPENDENCIES \
        $ZSH_PACKAGES \
    && ln -sf /usr/bin/fdfind /usr/local/bin/fd \
    # Configure locales
    && localedef -i en_US -c -f UTF-8 -A /usr/share/locale/locale.alias en_US.UTF-8 \
    # Configure timezone
    && ln -snf /usr/share/zoneinfo/${TZ} /etc/localtime \
    && echo ${TZ} > /etc/timezone \
    && dpkg-reconfigure --frontend noninteractive tzdata \
    # Remove apt lists in the same layer to actually shrink the image
    && rm -rf /var/lib/apt/lists/*

# Install LLVM toolchain
ARG LLVM_VERSION=""
RUN wget -qO /tmp/llvm.sh https://apt.llvm.org/llvm.sh \
    && chmod +x /tmp/llvm.sh \
    && llvm_ver="${LLVM_VERSION:-$(grep -oP 'CURRENT_LLVM_STABLE=\K\d+' /tmp/llvm.sh)}" \
    && test -n "$llvm_ver" \
    && /tmp/llvm.sh "$llvm_ver" \
    && for tool in clang clang++ clangd; do \
        test -x "/usr/bin/${tool}-${llvm_ver}" \
        && ln -sf "/usr/bin/${tool}-${llvm_ver}" "/usr/local/bin/${tool}"; \
    done \
    && for tool in lldb lld; do \
        if [ -x "/usr/bin/${tool}-${llvm_ver}" ]; then \
            ln -sf "/usr/bin/${tool}-${llvm_ver}" "/usr/local/bin/${tool}"; \
        fi; \
    done \
    && rm -rf /tmp/llvm.sh /var/lib/apt/lists/*

# Install Oh My Zsh, Powerlevel10k, and plugins directly under /opt/oh-my-zsh (no external installer script)
ENV ZSH=/opt/oh-my-zsh
RUN git clone --depth 1 https://github.com/ohmyzsh/ohmyzsh.git "$ZSH" \
    && git clone --recursive --depth 1 https://github.com/romkatv/powerlevel10k.git "$ZSH/custom/themes/powerlevel10k" \
    && git clone --recursive --depth 1 https://github.com/zsh-users/zsh-autosuggestions.git "$ZSH/custom/plugins/zsh-autosuggestions" \
    && git clone --recursive --depth 1 https://github.com/zsh-users/zsh-completions.git "$ZSH/custom/plugins/zsh-completions" \
    && git clone --recursive --depth 1 https://github.com/zsh-users/zsh-syntax-highlighting.git "$ZSH/custom/plugins/zsh-syntax-highlighting" \
    && git clone --recursive --depth 1 https://github.com/mattmc3/zsh-safe-rm.git "$ZSH/custom/plugins/zsh-safe-rm" \
    && find "$ZSH" -name '.git' -prune -exec rm -rf {} + \
    && chsh -s /bin/zsh

# Install NVM, Node.js and npm under /opt/nvm so mounting /root does not shadow node/npm
ARG NVM_VERSION="v0.40.3"
ARG NODE_VERSION="lts/*"
ENV NVM_DIR=/opt/nvm
RUN mkdir -p "$NVM_DIR" \
    && wget -qO /tmp/install-nvm.sh "https://raw.githubusercontent.com/nvm-sh/nvm/${NVM_VERSION}/install.sh" \
    && PROFILE=/dev/null NVM_DIR="$NVM_DIR" bash /tmp/install-nvm.sh \
    && rm -f /tmp/install-nvm.sh \
    && . "$NVM_DIR/nvm.sh" \
    && nvm install "$NODE_VERSION" \
    && nvm use "$NODE_VERSION" \
    && nvm alias default "$NODE_VERSION" \
    && NODE_BIN_DIR="$(dirname "$(nvm which current)")" \
    && ln -sf "$NODE_BIN_DIR/node" /usr/local/bin/node \
    && ln -sf "$NODE_BIN_DIR/npm" /usr/local/bin/npm \
    && ln -sf "$NODE_BIN_DIR/npx" /usr/local/bin/npx \
    && npm cache clean --force \
    && rm -rf "$NVM_DIR/.cache" "$NVM_DIR/.git" \
    && printf '\nexport NVM_DIR="/opt/nvm"\n[ -s "$NVM_DIR/nvm.sh" ] && \\. "$NVM_DIR/nvm.sh"\n[ -s "$NVM_DIR/bash_completion" ] && \\. "$NVM_DIR/bash_completion"\nexport PATH="$HOME/.local/bin:$PATH"\n' >> /root/.bashrc

# Install uv / uvx from official multi-arch image for Python & MCP tooling
COPY --from=uv /uv /uvx /usr/local/bin/

# Install shell configs and SSH setup after heavy toolchains for optimal layer caching
COPY shell/.zshrc /opt/yaded/skel/.zshrc
COPY shell/.p10k.zsh /opt/yaded/skel/.p10k.zsh
RUN mkdir -p /run/sshd /root/.ssh \
    && chmod 700 /root/.ssh \
    && printf 'PermitRootLogin yes\nPasswordAuthentication yes\nUseDNS no\nClientAliveInterval 60\nClientAliveCountMax 3\n' > /etc/ssh/sshd_config.d/50-yaded.conf \
    && printf 'PATH="/root/.local/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"\nLANG="en_US.UTF-8"\nLC_ALL="en_US.UTF-8"\nZSH="/opt/oh-my-zsh"\nNVM_DIR="/opt/nvm"\n' > /etc/environment \
    && printf 'LANG=en_US.UTF-8\nLC_ALL=en_US.UTF-8\n' > /etc/default/locale \
    && cp -a /opt/yaded/skel/.zshrc /root/.zshrc \
    && cp -a /opt/yaded/skel/.p10k.zsh /root/.p10k.zsh \
    && for f in .bashrc .profile; do \
        if [ -f "/root/${f}" ]; then cp -a "/root/${f}" "/opt/yaded/skel/${f}"; fi; \
    done

# Expose SSH port
EXPOSE 22

# Copy entrypoint
COPY --chmod=755 ./entrypoint.sh /entrypoint.sh

# Specify the entrypoint script
ENTRYPOINT ["/entrypoint.sh"]
