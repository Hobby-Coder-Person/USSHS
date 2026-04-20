#!/bin/bash
# ==============================================================================
# SSH Interactive Dashboard REMOVAL Script - V4
# Cleanly removes all Dynamic Hijacking files and restores SSH defaults.
# ==============================================================================

set -euo pipefail

# --- Helper Functions ---
INFO()  { echo -e "\e[1;34m[INFO]\e[0m $1"; }
WARN()  { echo -e "\e[1;33m[WARN]\e[0m $1"; }
ERROR() { echo -e "\e[1;31m[ERROR]\e[0m $1"; exit 1; }
SUCCESS() { echo -e "\e[1;32m[SUCCESS]\e[0m $1"; }

if [[ "$EUID" -ne 0 ]]; then
    ERROR "This script must be run as root. Please use sudo."
fi

INFO "Starting SSH Dashboard Removal..."

# ==========================================
# 1. Remove Custom Scripts and Banners
# ==========================================
INFO "Removing custom dashboard scripts, bridges, and banners..."

FILES_TO_REMOVE=(
    "/etc/profile.d/99-sysinfo-dashboard.sh"
    "/etc/profile.d/98-ssh-fetch-override.sh"
    "/etc/fish/conf.d/99-ssh-dashboard.fish"
    "/etc/ssh/sshd_banner"
)

for file in "${FILES_TO_REMOVE[@]}"; do
    if [ -f "$file" ]; then
        rm -f "$file"
        SUCCESS "Deleted $file"
    fi
done

# ==========================================
# 2. Restore OS Defaults (MOTD)
# ==========================================
INFO "Restoring default OS greetings (MOTD)..."

if [ -d /etc/update-motd.d ]; then
    chmod +x /etc/update-motd.d/* 2>/dev/null || true
    SUCCESS "Re-enabled /etc/update-motd.d/ scripts"
fi

if [ -f /etc/hushlogin ]; then
    rm -f /etc/hushlogin
    SUCCESS "Removed system-wide /etc/hushlogin"
fi

# ==========================================
# 3. Restore SSH Daemon Configuration
# ==========================================
INFO "Cleaning up /etc/ssh/sshd_config..."
SSHD_CONFIG="/etc/ssh/sshd_config"

# Create a backup before modifying
cp -a "$SSHD_CONFIG" "${SSHD_CONFIG}.bak_uninstall_$(date +%s)"

# Delete the specific block we injected
sed -i '/^# --- BEGIN SSH DASHBOARD ---$/,/^# --- END SSH DASHBOARD ---$/d' "$SSHD_CONFIG"

SUCCESS "SSH configuration cleaned."

# ==========================================
# 4. Anti-Lockout Validation & Restart
# ==========================================
INFO "Validating restored SSH configuration syntax..."
if ! sshd -t; then
    ERROR "Invalid SSH configuration detected after cleanup! Reverting to backup to prevent lockout."
    mv "${SSHD_CONFIG}.bak_uninstall_*" "$SSHD_CONFIG"
    exit 1
fi
SUCCESS "SSH syntax is valid."

INFO "Restarting SSH Daemon..."
if systemctl list-unit-files | grep -q "^sshd.service"; then
    systemctl restart sshd
elif systemctl list-unit-files | grep -q "^ssh.service"; then
    systemctl restart ssh
else
    WARN "Systemctl not found or ssh service name unknown. Please restart SSH manually."
fi

SUCCESS "System restored completely! Open a new SSH session to verify."
