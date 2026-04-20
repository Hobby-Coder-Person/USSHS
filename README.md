# USSHS (Universal SSH Setup)

USSHS is a shell script that automatically deploys a pre-login SSH warning banner and a dynamic post-login system dashboard across various Linux distributions.

## Features

* **Automated Banner:** Configures `sshd_config` to display a legal warning banner before login.
* **Dynamic Dashboard:** Deploys a system dashboard showing:
  * Hostname and Kernel version
  * System Uptime and Load Average
  * Memory and Root Disk Usage (with color-coded warnings at 80% capacity)
  * Last 3 user logins
* **MOTD Suppression:** Suppresses default OS messages of the day (MOTD) via `hushlogin` and permission changes.
* **Fetch Tool Hijack:** Dynamically suppresses default shell fetch tools (e.g., `fastfetch`, `neofetch`) during SSH sessions without altering global vendor configurations.
* **Modern Standards:** Compliant with OpenSSH 9.8+ syntax (removes the deprecated `PrintLastLog` directive).
* **Cross-Shell Compatibility:** Works seamlessly across Bash, Zsh, and Fish shells.

## Supported Systems

* Debian / Ubuntu
* Arch Linux / CachyOS / Garuda
* Fedora / RHEL
* *Any system utilizing standard systemd and POSIX coreutils.*

## Installation

To use this, download the setup script, make it executable, and run it as root:

```bash
chmod +x setup_usshs.sh
sudo ./setup_usshs.sh
```

## Uninstallation

To revert all changes and go back to normal, clean the sshd_config file, and restore default OS greetings, run the provided removal script as root:

```bash
chmod +x remove_usshs.sh
sudo ./remove_usshs.sh
```
