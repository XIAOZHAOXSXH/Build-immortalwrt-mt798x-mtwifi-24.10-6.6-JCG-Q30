#!/usr/bin/env bash
# ==============================================================================
# diy-part1.sh — JCG Q30 Pro (MT7981B, ImmortalWrt 24.10 / Linux 6.6)
# Runs BEFORE `./scripts/feeds update -a` inside the OpenWrt/ImmortalWrt tree.
# ==============================================================================
set -euo pipefail

FEEDS_CONF="feeds.conf.default"

if [ ! -f "$FEEDS_CONF" ]; then
    echo "ERROR: $FEEDS_CONF not found in $(pwd)" >&2
    exit 1
fi

echo "==> Configuring PassWall feeds in $FEEDS_CONF"

# Remove any existing PassWall entries to keep the script idempotent
sed -i '/passwall_packages/d;/passwall_luci/d' "$FEEDS_CONF"

# Prepend PassWall feeds at the top (PassWall recommended order)
{
    echo 'src-git passwall_packages https://github.com/Openwrt-Passwall/openwrt-passwall-packages.git;main'
    echo 'src-git passwall_luci https://github.com/Openwrt-Passwall/openwrt-passwall.git;main'
    cat "$FEEDS_CONF"
} > "${FEEDS_CONF}.tmp"
mv "${FEEDS_CONF}.tmp" "$FEEDS_CONF"

# Fail-fast verification
grep -Fq 'src-git passwall_packages https://github.com/Openwrt-Passwall/openwrt-passwall-packages.git;main' "$FEEDS_CONF" \
    || { echo "ERROR: Failed to add passwall_packages feed" >&2; exit 1; }
grep -Fq 'src-git passwall_luci https://github.com/Openwrt-Passwall/openwrt-passwall.git;main' "$FEEDS_CONF" \
    || { echo "ERROR: Failed to add passwall_luci feed" >&2; exit 1; }

echo "==> Updated $FEEDS_CONF:"
cat "$FEEDS_CONF"
