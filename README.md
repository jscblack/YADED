# YADEinD
[![Docker Image CI](https://github.com/jscblack/YADED/actions/workflows/docker-image.yml/badge.svg)](https://github.com/jscblack/YADED/actions/workflows/docker-image.yml)

Yet Another Development Environment in Docker

## Example
Recommended Font: **MesloLGS NF**

Download: [Link1(Global)](https://mega.nz/file/7LZWBZQD#Jhuxhx4mwrrQEunCRjRuNKspWDKpXgzkV3n2Hy0kMgk)/[Link2(CN)](https://wwk.lanzoue.com/iaVgV21kpp4d)

![image](https://github.com/jscblack/YADED/assets/33062157/7dac7590-1582-42d5-a845-ddd5a6c5e02e)

## Feature
* Based on Ubuntu LTS: `24.04`
* Out-of-the-box Zsh with pre-configured Powerlevel10k theme (`/opt/oh-my-zsh`) and plugins (`git`, `zsh-autosuggestions`, `zsh-completions`, `zsh-syntax-highlighting`, `zsh-safe-rm`), managed self-contained in-repo ([shell/.zshrc](shell/.zshrc), [shell/.p10k.zsh](shell/.p10k.zsh)) with zero external Gist dependencies
* Pre-installed C/C++ toolchains (`build-essential`, `cmake`, `gdb`, latest stable LLVM `clang`/`clang++`/`clangd`/`lldb`/`lld`)
* Pre-installed NVM + Node.js LTS (`/opt/nvm` with `node`, `npm`, `npx` in `/usr/local/bin`)
* Pre-installed Python & MCP runtime basics (`python3`, `python3-venv`, `python3-pip`, `uv`, `uvx`)
* AI Agent & terminal productivity tools (`ripgrep`/`rg`, `fd-find`/`fd`, `jq`, `less`, `file`, `tree`, `rsync`)
* Remote session persistence & system tools (`tmux`, `htop`, `procps`, `curl`, `wget`, `git`, `vim`, `nano`, `zip`, `unzip`, `iproute2`, `net-tools`, `iputils-ping`, `traceroute`)
* **Full `/root` persistence & seamless VS Code Remote-SSH**: built-in runtimes live under `/opt`, default dotfiles auto-seed on first boot, and SSH host keys persist in `/root/.yaded/ssh_host_keys` so container rebuilds or image upgrades never trigger `known_hosts` warnings

## Image Tags

All tags are multi-arch (`linux/amd64` + `linux/arm64`), so Docker picks the right architecture automatically.

| Tag | Ubuntu version |
| --- | --- |
| `latest` | 24.04 |
| `ubuntu-24.04` | 24.04 |

Primary registry (Docker Hub): `jscblack/yaded:latest` (or `jscblack/yaded:ubuntu-24.04`).

> [!NOTE]
> For faster pulls in Mainland China, you can also use the Aliyun mirror if synced: `registry.cn-hangzhou.aliyuncs.com/jscblack/yaded:latest`.

## Usage

### Option A: Recommended (Persistent `/root` + SSH Public Key)
Mount both `/root` (for AI Agent state, VS Code Server, shell history, and SSH host keys) and `/root/workspace` (for code repositories), and pass your SSH public key:

```bash
docker run -d --init --name yaded -p 2222:22 \
  -e SSH_PUBLIC_KEY="$(cat ~/.ssh/id_ed25519.pub)" \
  -e DISABLE_PASSWORD_AUTH=true \
  -v "$(pwd)/yaded-root:/root" \
  -v "$(pwd)/workspace:/root/workspace" \
  jscblack/yaded:latest
```

### Option B: Quick Start (Auto-generated Password)
1. Start the container with `--init`:

   ```bash
   docker run -d --init --name yaded -p 2222:22 \
     -v "$(pwd)/yaded-root:/root" \
     -v "$(pwd)/workspace:/root/workspace" \
     jscblack/yaded:latest
   ```

2. On container creation, a random 16-character root password is generated and printed to stdout (never stored in plaintext on disk):

   ```bash
   docker logs yaded | grep password
   ```

3. Connect via Remote-SSH (e.g., VS Code Remote-SSH). To keep a fixed password across container rebuilds, pass `-e ROOT_PASSWORD="<your_password>"` instead of relying on `chpasswd` inside the container.

## Persistence & AI Agent Development

Because `/opt/oh-my-zsh` and `/opt/nvm` are decoupled from `/root` and default dotfiles are seeded from `/opt/yaded/skel` only when missing, mounting an empty host directory to `/root` works out of the box without shadowing `node`, `npm`, `zsh`, or Powerlevel10k.

- **What persists across container rebuilds & image upgrades** (when `/root` is mounted):
  - AI Agent histories, credentials, and configs (`~/.claude`, `~/.claude.json`, `~/.codex`, `~/.gemini`, `~/.config`, `~/.local/share`)
  - User-installed CLIs under `/root/.local/bin` (already on `PATH`) and `npx` cache under `/root/.npm`
  - VS Code Server & remote extensions (`~/.vscode-server`)
  - Shell history & user configs (`~/.zsh_history`, `~/.gitconfig`, `~/.zshrc`, `~/.p10k.zsh`, `~/.ssh`)
  - SSH host keys (`/root/.yaded/ssh_host_keys`), keeping the container fingerprint identical across rebuilds
- **What resets on container rebuild / image upgrade**:
  - System `apt` packages and global packages installed under `/opt/nvm` (container image layers).
  - For AI Agent CLIs that you want to survive upgrades, prefer user-local installs into `~/.local/bin` (such as native installers, `uv tool`, or `pipx`) or `npx`.

## Unraid Deployment Guide

A ready-to-use Unraid template is provided at [unraid/yaded.xml](unraid/yaded.xml).

### 1. Import the Template
On Unraid (via SSH or Terminal), download the template into DockerMan's user templates directory, then click **Docker -> Add Container -> Select a template -> YADED**:

```bash
curl -fsSL https://raw.githubusercontent.com/jscblack/YADED/main/unraid/yaded.xml \
  -o /boot/config/plugins/dockerMan/templates-user/my-yaded.xml
```

### 2. Recommended Volume & Credential Layout

| Setting | Recommended Value | Why |
| --- | --- | --- |
| Extra Parameters | `--init` | Reaps zombie processes when `sshd` runs as PID 1 |
| `/root` | `/mnt/cache/appdata/yaded/root` | **Use SSD Cache pool** (avoid `/mnt/user` FUSE overhead for VS Code Server, Git, and AI Agent small-file I/O) |
| `/root/workspace` | `/mnt/cache/appdata/yaded/workspace` | Keeps project repositories on SSD Cache alongside `root` under `appdata/yaded` for fast Git/build I/O, while staying separated from IDE/Agent state |
| `SSH_PUBLIC_KEY` + `DISABLE_PASSWORD_AUTH` | Your public key + `true` | Declarative, passwordless VS Code Remote-SSH login that survives every image update |
| `ROOT_PASSWORD` | Optional fixed password | Alternative if you prefer password login that persists across container rebuilds |

### 3. Container Upgrade Experience
When you click **Force Update** or pull a newer `jscblack/yaded:latest` image in Unraid:
- Persistent SSH host keys (`/root/.yaded/ssh_host_keys`) prevent `REMOTE HOST IDENTIFICATION HAS CHANGED` errors in VS Code.
- Your `~/.vscode-server` extensions, `~/.zsh_history`, and AI Agent histories remain intact.
- Shadow initialization is tracked inside the container (`/etc/.yaded_shadow_initialized`), so declarative credentials (`SSH_PUBLIC_KEY` / `ROOT_PASSWORD`) are re-applied cleanly without lockouts.

> [!NOTE]
> Files created by `root` inside `/root/workspace` will be owned by `root:root` on the Unraid host. If you also access `/mnt/cache/appdata/yaded/workspace` over SMB, run Unraid's **New Permissions** tool if needed or manage files primarily via SSH/VS Code.

## Configuration

### Runtime Environment Variables

| Variable | Default | Description |
| --- | --- | --- |
| `SSH_PUBLIC_KEY` | *(empty)* | One or more SSH public keys (newline-separated) appended idempotently to `/root/.ssh/authorized_keys` (`600`) |
| `ROOT_PASSWORD` | *(random)* | Custom `root` password applied on container creation/rebuild when password auth is enabled |
| `DISABLE_PASSWORD_AUTH` | `false` | Set to `true` to disable SSH password login (requires `SSH_PUBLIC_KEY` or an existing non-empty `authorized_keys`) |
| `FORCE_PASSWORD_CHANGE` | `false` | Set to `true` to expire the initial password on first login (`chage -d 0 root`); keep `false` for non-interactive Remote-SSH |
| `TZ` | `Asia/Shanghai` | Container timezone synchronized to `/etc/localtime` and `/etc/timezone` on startup |

### Build Arguments

You can customize the image when building locally:

```bash
docker build \
  --build-arg UBUNTU_VERSION=24.04 \
  --build-arg LLVM_VERSION=19 \
  --build-arg NODE_VERSION=22 \
  -t jscblack/yaded:custom .
```

| Build Arg | Default | Description |
| --- | --- | --- |
| `UBUNTU_VERSION` | `24.04` | Ubuntu base image tag (`24.04`+) |
| `LLVM_VERSION` | *(latest stable)* | Specific LLVM major version from `apt.llvm.org` |
| `NODE_VERSION` | `lts/*` | Node.js version installed via NVM |
| `NVM_VERSION` | `v0.40.3` | NVM release tag to install |
| `UV_IMAGE` | `ghcr.io/astral-sh/uv:latest` | Multi-stage source image providing `uv` and `uvx` binaries |
