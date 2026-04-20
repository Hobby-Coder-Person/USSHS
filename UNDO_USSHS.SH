#!/bin/bash
# ==============================================================================
# SSH Interactive Dashboard REMOVAL Script
# Restores system defaults for Debian, Ubuntu, Arch, Fedora, etc.
# ==============================================================================

# Strict Bash Mode
set -euo pipefail

# --- Helper Functions ---
INFO()  { echo -e "\e[1;34m[INFO]\e[0m $1"; }
WARN()  { echo -e "\e[1;33m[WARN]\e[0m $1"; }
ERROR() { echo -e "\e[1;31m[ERROR]\e[0m $1"; exit 1; }
SUCCESS() { echo -e "\e[1;32m[SUCCESS]\e[0m $1"; }

# --- Privilege Check ---
if [[ "$EUID" -ne 0 ]]; then
    ERROR "This script must be run as root. Please use sudo."
fi

INFO "Starting SSH Dashboard Removal..."

# ==========================================
# 1. Remove Custom Scripts and Banners
# ==========================================
INFO "Removing custom dashboard script and banner..."

if [ -f /etc/profile.d/99-sysinfo-dashboard.sh ]; then
    rm -f /etc/profile.d/99-sysinfo-dashboard.sh
    SUCCESS "Deleted /etc/profile.d/99-sysinfo-dashboard.sh"
fi

if [ -f /etc/ssh/sshd_banner ]; then
    rm -f /etc/ssh/sshd_banner
    SUCCESS "Deleted /etc/ssh/sshd_banner"
fi

# ==========================================
# 2. Restore OS Defaults (MOTD)
# ==========================================
INFO "Restoring default OS greetings (MOTD)..."

# Re-enable update-motd.d scripts (Debian/Ubuntu)
if [ -d /etc/update-motd.d ]; then
    chmod +x /etc/update-motd.d/* 2>/dev/null || true
    SUCCESS "Re-enabled /etc/update-motd.d/ scripts"
fi

# Remove the hushlogin file to allow MOTD to print again
if [ -f /etc/hushlogin ]; then
    rm -f /etc/hushlogin
    SUCCESS "Removed system-wide /etc/hushlogin"
fi

# ==========================================
# 3. Restore fastfetch / neofetch
# ==========================================
INFO "Restoring fastfetch/neofetch in shell configurations..."

# Function to safely uncomment fetch tools
enable_fetch() {
    local target_file="$1"
    if [[ -f "$target_file" && ! -L "$target_file" ]]; then
        # This regex catches all variations of the disable string we used
        sed -i 's/^# fastfetch disabled.*/fastfetch/g' "$target_file"
        sed -i 's/^# neofetch disabled.*/neofetch/g' "$target_file"
    fi
}

# Directories to search
GLOBAL_DIRS=("/etc/profile.d" "/etc/fish/conf.d")
for d in "${GLOBAL_DIRS[@]}"; do
    if [[ -d "$d" ]]; then
        for f in "$d"/*; do enable_fetch "$f"; done
    fi
done

# Individual specific files (System, Root, Skel)
SPECIFIC_FILES=(
    "/etc/bash.bashrc" "/etc/profile" "/etc/fish/config.fish"
    "/root/.bashrc" "/root/.zshrc" "/root/.config/fish/config.fish"
    "/etc/skel/.bashrc" "/etc/skel/.zshrc" "/etc/skel/.config/fish/config.fish"
)
for f in "${SPECIFIC_FILES[@]}"; do enable_fetch "$f"; done

# Safely iterate through all active user home directories
while IFS=: read -r user pass uid gid info home shell; do
    if [[ -d "$home" && "$uid" -ge 1000 ]]; then
        enable_fetch "$home/.bashrc"
        enable_fetch "$home/.zshrc"
        enable_fetch "$home/.config/fish/config.fish"
    fi
done < /etc/passwd

SUCCESS "Fetch tools restored."

# ==========================================
# 4. Restore SSH Daemon Configuration
# ==========================================
INFO "Cleaning up /etc/ssh/sshd_config..."
SSHD_CONFIG="/etc/ssh/sshd_config"

# Create a backup before modifying
cp -a "$SSHD_CONFIG" "${SSHD_CONFIG}.bak_uninstall_$(date +%s)"

# Delete the specific block we injected
sed -i '/^# --- BEGIN SSH DASHBOARD ---$/,/^# --- END SSH DASHBOARD ---$/d' "$SSHD_CONFIG"

SUCCESS "SSH configuration cleaned."

# ==========================================
# 5. Anti-Lockout Validation & Restart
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

SUCCESS "System restored to default! Open a new SSH session to verify."
