#!/usr/bin/env bash
set -euo pipefail

# ==============================
# CONFIG
# ==============================

USER_NAME="eg. mario"
SERVICE_NAME="eg. wordpress"
GITHUB_USER=""
ADMIN_GROUP="eg. wheel"

# ==============================
# ROOT CHECK
# ==============================

if [[ "$EUID" -ne 0 ]]; then
    echo "Run as root"
    exit 1
fi

# ==============================
# USERS
# ==============================

# Admin user
if ! id "$USER_NAME" &>/dev/null; then
    useradd -m -s /bin/bash "$USER_NAME"
fi

# Service user (no interactive login)
if ! id "$SERVICE_NAME" &>/dev/null; then
    useradd -r -m -s /usr/sbin/nologin "$SERVICE_NAME"
fi

# ==============================
# ADMIN GROUP
# ==============================

if ! getent group "$ADMIN_GROUP" >/dev/null; then
    groupadd "$ADMIN_GROUP"
fi

usermod -aG "$ADMIN_GROUP" "$USER_NAME"

# ==============================
# SSH KEY
# ==============================

USER_HOME="$(getent passwd "$USER_NAME" | cut -d: -f6)"
USER_GROUP="$(id -gn "$USER_NAME")"

install -d -m 700 -o "$USER_NAME" -g "$USER_GROUP" "$USER_HOME/.ssh"

curl -fsSL "https://github.com/${GITHUB_USER}.keys" \
    -o "$USER_HOME/.ssh/authorized_keys"

if [[ ! -s "$USER_HOME/.ssh/authorized_keys" ]]; then
    echo "ERROR: SSH keys not found"
    exit 1
fi

chown "$USER_NAME:$USER_GROUP" "$USER_HOME/.ssh/authorized_keys"
chmod 600 "$USER_HOME/.ssh/authorized_keys"

# ==============================
# SSH HARDENING
# ==============================

SSHD_CONFIG="/etc/ssh/sshd_config"
SSHD_DROPIN="/etc/ssh/sshd_config.d/99-setup.conf"

mkdir -p /etc/ssh/sshd_config.d

cat > "$SSHD_DROPIN" <<EOF
PubkeyAuthentication yes
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin no
EOF

# Validate SSH configuration
sshd -t

# Reload SSH
if systemctl is-active --quiet sshd; then
    systemctl reload sshd
elif systemctl is-active --quiet ssh; then
    systemctl reload ssh
fi

echo "Setup completed"
echo "Admin user: $USER_NAME"
echo "Service user: $SERVICE_NAME"
echo "GitHub SSH keys: $GITHUB_USER"
