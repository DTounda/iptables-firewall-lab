#!/bin/bash
#
# Configures iptables on lb-01: SSH open to everyone, HTTPS (443)
# open to everyone. This is the one host in the lab that terminates
# SSL, so it's the only one that needs 443 exposed at all — web-01
# and web-02 stay closed to it, they only ever talk HTTP to lb-01.
#
# Safe to re-run: flushes old rules before rebuilding, and never
# sets the DROP policy until every ACCEPT rule it needs is staged.
#
# Usage: sudo ./iptables_config_lb.sh

set -euo pipefail

if [[ $EUID -ne 0 ]]; then
  echo "This needs root. Run it with sudo." >&2
  exit 1
fi

if ! command -v iptables >/dev/null 2>&1; then
  echo "iptables not found — installing it first..."
  apt-get update -qq
  apt-get install -y iptables >/dev/null
fi

echo "Configuring firewall on lb-01 — SSH and HTTPS open, everything else closed..."

# 1. Force the policy open FIRST — same reasoning as the web-01/web-02
#    script: never let a flush happen while DROP is already active.
iptables -P INPUT ACCEPT
iptables -F INPUT

# 2. Rebuild only what's needed.
iptables -A INPUT -i lo -j ACCEPT
iptables -A INPUT -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
iptables -A INPUT -p tcp --dport 22 -j ACCEPT
iptables -A INPUT -p tcp --dport 443 -j ACCEPT

# 3. Only now close the door on everything else.
iptables -P INPUT DROP

echo "Rules applied. Persisting so they survive a container restart..."

export DEBIAN_FRONTEND=noninteractive
echo iptables-persistent iptables-persistent/autosave_v4 boolean true | debconf-set-selections
echo iptables-persistent iptables-persistent/autosave_v6 boolean true | debconf-set-selections
apt-get update -qq
apt-get install -y iptables-persistent >/dev/null
netfilter-persistent save

echo "Done. Current INPUT chain:"
iptables -L INPUT -n -v --line-numbers
