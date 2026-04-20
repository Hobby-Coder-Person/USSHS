#!/bin/bash
# ==============================================================================
# SSH Interactive Dashboard Installer - Ultimate Edition
# Supports: Debian, Ubuntu, Arch, Fedora, RHEL, CachyOS, Alpine, etc.
# ==============================================================================

# Strict Bash Mode: Stop on errors, undefined variables, and pipe failures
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

INFO "Starting Enterprise SSH Dashboard Setup..."

# ==========================================
# 1. Create the Pre-Login SSH Banner
# ==========================================
INFO "Deploying legal warning banner to /etc/ssh/sshd_banner..."

cat << 'EOF' > /etc/ssh/sshd_banner
WARNING: AUTHORIZED ACCESS ONLY

This system is for the use of authorized users only. Individuals using
this computer system without authority, or in excess of their authority,
are subject to having all of their activities on this system monitored
and recorded by system personnel.

Anyone using this system expressly consents to such monitoring and
is advised that if such monitoring reveals possible evidence of
criminal activity, system personnel may provide the evidence of such
monitoring to domestic and foreign law enforcement officials.

DISCONNECT IMMEDIATELY if you do not agree to the conditions stated.
EOF

# ==========================================
# 2. Deploy Dynamic Dashboard Script
# ==========================================
INFO "Generating dynamic dashboard script at /etc/profile.d/99-sysinfo-dashboard.sh..."

cat << 'EOF' > /etc/profile.d/99-sysinfo-dashboard.sh
#!/bin/bash

# Exit immediately if not running interactively (Protects SCP/SFTP/Ansible)
[[ $- == *i* ]] || return 0

# --- Colors ---
C_RST='\e[0m'
C_GRN='\e[1;32m'
C_RED='\e[1;31m'
C_BLU='\e[1;34m'
C_YLW='\e[1;33m'
C_GRY='\e[1;30m'

# --- Metrics Gathering (with safe fallbacks) ---
HOSTNAME=$(hostname 2>/dev/null || echo "Unknown")

# Uptime: Fallback to parsing /proc/uptime if 'uptime -p' fails
if command -v uptime >/dev/null 2>&1 && uptime -p >/dev/null 2>&1; then
    UPTIME=$(uptime -p | sed 's/up //')
else
    UPTIME=$(awk '{print int($1/3600)"h "int(($1%3600)/60)"m"}' /proc/uptime 2>/dev/null || echo "N/A")
fi

LOAD=$(awk '{print $1" "$2" "$3}' /proc/loadavg 2>/dev/null || echo "N/A")

# Memory: Parse carefully to avoid missing data
MEM_USED=$(free -m 2>/dev/null | awk '/^Mem:/ {print $3}' || echo "0")
MEM_TOTAL=$(free -m 2>/dev/null | awk '/^Mem:/ {print $2}' || echo "1")
MEM_PCT=$(( MEM_TOTAL > 0 ? (100 * MEM_USED / MEM_TOTAL) : 0 ))

# Disk: Use POSIX output (-P) to prevent line wrapping on long overlayfs names
DISK_USED=$(df -hP / 2>/dev/null | awk 'NR==2 {print $3}' || echo "0")
DISK_TOTAL=$(df -hP / 2>/dev/null | awk 'NR==2 {print $2}' || echo "1")
DISK_PCT=$(df -hP / 2>/dev/null | awk 'NR==2 {print $5}' | tr -d '%' || echo "0")

# --- Threshold Colors ---
MEM_COL=$([ "$MEM_PCT" -ge 80 ] && echo "$C_RED" || echo "$C_GRN")
DISK_COL=$([ "$DISK_PCT" -ge 80 ] && echo "$C_RED" || echo "$C_GRN")

# --- UI Render ---
echo -e "${C_BLU}================================================================${C_RST}"
echo -e "  ${C_YLW}SYSTEM STATUS${C_RST} :: ${HOSTNAME}"
echo -e "${C_BLU}================================================================${C_RST}"
echo -e "  ${C_GRY}•${C_RST} Kernel:      $(uname -r 2>/dev/null || echo "Unknown")"
echo -e "  ${C_GRY}•${C_RST} Uptime:      $UPTIME"
echo -e "  ${C_GRY}•${C_RST} Load Avg:    $LOAD"
echo -e "  ${C_GRY}•${C_RST} Memory:      ${MEM_COL}${MEM_USED}MB / ${MEM_TOTAL}MB (${MEM_PCT}%)${C_RST}"
echo -e "  ${C_GRY}•${C_RST} Disk (/):    ${DISK_COL}${DISK_USED} / ${DISK_TOTAL} (${DISK_PCT}%)${C_RST}"
echo -e ""

echo -e "${C_BLU}================================================================${C_RST}"
echo -e "  ${C_YLW}SECURITY: LAST 3 LOGINS${C_RST}"
echo -e "${C_BLU}================================================================${C_RST}"
if command -v last >/dev/null 2>&1; then
    last -n 3 -a -i 2>/dev/null | head -n 3 | awk '{printf "  %-10s %-10s %-16s %-20s\n", $1, $2, $10, $3" "$4" "$5" "$6}'
else
    echo -e "  ${C_GRY}Audit logs unavailable ('last' command not found)${C_RST}"
fi
echo -e ""
EOF

chmod +x /etc/profile.d/99-sysinfo-dashboard.sh

# ==========================================
# 3. Silence OS Defaults & Fetch Tools
# ==========================================
INFO "Silencing default Distro MOTDs..."
[ -d /etc/update-motd.d ] && chmod -x /etc/update-motd.d/* 2>/dev/null || true
touch /etc/hushlogin

INFO "Hunting down and neutralizing fastfetch/neofetch configs..."

# Function to safely comment out lines in a file if it exists and is a regular file
disable_fetch() {
    local target_file="$1"
    if [[ -f "$target_file" && ! -L "$target_file" ]]; then
        sed -i 's/^[[:space:]]*fastfetch/# fastfetch disabled by dashboard script/g' "$target_file"
        sed -i 's/^[[:space:]]*neofetch/# neofetch disabled by dashboard script/g' "$target_file"
    fi
}

# Directories to search
GLOBAL_DIRS=("/etc/profile.d" "/etc/fish/conf.d")
for d in "${GLOBAL_DIRS[@]}"; do
    if [[ -d "$d" ]]; then
        for f in "$d"/*; do disable_fetch "$f"; done
    fi
done

# Individual specific files (System, Root, Skel)
SPECIFIC_FILES=(
    "/etc/bash.bashrc" "/etc/profile" "/etc/fish/config.fish"
    "/root/.bashrc" "/root/.zshrc" "/root/.config/fish/config.fish"
    "/etc/skel/.bashrc" "/etc/skel/.zshrc" "/etc/skel/.config/fish/config.fish"
)
for f in "${SPECIFIC_FILES[@]}"; do disable_fetch "$f"; done

# Safely iterate through all active user home directories
while IFS=: read -r user pass uid gid info home shell; do
    if [[ -d "$home" && "$uid" -ge 1000 ]]; then
        disable_fetch "$home/.bashrc"
        disable_fetch "$home/.zshrc"
        disable_fetch "$home/.config/fish/config.fish"
    fi
done < /etc/passwd

# ==========================================
# 4. Safe SSH Configuration Injection
# ==========================================
INFO "Injecting SSH Daemon rules (Idempotent)..."
SSHD_CONFIG="/etc/ssh/sshd_config"

# Create a backup just in case
cp -a "$SSHD_CONFIG" "${SSHD_CONFIG}.bak_$(date +%s)"

# Remove our custom block if it already exists (Idempotency)
sed -i '/^# --- BEGIN SSH DASHBOARD ---$/,/^# --- END SSH DASHBOARD ---$/d' "$SSHD_CONFIG"

# Also clear out any raw PrintMotd/Banner rules floating around from older scripts
sed -i '/^[[:space:]]*Banner /d' "$SSHD_CONFIG"
sed -i '/^[[:space:]]*PrintMotd /d' "$SSHD_CONFIG"
sed -i '/^[[:space:]]*PrintLastLog /d' "$SSHD_CONFIG"

# Inject the clean block
cat << 'EOF' >> "$SSHD_CONFIG"

# --- BEGIN SSH DASHBOARD ---
# Managed by automated setup script
Banner /etc/ssh/sshd_banner
PrintMotd no
PrintLastLog no
# --- END SSH DASHBOARD ---
EOF

# ==========================================
# 5. Anti-Lockout Validation & Restart
# ==========================================
INFO "Validating SSH configuration syntax..."
if ! sshd -t; then
    ERROR "Invalid SSH configuration detected! Reverting to backup to prevent lockout."
    mv "${SSHD_CONFIG}.bak_*" "$SSHD_CONFIG"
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

SUCCESS "Deployment complete! Open a new SSH session to view the dashboard."
