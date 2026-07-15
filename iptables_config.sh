#!/bin/bash
#
# Configures iptables so this host only accepts HTTP (port 80) from
# lb-01, while keeping SSH open from anywhere. Run identically on
# both web-01 and web-02 — the rule is the same on both: trust lb-01,
# no one else.
#
# Safe to re-run: it flushes old rules before rebuilding, and never
# sets the DROP policy until every ACCEPT rule it needs is already
# in place — so it can't cut off the SSH session running it.
#
# Usage: sudo ./configure-firewall.sh

set -euo pipefail

if [[ $EUID -ne 0 ]]; then
  echo "This needs root. Run it with sudo." >&2
  exit 1
fi

LB_IP="172.25.0.10"   # lb-01's address on the lablan network

echo "Configuring firewall — only ${LB_IP} (lb-01) will reach port 80..."

# 1. Force the policy open FIRST. If an earlier run already left this
#    host on a DROP policy, flushing the rules below while DROP is
#    still active would cut this very SSH session immediately.
iptables -P INPUT ACCEPT

# 2. Clear old INPUT rules so re-running this script doesn't stack
#    duplicate entries on top of the last run's.
iptables -F INPUT

# 3. Rebuild only the rules we want, in order.
iptables -A INPUT -i lo -j ACCEPT
iptables -A INPUT -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
iptables -A INPUT -p tcp --dport 22 -j ACCEPT
iptables -A INPUT -p tcp --dport 80 -s "${LB_IP}" -j ACCEPT

# 4. Only now — with SSH and the lb-01 rule already staged — close
#    the door on everything else.
iptables -P INPUT DROP

echo "Rules applied. Persisting so they survive a container restart..."

# 5. Without this, the rules above only live in the running kernel's
#    memory and vanish the next time the container restarts.
#    DEBIAN_FRONTEND + debconf-set-selections avoids the install
#    hanging on an interactive "save current rules?" prompt.
export DEBIAN_FRONTEND=noninteractive
echo iptables-persistent iptables-persistent/autosave_v4 boolean true | debconf-set-selections
echo iptables-persistent iptables-persistent/autosave_v6 boolean true | debconf-set-selections
apt-get update -qq
apt-get install -y iptables-persistent >/dev/null
netfilter-persistent save

echo "Done. Current INPUT chain:"
iptables -L INPUT -n -v --line-numbers
