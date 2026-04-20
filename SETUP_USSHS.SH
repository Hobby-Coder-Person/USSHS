#!/bin/bash
# ==============================================================================
# SSH Interactive Dashboard Installer - V4 (The Fish Bridge Fix)
# Supports: Debian, Ubuntu, Arch, Fedora, CachyOS, Fish, Zsh, Bash
# ==============================================================================

set -euo pipefail

INFO()  { echo -e "\e[1;34m[INFO]\e[0m $1"; }
WARN()  { echo -e "\e[1;33m[WARN]\e[0m $1"; }
ERROR() { echo -e "\e[1;31m[ERROR]\e[0m $1"; exit 1; }
SUCCESS() { echo -e "\e[1;32m[SUCCESS]\e[0m $1"; }

if [[ "$EUID" -ne 0 ]]; then
    ERROR "This script must be run as root. Please use sudo."
fi

INFO "Starting Enterprise SSH Dashboard Setup..."

# ==========================================
# 1. Create the Pre-Login SSH Banner
# ==========================================
INFO "Deploying legal warning banner to /etc/ssh/sshd_banner..."

cat << 'EOF' > /etc/ssh/sshd_banner

WARNING: AUTHORIZED PERSONNEL ONLY

This system is for the use of authorized personnel only.
Individuals using this computer system are subject to having
all of their activities on this system monitored and recorded.

Anyone using this system expressly consents to such monitoring,
and is advised that if possible evidence of criminal activity
is found, that system personnel may provide the evidence
to domestic and foreign law enforcement officials.

Unauthorized access is a violation of applicable national laws and
international treaties. Violators may be subject to criminal prosecution,
extradition and civil liability in any relevant jurisdiction.

DISCONNECT IMMEDIATELY if you do not agree to the conditions stated in this warning.

EOF

# ==========================================
# 2. Deploy Dynamic Dashboard Script
# ==========================================
INFO "Generating dynamic dashboard script at /etc/profile.d/99-sysinfo-dashboard.sh..."

cat << 'EOF' > /etc/profile.d/99-sysinfo-dashboard.sh
#!/bin/bash

# Guard: Exit if non-interactive (Protects SCP/SFTP)
# UNLESS explicitly forced by a wrapper (like the Fish bridge)
[[ $- == *i* || -n "$FORCE_DASHBOARD" ]] || { return 0 2>/dev/null || exit 0; }

# --- Colors ---
C_RST='\e[0m'
C_GRN='\e[1;32m'
C_RED='\e[1;31m'
C_BLU='\e[1;34m'
C_YLW='\e[1;33m'
C_GRY='\e[1;30m'

# --- Metrics Gathering (with safe fallbacks) ---
HOSTNAME=$(hostname 2>/dev/null || echo "Unknown")

if command -v uptime >/dev/null 2>&1 && uptime -p >/dev/null 2>&1; then
    UPTIME=$(uptime -p | sed 's/up //')
else
    UPTIME=$(awk '{print int($1/3600)"h "int(($1%3600)/60)"m"}' /proc/uptime 2>/dev/null || echo "N/A")
fi

LOAD=$(awk '{print $1" "$2" "$3}' /proc/loadavg 2>/dev/null || echo "N/A")

MEM_USED=$(free -m 2>/dev/null | awk '/^Mem:/ {print $3}' || echo "0")
MEM_TOTAL=$(free -m 2>/dev/null | awk '/^Mem:/ {print $2}' || echo "1")
MEM_PCT=$(( MEM_TOTAL > 0 ? (100 * MEM_USED / MEM_TOTAL) : 0 ))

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
# 3. Dynamic Hijack (Silence OS Defaults & Fetch Tools)
# ==========================================
INFO "Configuring Dynamic Overrides for Distro greetings..."

# Debian/Ubuntu MOTD Suppressions
[ -d /etc/update-motd.d ] && chmod -x /etc/update-motd.d/* 2>/dev/null || true
touch /etc/hushlogin

# Bash/Zsh Fetch Hijack
cat << 'EOF' > /etc/profile.d/98-ssh-fetch-override.sh
if [[ -n "$SSH_CLIENT" || -n "$SSH_TTY" ]]; then
    function fastfetch() { :; }
    function neofetch() { :; }
fi
EOF

# Fish Fetch Hijack & Dashboard Bridge
mkdir -p /etc/fish/conf.d/
cat << 'EOF' > /etc/fish/conf.d/99-ssh-dashboard.fish
# Only execute for interactive SSH sessions
if status is-interactive; and set -q SSH_CLIENT
    # Hijack and neutralize fetch commands for this session only
    function fastfetch; end
    function neofetch; end

    # Execute the custom Bash dashboard and FORCE it to bypass the non-interactive block
    if test -f /etc/profile.d/99-sysinfo-dashboard.sh
        env FORCE_DASHBOARD=1 bash /etc/profile.d/99-sysinfo-dashboard.sh
    end
end
EOF

# ==========================================
# 4. Safe SSH Configuration Injection
# ==========================================
INFO "Injecting OpenSSH 9.8+ Compliant Rules..."
SSHD_CONFIG="/etc/ssh/sshd_config"

cp -a "$SSHD_CONFIG" "${SSHD_CONFIG}.bak_$(date +%s)"

sed -i '/^# --- BEGIN SSH DASHBOARD ---$/,/^# --- END SSH DASHBOARD ---$/d' "$SSHD_CONFIG"
sed -i '/^[[:space:]]*Banner /d' "$SSHD_CONFIG"
sed -i '/^[[:space:]]*PrintMotd /d' "$SSHD_CONFIG"
sed -i '/^[[:space:]]*PrintLastLog /d' "$SSHD_CONFIG"

cat << 'EOF' >> "$SSHD_CONFIG"

# --- BEGIN SSH DASHBOARD ---
Banner /etc/ssh/sshd_banner
PrintMotd no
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
