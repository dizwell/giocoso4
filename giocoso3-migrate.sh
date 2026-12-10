#!/usr/bin/env bash
##########################################################################################################
# giocoso3-migrate.sh: prepares a Giocoso 3 system for upgrading to Giocoso 4, by installing a MariaDB
# server on this computer and creating a giocoso3 database in it. Giocoso 3 can then be switched to Pro
# mode and its plays copied into that database; Giocoso 4 can then copy them into its own database.
# The full procedure: https://bbritten.com/giocoso4/manual/tupdates#upgrading_and_updating_giocoso
#
# To be run on the computer that has Giocoso 3 with the command: bash giocoso3-migrate.sh
#
# Notes: the supported systems are the same as Giocoso 4's: Void, Arch, Fedora, Debian, Ubuntu, RHEL
# (and its Alma and Rocky rebuilds), Raspberry Pi OS and MacOS (using Homebrew or MacPorts). Systems
# derived from one of the Linux families (Mint, Manjaro and so on) are recognised by the ID_LIKE line of
# their /etc/os-release, just as Giocoso 4's installer recognises them. Anything else is refused.
#
# The server setup follows Giocoso 4's own: MariaDB is installed, set to start at every boot, told to
# listen on all network interfaces (bind-address = 0.0.0.0, but only if no bind address is already set),
# tidied up with plain SQL (anonymous users and the test database removed) and then given a giocoso3
# database and user. The giocoso3 user can connect from this computer and from the local network only.
# No firewall settings are changed. Package manager output is kept in ~/giocoso-pro-install.log.
#
# The script can safely be run more than once: if the giocoso3 database already exists, the setup is
# skipped and only the final connection test is run. Like Giocoso 4's installer, it deletes itself when
# it finishes or is cancelled, unless it's the copy inside the program's own repository folder.
#
# The giocoso3 database is created with the utf8mb4 character set: this should allow practically
# all accented characters to be inserted into tables without a problem.
#
# Copyright © Howard Rogers 2019-2026
# Version 3.39 - 10th December 2026
#
# This program is free software: you can redistribute it and/or modify it under the
# terms of the GNU General Public License as published by the Free Software Foundation,
# version 2.0 only of the License.
#
# This program is distributed in the hope that it will be useful, but WITHOUT ANY
# WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS
# FOR A PARTICULAR PURPOSE.  See the GNU General Public License for more details.
#
# A copy of the GNU General Public License can be viewed at:
# https://www.gnu.org/licenses/old-licenses/gpl-2.0.en.html
##########################################################################################################

# =======================================================================================================
# Preliminary variables settings
# =======================================================================================================
# Built-in clear and reset (escape sequences, like the tput function below), so nothing here needs ncurses programs
clear() { printf '\033[H\033[2J'; }
reset() { printf '\033c'; }

PROGVERSION=3.39 COPYRIGHT="2019-2026"
YPOS=6
LOGFILE="$HOME/giocoso-pro-install.log"
MANUALURL="https://bbritten.com/giocoso4/manual/tupdates#upgrading_and_updating_giocoso"

# The script deletes itself when it finishes or is cancelled, whatever it was saved as, unless it's the copy
# inside a program's own repository folder
SCRIPTFILE="$0"
if git -C "$(dirname "$SCRIPTFILE")" rev-parse --is-inside-work-tree >/dev/null 2>&1; then SCRIPTFILE=""; fi

HOTKEY=11 DRAWLINES=2 MAINTEXT=11 LOGO=6 INFOTEXT=11 SPINNER=12 ALERT=1

# =======================================================================================================
# Screen functions (as Giocoso 4's installer)
# =======================================================================================================

tput() {
	local VERSION='bash tput (1.0.0)'

	local opt OPTIND OPTARG
	while getopts 'ST:V' opt; do
		case "$opt" in
			S) command tput "$@"; return $?;;
			T) true;;
			V) echo "$VERSION"; return 0;;
		esac
	done
	shift "$((OPTIND - 1))"

	local ESC=$'\x1b'
	case "$1" in
		bel) echo -n $'\x7';;
		sgr0 | me) echo -n "$ESC[0m";;
		bold) echo -n "$ESC[1m";;
		dim) echo -n "$ESC[2m";;
		rev) echo -n "$ESC[7m";;
		blink) echo -n "$ESC[5m";;
		setaf | AF) echo -n "$ESC[38;5;$2m";;
		setab | AB) echo -n "$ESC[48;5;$2m";;
		sc) echo -n "${ESC}7";;
		rc) echo -n "${ESC}8";;
		cnorm) echo -n "$ESC[?25h";;
		civis) echo -n "$ESC[?25l";;
		smcup) echo -n "$ESC[?1049h";;
		rmcup) echo -n "$ESC[?1049l";;
		clear) echo -n "$ESC[H$ESC[2J";;
		reset) echo -n "${ESC}c";;
		home) echo -n "$ESC[H";;
		cuu) echo -n "$ESC[$2A";;
		cud) echo -n "$ESC[$2B";;
		cuf) echo -n "$ESC[$2C";;
		cub) echo -n "$ESC[$2D";;
		cup)
			local row=$(($2 + 1))
			local col=$(($3 + 1))
			echo -n "$ESC[$row;${col}H";;
		*) command tput "$@"; return $?;;
	esac
}

function print_header {
tput setaf $DRAWLINES; echo -e "┌───────────────────────────────────────────────────────────────────────────────────────────────────┐
│                                                                                                   │
│                                                                                                   │
│                                                                                                   │
└───────────────────────────────────────────────────────────────────────────────────────────────────┘"
tput cup  1 4; tput setaf $LOGO; echo "♬♪ Giocoso: The Classical Music Player ♬♪"
tput cup  2 4; tput setaf $LOGO; echo "Copyright © H. Rogers $COPYRIGHT"
tput cup  3 4; tput setaf $LOGO; echo "Version $PROGVERSION"
RELTEXT="PRO DATABASE SETUP"
tput cup  3 $(( 97 - ${#RELTEXT} )); tput setaf $LOGO; echo "$RELTEXT"
}

function exit_program {
# Tidy up and leave, removing this script unless it's the repository's own copy
rm -f "$SCRIPTFILE" >/dev/null 2>&1
tput cnorm
reset
exit "${1:-1}"
}

function fail {
# A screen of its own for whatever went wrong, then quit
tput clear; print_header
tput cup 6 4; tput setaf $ALERT; echo -e "$1" | fold -s -w 76 | sed '2,$s/^/    /'
echo ""; tput setaf $ALERT; read -n 1 -s -p "    Quitting in the meantime. Press a key to exit."
tput sgr0
exit_program 1
}

function step {
# Show what's happening now, one line below the last, and leave the cursor at its end for done_step
tput cup $YPOS 4; tput setaf $MAINTEXT; echo -n "$1"
YPOS=$((YPOS + 2))
}

function done_step {
tput setaf $INFOTEXT; echo " Done."; tput setaf $MAINTEXT
}

function logit {
# Note a heading in the log, so its contents can be followed
echo "" >> "$LOGFILE"; echo "==== $1 ($(date '+%Y-%m-%d %H:%M:%S')) ====" >> "$LOGFILE"
}

trap exit_program TERM      # Trap to quit nicely if the terminal is closed by clicking 'X' icon in window titlebar
trap exit_program SIGHUP    # Same thing, different signal
trap exit_program INT       # Trap to quit nicely on Ctrl+C

# =======================================================================================================
# Checking functions
# =======================================================================================================

function detect_os {
# Put the OS into its family, exactly as Giocoso 4's giooscheck.sh does
if [[ -f /etc/os-release ]]; then
  OS=$(. /etc/os-release; echo "$NAME")
else
  OS=$(uname -s)
fi
OS=${OS^^}

if [[ $OS == *"DARWIN"* ]]; then OSFAMILY="MACOS"; fi
if [[ $OS == *"ARCH"* ]]; then OSFAMILY="ARCH"; fi
if [[ $OS == *"VOID"* ]]; then OSFAMILY="VOID"; fi
if [[ $OS == *"ALMA"* ]]; then OSFAMILY="RHEL"; fi
if [[ $OS == *"ROCKY"* ]]; then OSFAMILY="RHEL"; fi
if [[ $OS == *"RHEL"* || $OS == *"RED HAT"* ]]; then OSFAMILY="RHEL"; fi
if [[ $OS == *"FEDORA"* ]]; then OSFAMILY="FEDORA"; fi
if [[ $OS == *"DEBIAN"* ]]; then OSFAMILY="DEBIAN"; fi
if [[ $OS == *"UBUNTU"* ]]; then OSFAMILY="UBUNTU"; fi
# A derivative that calls itself by its own name (Mint, Manjaro...) still says what it is built on, closest
# parent first, in os-release's ID_LIKE line: use the first supported family listed there
if [[ -z $OSFAMILY && -f /etc/os-release ]]; then
  for PARENT in $(. /etc/os-release; echo "${ID_LIKE^^}"); do
    case $PARENT in
      ARCH|VOID|RHEL|FEDORA|DEBIAN|UBUNTU) OSFAMILY=$PARENT; OS=$PARENT; break ;;
    esac
  done
fi
if [[ -z $OSFAMILY ]]; then OSFAMILY="ELSE"; fi

# Raspberry Pi is different from vanilla Debian
if [[ -f /etc/rpi-issue ]]; then OSFAMILY="RASPBIAN"; fi
}

function check_sudo {
# As Giocoso 4's installer does: sudo must be present and usable, otherwise stop and say why
tput clear; print_header
if ! command -v sudo >/dev/null 2>&1; then
  fail "The Pro database can't be set up, because the 'sudo' program isn't installed on this computer. It's needed to install the database software. Please install sudo and add your user to the sudoers file, then run this script again."
fi
tput cup 6 0; tput setaf $ALERT; tput cnorm
if ! sudo -p $'\r    Please supply the sudo password for %u: ' -v; then
  fail "The Pro database can't be set up until your user can use sudo: you don't appear to be in the sudoers file, or the password wasn't accepted. Please fix that, then run this script again."
fi
tput civis; tput setaf $MAINTEXT
# Keep sudo status for as long as the script runs
while true; do sudo -n true; sleep 60; kill -0 "$$" || exit; done 2>/dev/null &
}

function choose_mac_pkgmanager {
# As Giocoso 4's installer does: Homebrew or MacPorts, whichever the user already has
tput clear; print_header
tput cup 6 4; tput setaf $INFOTEXT; echo -e "Do you want to use Homebrew (h) or MacPorts (m) as your package installer? Whatever you choose must already have been installed by you, manually.\n\nDo not mix package installers: if you've already used one or the other (for Giocoso 3, say), stick to that one now." | fold -s -w 76 | sed '2,$s/^/    /'
while true; do
  echo ""; tput setaf $ALERT; read -s -n 1 -p "    Homebrew or MacPorts, then? (h/m): " input; echo ""
  case "$input" in
    [hH]) command -v brew >/dev/null 2>&1 || fail "Homebrew does not appear to be installed on this computer. Install it first, manually, then run this script again."
          pkgmanager=homebrew; break ;;
    [mM]) command -v port >/dev/null 2>&1 || fail "MacPorts does not appear to be installed on this computer. Install it first, manually, then run this script again."
          pkgmanager=macports; break ;;
    *)    echo ""; tput setaf $MAINTEXT; echo "    Invalid input: only h or m are allowed. Please try again." ;;
  esac
done
tput setaf $MAINTEXT
}

# =======================================================================================================
# Database functions
# =======================================================================================================

function wait_for_db {
# MariaDB takes a few seconds to accept connections after it is (re)started: wait for it, for up to a minute
local waited=0
until ${SUDODB-sudo} mariadb -e "select 1;" >/dev/null 2>&1; do
  sleep 1
  waited=$((waited + 1))
  if [[ $waited -ge 60 ]]; then
    fail "MariaDB has not started responding after a minute, so the giocoso3 database could not be created. Run this script again once MariaDB is running.\n\nThe details of what was done so far are in $LOGFILE"
  fi
done
}

function init_datadir {
# Arch and Void don't create MariaDB's data folder when the package is installed: do it, unless it's already there
if ! sudo test -d /var/lib/mysql/mysql; then
  sudo mariadb-install-db --user=mysql --basedir=/usr --datadir=/var/lib/mysql >> "$LOGFILE" 2>&1
fi
}

function install_mariadb {
# Install the MariaDB server and make sure it starts now and at every boot
local PKGFAIL="The MariaDB server software could not be installed.\n\nThe package manager's own messages are in $LOGFILE"
if [[ $OSFAMILY == "MACOS" && $pkgmanager == "macports" ]]; then
  step "Installing MariaDB (MacPorts builds it from source: 30 minutes or more)..."
else
  step "Installing the MariaDB database server. Please wait..."
fi
logit "Installing MariaDB on $OSFAMILY"
case "$OSFAMILY" in
  DEBIAN|UBUNTU|RASPBIAN)
    sudo apt-get -o DPkg::Lock::Timeout=300 -y update >> "$LOGFILE" 2>&1
    sudo DEBIAN_FRONTEND=noninteractive apt-get -o DPkg::Lock::Timeout=300 -y install mariadb-server >> "$LOGFILE" 2>&1 || fail "$PKGFAIL"
    sudo systemctl enable --now mariadb.service >> "$LOGFILE" 2>&1
    ;;
  FEDORA|RHEL)
    sudo dnf -y install mariadb-server >> "$LOGFILE" 2>&1 || fail "$PKGFAIL"
    sudo systemctl enable --now mariadb.service >> "$LOGFILE" 2>&1
    ;;
  ARCH)
    sudo pacman -Sy --noconfirm mariadb >> "$LOGFILE" 2>&1 || fail "$PKGFAIL"
    init_datadir
    sudo systemctl enable --now mariadb.service >> "$LOGFILE" 2>&1
    ;;
  VOID)
    sudo xbps-install -Sy mariadb >> "$LOGFILE" 2>&1 || fail "$PKGFAIL"
    init_datadir
    # Void uses runit, not systemd: a service runs (now and at every boot) once it's linked into /var/service
    if [[ -d /etc/sv/mysqld ]]; then VOIDSVC=mysqld; elif [[ -d /etc/sv/mariadb ]]; then VOIDSVC=mariadb; else fail "MariaDB was installed, but its runit service could not be found in /etc/sv."; fi
    if [[ ! -e /var/service/$VOIDSVC ]]; then sudo ln -s /etc/sv/$VOIDSVC /var/service/; fi
    ;;
  MACOS)
    if [[ $pkgmanager == "homebrew" ]]; then
      # Sonoma (14.x) and earlier need two extra packages compiled from source before MariaDB will install
      MACOS_MAJOR=$(sw_vers -productVersion | cut -d. -f1)
      if [[ $MACOS_MAJOR -lt 15 ]]; then brew install --quiet --build-from-source groonga simdjson >> "$LOGFILE" 2>&1; fi
      brew install --quiet mariadb@11.4 >> "$LOGFILE" 2>&1 || fail "$PKGFAIL"
      export PATH="$(brew --prefix mariadb@11.4)/bin:$PATH"
      brew services start mariadb@11.4 >> "$LOGFILE" 2>&1
    else
      sudo port -N install mariadb-11.4-server >> "$LOGFILE" 2>&1 || fail "$PKGFAIL"
      sudo port select mysql mariadb-11.4 >> "$LOGFILE" 2>&1
      prefix="/opt/local"
      sudo mkdir -p ${prefix}/var/db/mariadb-11.4
      sudo chown _mysql:_mysql ${prefix}/var/db/mariadb-11.4
      if ! sudo test -d ${prefix}/var/db/mariadb-11.4/mysql; then
        (cd /tmp && sudo -u _mysql ${prefix}/lib/mariadb-11.4/bin/mariadb-install-db >> "$LOGFILE" 2>&1)
      fi
      sudo port load mariadb-11.4-server >> "$LOGFILE" 2>&1
      sudo ln -sf "/opt/local/bin/mysql" "/opt/local/bin/mariadb"
    fi
    ;;
esac
wait_for_db
done_step
}

function restart_mariadb {
# Restart MariaDB so a configuration change takes effect, then wait until it really is responding
case "$OSFAMILY" in
  VOID) sudo sv restart $VOIDSVC >> "$LOGFILE" 2>&1 ;;
  MACOS)
    if [[ $pkgmanager == "homebrew" ]]; then
      # Wait until it really has stopped (Homebrew returns before it has), then start it again
      brew services stop mariadb@11.4 >> "$LOGFILE" 2>&1
      for i in {1..60}; do mariadb -e "select 1;" >/dev/null 2>&1 || break; sleep 1; done
      brew services start mariadb@11.4 >> "$LOGFILE" 2>&1
    else
      sudo port unload mariadb-11.4-server >> "$LOGFILE" 2>&1
      sudo port load mariadb-11.4-server >> "$LOGFILE" 2>&1
    fi
    ;;
  *) sudo systemctl restart mariadb.service >> "$LOGFILE" 2>&1 ;;
esac
wait_for_db
}

function get_network {
# Determine this machine's IPv4 address, subnet mask and network, as Giocoso 4 does
if [[ $OSFAMILY == "MACOS" ]]; then
  NETIF=$(route get default 2>/dev/null | awk '/interface:/{print $2}')
  IPADDR=$(ipconfig getifaddr "$NETIF" 2>/dev/null)
  NETMASK=$(ipconfig getoption "$NETIF" subnet_mask 2>/dev/null)
else
  NETIF=$(ip route get 1.1.1.1 2>/dev/null | awk '{print $5; exit}')
  IPADDR=$(ip -4 addr show "$NETIF" 2>/dev/null | awk '/inet / {print $2; exit}' | cut -d/ -f1)
  CIDR=$(ip -4 addr show "$NETIF" 2>/dev/null | awk '/inet / {print $2; exit}' | cut -d/ -f2)
  if [[ -n $CIDR ]]; then
    MASK=$(( 0xFFFFFFFF << (32-CIDR) & 0xFFFFFFFF ))
    NETMASK="$((MASK>>24&255)).$((MASK>>16&255)).$((MASK>>8&255)).$((MASK&255))"
  fi
fi
if [[ -n $IPADDR && -n $NETMASK ]]; then
  IFS=. read -r i1 i2 i3 i4 <<< "$IPADDR"
  IFS=. read -r m1 m2 m3 m4 <<< "$NETMASK"
  NETWORK="$((i1 & m1)).$((i2 & m2)).$((i3 & m3)).$((i4 & m4))"
fi
}

function configure_mariadb {
step "Configuring MariaDB to accept connections from your network..."
logit "Configuring MariaDB"
# Which configuration file should get the bind address? Homebrew has its own, belonging to the user; otherwise
# ask MariaDB, and if it can't say (mysqld isn't always on the search path), use /etc/my.cnf, which MariaDB
# always reads
if [[ $OSFAMILY == "MACOS" && $pkgmanager == "homebrew" ]]; then
  MYCNF="$(brew --prefix)/etc/my.cnf"
else
  MYCNF=$(mysqld --verbose --help 2>/dev/null | awk '/Default options are read from the following files/{getline; print $1; exit}')
  [[ -z $MYCNF ]] && MYCNF=/etc/my.cnf
fi
echo "Configuration file: $MYCNF" >> "$LOGFILE"

# If a bind-address is already set in that file, leave it alone. If not, append one of 0.0.0.0, meaning
# 'listen for connection requests coming from any and all network interfaces'. MacPorts' MariaDB also
# needs telling to accept network connections at all.
CHANGED=0
if ! grep -qE '^[[:space:]]*bind-address[[:space:]]*=' "$MYCNF" 2>/dev/null; then
  echo "" | ${SUDODB-sudo} tee -a "$MYCNF" >/dev/null
  echo "[mysqld]" | ${SUDODB-sudo} tee -a "$MYCNF" >/dev/null
  echo "bind-address = 0.0.0.0" | ${SUDODB-sudo} tee -a "$MYCNF" >/dev/null
  CHANGED=1
fi
if [[ $OSFAMILY == "MACOS" && $pkgmanager == "macports" ]] && ! grep -qE '^[[:space:]]*skip-networking[[:space:]]*=[[:space:]]*0' "$MYCNF" 2>/dev/null; then
  echo "[mysqld]" | sudo tee -a "$MYCNF" >/dev/null
  echo "skip-networking=0" | sudo tee -a "$MYCNF" >/dev/null
  CHANGED=1
fi
if [[ $CHANGED -eq 1 ]]; then restart_mariadb; fi

# Tidy up as Giocoso 4 does: no anonymous users, no remote root, no test database
${SUDODB-sudo} mariadb >> "$LOGFILE" 2>&1 <<'EOF'
DELETE FROM mysql.global_priv WHERE User='';
DELETE FROM mysql.global_priv WHERE User='root' AND Host NOT IN ('localhost', '127.0.0.1', '::1');
DROP DATABASE IF EXISTS test;
DELETE FROM mysql.db WHERE Db='test' OR Db LIKE 'test\_%';
FLUSH PRIVILEGES;
EOF
done_step
}

function create_db {
# Create the giocoso3 database and user: the user may connect from this computer and from the local network
step "Creating the giocoso3 database and user..."
logit "Creating the giocoso3 database and user"
{
${SUDODB-sudo} mariadb -e "create database if not exists giocoso3 character set = 'utf8mb4' collate = 'utf8mb4_general_ci'"
${SUDODB-sudo} mariadb -e "create user if not exists 'giocoso3'@'localhost' identified by 'giocoso3'"
${SUDODB-sudo} mariadb -e "grant all on *.* to 'giocoso3'@'localhost'"
if [[ -n $NETWORK ]]; then
  ${SUDODB-sudo} mariadb -e "create user if not exists 'giocoso3'@'$NETWORK/$NETMASK' identified by 'giocoso3'"
  ${SUDODB-sudo} mariadb -e "grant all on *.* to 'giocoso3'@'$NETWORK/$NETMASK'"
fi
${SUDODB-sudo} mariadb -e "flush privileges"
} >> "$LOGFILE" 2>&1
done_step
}

function test_db {
# Prove the result by logging in as giocoso3, locally and (if there is one) over the network address
step "Testing a login as the giocoso3 user..."
LOCALOK=0; NETOK=0
mariadb -u giocoso3 -pgiocoso3 giocoso3 -e "select 1;" >/dev/null 2>&1 && LOCALOK=1
if [[ -n $IPADDR ]]; then
  mariadb -h "$IPADDR" -P 3306 -u giocoso3 -pgiocoso3 giocoso3 -e "select 1;" >/dev/null 2>&1 && NETOK=1
fi
done_step

tput clear; print_header
if [[ $LOCALOK -eq 1 && ( $NETOK -eq 1 || -z $IPADDR ) ]]; then
  if [[ -n $IPADDR ]]; then SERVERTEXT="$IPADDR, port 3306"; else SERVERTEXT="127.0.0.1, port 3306 (no network address could be found for this computer)"; fi
  tput cup 6 4; tput setaf $INFOTEXT; echo -e "All MySQL server preparations are complete: the giocoso3 database is ready for use.\n\nThis server is accessible at $SERVERTEXT. Enter that address and port in Giocoso 3's Administration -> Option 1, then initialise the global database from Giocoso 3's Pro menu.\n\nThe full upgrade procedure is described at:\n$MANUALURL" | fold -s -w 76 | sed '2,$s/^/    /'
  RESULT=0
elif [[ $LOCALOK -eq 1 ]]; then
  tput cup 6 4; tput setaf $ALERT; echo -e "The giocoso3 database works on this computer, but a test login over the network address ($IPADDR, port 3306) failed. You can still use 127.0.0.1, port 3306, from this computer.\n\nThe details of what was done are in $LOGFILE" | fold -s -w 76 | sed '2,$s/^/    /'
  RESULT=1
else
  tput cup 6 4; tput setaf $ALERT; echo -e "Setup finished, but a test login as the giocoso3 user failed: the database is not ready for use.\n\nThe details of what was done are in $LOGFILE" | fold -s -w 76 | sed '2,$s/^/    /'
  RESULT=1
fi
echo ""; tput setaf $ALERT; read -n 1 -s -p "    Press a key to exit."
tput sgr0
exit_program $RESULT
}

# =======================================================================================================
# Main code starts here
# =======================================================================================================

# Attempt to resize the terminal to 29 rows and 105 columns, as Giocoso 4's installer does
tput civis; printf '\e[8;29;105t'
clear; print_header

detect_os
if [[ $OSFAMILY == "ELSE" ]]; then
  fail "Unknown or unsupported operating system: this script works only on Void, Arch, Fedora, Debian, Ubuntu, RHEL, Raspberry Pi OS and MacOS."
fi

# Is Giocoso 3 already in Pro mode? It is if its configuration file names a MySQL server. With no configuration file
# (this being a separate server, say), a MySQL or MariaDB server already running here is taken to mean the same.
G3CONF="$HOME/.local/share/giocoso3/txt/giocoso.conf"
PROMODE=0
if [[ -f $G3CONF ]]; then
  [[ -n $(sed -n 's/^MYSQLIP=//p' "$G3CONF" | tr -d '"[:space:]') ]] && PROMODE=1
elif pgrep -x mariadbd >/dev/null 2>&1 || pgrep -x mysqld >/dev/null 2>&1; then
  PROMODE=1
fi
if [[ $PROMODE -eq 1 ]]; then
  fail "Giocoso 3 already appears to be running in Pro mode, so this script isn't needed: its plays are already in a MySQL/MariaDB database. Install Giocoso 4 and use its Database menu to copy them across straight away. The full procedure is described at:\n$MANUALURL"
fi

tput clear; print_header
tput cup 6 4; tput setaf $INFOTEXT; echo -e "Welcome to the Giocoso 3 migration helper. It prepares a Giocoso 3 system for upgrading to Giocoso 4. The full procedure is described at:\n$MANUALURL\n\n• It will install the MariaDB database server on this computer and create a giocoso3 database in it. Giocoso 3 can then be switched to Pro mode and its plays copied into that database, ready for Giocoso 4 to copy them into its own.\n\n• Do not run this script if Giocoso 3 is already running in Pro mode.\n\n• The installation messages are saved in $LOGFILE\n\n• If you are happy to proceed, tap 'y' when prompted; tapping anything else will cancel without touching your system at all." | fold -s -w 76 | sed '2,$s/^/    /'
echo ""; tput setaf $ALERT; read -s -n 1 -p "    Do you wish to proceed? (y/n): " response
if [[ "$response" != [Yy]* ]]; then exit_program 1; fi

check_sudo
if [[ $OSFAMILY == "MACOS" ]]; then choose_mac_pkgmanager; fi

# On a Homebrew Mac, MariaDB's files belong to the user and Homebrew makes the user a database administrator,
# so the database is set up without sudo
if [[ $OSFAMILY == "MACOS" && $pkgmanager == "homebrew" ]]; then SUDODB=""; else SUDODB="sudo"; fi

echo "Giocoso 3 migration helper, version $PROGVERSION, run on $(date '+%Y-%m-%d %H:%M:%S') ($OS, family $OSFAMILY)" >> "$LOGFILE"
tput clear; print_header

install_mariadb
get_network

# If giocoso3 is present, MariaDB has already been set up by an earlier run: skip straight to the test
if ! ${SUDODB-sudo} mariadb -e "use giocoso3" 2>/dev/null; then
  configure_mariadb
  create_db
fi

test_db
