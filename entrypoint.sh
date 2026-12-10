#!/usr/bin/env bash
set -euo pipefail

ROOT_HOME="${YADED_ROOT_HOME:-/root}"
SSH_DIR="${YADED_SSH_DIR:-${ROOT_HOME}/.ssh}"
STATE_DIR="${YADED_STATE_DIR:-${ROOT_HOME}/.yaded}"
HOST_KEY_DIR="${STATE_DIR}/ssh_host_keys"
SKEL_DIR="${YADED_SKEL_DIR:-/opt/yaded/skel}"
SSHD_CONFIG_DIR="${YADED_SSHD_CONFIG_DIR:-/etc/ssh/sshd_config.d}"
SSHD_RUN_DIR="${YADED_SSHD_RUN_DIR:-/run/sshd}"
SSHD_BIN="${YADED_SSHD_BIN:-/usr/sbin/sshd}"
SHADOW_INIT_MARKER="${YADED_SHADOW_INIT_MARKER:-/etc/.yaded_shadow_initialized}"
ZONEINFO_DIR="${YADED_ZONEINFO_DIR:-/usr/share/zoneinfo}"
LOCALTIME_FILE="${YADED_LOCALTIME_FILE:-/etc/localtime}"
TIMEZONE_FILE="${YADED_TIMEZONE_FILE:-/etc/timezone}"
AUTH_CONFIG_FILE="${SSHD_CONFIG_DIR}/10-yaded-auth.conf"
HOSTKEY_CONFIG_FILE="${SSHD_CONFIG_DIR}/20-yaded-hostkeys.conf"

is_true() {
    case "${1,,}" in
        true|1|yes) return 0 ;;
        *) return 1 ;;
    esac
}

# Generate a 16-character alphanumeric password without SIGPIPE-prone pipes.
generate_random_password() {
    local raw=""
    while [[ ${#raw} -lt 16 ]]; do
        raw+="$(openssl rand -base64 32 | tr -dc 'A-Za-z0-9')"
    done
    printf '%s\n' "${raw:0:16}"
}

# Synchronize system timezone when TZ is overridden at container runtime.
sync_timezone() {
    if [[ -n "${TZ:-}" && -f "${ZONEINFO_DIR}/${TZ}" ]]; then
        mkdir -p "$(dirname "$LOCALTIME_FILE")" "$(dirname "$TIMEZONE_FILE")"
        ln -snf "${ZONEINFO_DIR}/${TZ}" "$LOCALTIME_FILE"
        printf '%s\n' "$TZ" > "$TIMEZONE_FILE"
    fi
}

# Seed default dotfiles into an empty or newly mounted /root without overwriting user files.
seed_root_home() {
    mkdir -p "$ROOT_HOME" "${ROOT_HOME}/.local/bin" "${ROOT_HOME}/workspace"
    chmod go-w "$ROOT_HOME"
    if [[ "$(id -u)" -eq 0 ]]; then
        chown root:root "$ROOT_HOME"
    fi
    if [[ -d "$SKEL_DIR" ]]; then
        while IFS= read -r -d '' item; do
            local base
            base="$(basename "$item")"
            if [[ ! -e "${ROOT_HOME}/${base}" ]]; then
                cp -a "$item" "${ROOT_HOME}/${base}"
            fi
        done < <(find "$SKEL_DIR" -mindepth 1 -maxdepth 1 -print0)
    fi
}

# Persist SSH host keys under /root/.yaded so container rebuilds keep the same host fingerprint.
ensure_persistent_host_keys() {
    mkdir -p "$HOST_KEY_DIR" "$SSHD_CONFIG_DIR"
    chmod 700 "$HOST_KEY_DIR"
    if [[ "$(id -u)" -eq 0 ]]; then
        chown root:root "$HOST_KEY_DIR"
    fi

    local key_type key_file
    : > "$HOSTKEY_CONFIG_FILE"
    for key_type in ed25519 ecdsa rsa; do
        key_file="${HOST_KEY_DIR}/ssh_host_${key_type}_key"
        if [[ ! -f "$key_file" ]]; then
            ssh-keygen -q -t "$key_type" -N "" -f "$key_file"
        fi
        chmod 600 "$key_file"
        if [[ -f "${key_file}.pub" ]]; then
            chmod 644 "${key_file}.pub"
        fi
        if [[ "$(id -u)" -eq 0 ]]; then
            chown root:root "$key_file"
            if [[ -f "${key_file}.pub" ]]; then
                chown root:root "${key_file}.pub"
            fi
        fi
        printf 'HostKey %s\n' "$key_file" >> "$HOSTKEY_CONFIG_FILE"
    done
}

sync_timezone
seed_root_home

mkdir -p "$SSH_DIR"
chmod 700 "$SSH_DIR"
if [[ "$(id -u)" -eq 0 ]]; then
    chown root:root "$SSH_DIR"
fi

ensure_persistent_host_keys

if [[ -n "${SSH_PUBLIC_KEY:-}" ]]; then
    auth_keys="${SSH_DIR}/authorized_keys"
    touch "$auth_keys"
    chmod 600 "$auth_keys"
    if [[ "$(id -u)" -eq 0 ]]; then
        chown root:root "$auth_keys"
    fi
    while IFS= read -r key || [[ -n "$key" ]]; do
        key="${key%$'\r'}"
        [[ -z "${key//[[:space:]]/}" ]] && continue
        if ! grep -qxF "$key" "$auth_keys"; then
            printf '%s\n' "$key" >> "$auth_keys"
        fi
    done <<< "$SSH_PUBLIC_KEY"
fi

if is_true "${DISABLE_PASSWORD_AUTH:-false}"; then
    if [[ ! -s "${SSH_DIR}/authorized_keys" ]]; then
        echo "ERROR: DISABLE_PASSWORD_AUTH=true requires SSH_PUBLIC_KEY or an existing non-empty ${SSH_DIR}/authorized_keys." >&2
        exit 1
    fi
    mkdir -p "$SSHD_CONFIG_DIR"
    printf 'PermitRootLogin prohibit-password\nPasswordAuthentication no\nKbdInteractiveAuthentication no\n' > "$AUTH_CONFIG_FILE"
else
    rm -f "$AUTH_CONFIG_FILE"
fi

# Track shadow initialization in container-ephemeral /etc so /root persistence never causes lockouts after rebuilds.
if [[ ! -f "$SHADOW_INIT_MARKER" ]]; then
    if is_true "${DISABLE_PASSWORD_AUTH:-false}"; then
        echo "Password authentication disabled; SSH key authentication enabled."
    else
        if [[ -n "${ROOT_PASSWORD:-}" ]]; then
            if [[ "$ROOT_PASSWORD" == *$'\n'* || "$ROOT_PASSWORD" == *$'\r'* ]]; then
                echo "ERROR: ROOT_PASSWORD must not contain newline characters." >&2
                exit 1
            fi
            printf 'root:%s\n' "$ROOT_PASSWORD" | chpasswd
            echo "Root password initialized from ROOT_PASSWORD."
        else
            password="$(generate_random_password)"
            printf 'root:%s\n' "$password" | chpasswd
            echo "WARNING: Change the password immediately after logging into the dev container for security reasons"
            printf 'root password: %s\n' "$password"
        fi

        if is_true "${FORCE_PASSWORD_CHANGE:-false}"; then
            chage -d 0 root
        fi
    fi

    mkdir -p "$(dirname "$SHADOW_INIT_MARKER")"
    : > "$SHADOW_INIT_MARKER"
    chmod 600 "$SHADOW_INIT_MARKER"
fi

mkdir -p "$SSHD_RUN_DIR"

# Start the SSH server as PID 1 and log to stderr for docker logs
exec "$SSHD_BIN" -D -e "$@"
