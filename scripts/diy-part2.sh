#!/usr/bin/env bash
# ==============================================================================
# diy-part2.sh — JCG Q30 Pro (MT7981B, ImmortalWrt 24.10 / Linux 6.6)
# Runs AFTER `./scripts/feeds install -a` inside the OpenWrt/ImmortalWrt tree.
# Every file mutation is verified; any missed anchor aborts CI immediately.
# ==============================================================================
set -euo pipefail

BRAND_TEXT="Powered By 小赵先生"
DEVICE_TAG="JCG Q30 Pro (512MB) · ImmortalWrt 24.10 (MT7981B MTWiFi + HWNAT)"

require_file() {
    local path="$1"
    if [ ! -f "$path" ]; then
        echo "ERROR: Required file not found: $path" >&2
        exit 1
    fi
}

# ------------------------------------------------------------------------------
# MTWiFi WPA3/SAE: upstream sec_cmm.h includes SAE definitions only for the
# supplicant, but its by-value fields are enabled for DOT11_SAE_SUPPORT too.
# Keep WPA3 enabled and align the include guard with the fields below.
# Verified against padavanonly openwrt-24.10-6.6 commit c377f2a.
# ------------------------------------------------------------------------------
echo "==> Fixing MTWiFi WPA3/SAE header include guard"
SAE_HEADER="package/mtk/drivers/mt_wifi/src/mt_wifi/embedded/include/security/sec_cmm.h"
require_file "$SAE_HEADER"

python3 - "$SAE_HEADER" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
content = path.read_bytes()
old = b'#ifdef SUPP_SAE_SUPPORT\n#include "security/sae_cmm.h"\n#endif'
new = b'#if defined(DOT11_SAE_SUPPORT) || defined(SUPP_SAE_SUPPORT)\n#include "security/sae_cmm.h"\n#endif'
if content.count(new) == 1 and old not in content:
    print(f"OK: SAE include guard already fixed in {path}")
elif content.count(old) == 1 and new not in content:
    path.write_bytes(content.replace(old, new, 1))
    if path.read_bytes().count(new) != 1:
        sys.exit(f"ERROR: Failed to verify SAE include guard in {path}")
    print(f"OK: Patched and verified SAE include guard in {path}")
else:
    sys.exit(f"ERROR: Unexpected SAE include guard in {path}; inspect upstream changes")
PY

# ------------------------------------------------------------------------------
# 1. Default LAN IP -> 192.168.6.1 (in package/base-files/files/bin/config_generate)
# ------------------------------------------------------------------------------
echo "==> [1/7] Ensuring default LAN IP is 192.168.6.1 in config_generate"
CFG_GEN="package/base-files/files/bin/config_generate"
require_file "$CFG_GEN"

if grep -Fq '192.168.1.1' "$CFG_GEN"; then
    sed -i 's/192\.168\.1\.1/192.168.6.1/g' "$CFG_GEN"
fi

python3 - "$CFG_GEN" <<'PY'
import re, sys

path = sys.argv[1]
with open(path, "r", encoding="utf-8") as f:
    content = f.read()

# Normalize any non-board-specific default lan IP inside `lan)` block to 192.168.6.1
if 'ipad=${ipaddr:-"192.168.6.1"}' not in content:
    updated, n = re.subn(
        r'ipad=\$\{ipaddr:-"192\.168\.[0-9]+\.1"\}',
        'ipad=${ipaddr:-"192.168.6.1"}',
        content,
        count=1,
    )
    if n == 0:
        sys.exit(f"ERROR: Could not locate default LAN IP assignment in {path}")
    content = updated
    with open(path, "w", encoding="utf-8") as f:
        f.write(content)

if 'ipad=${ipaddr:-"192.168.6.1"}' not in content:
    sys.exit(f"ERROR: Verified default LAN IP 192.168.6.1 missing in {path}")
if "192.168.1.1" in content:
    sys.exit(f"ERROR: Stale 192.168.1.1 still present in {path}")
print(f"OK: Verified 192.168.6.1 in {path}")
PY

# ------------------------------------------------------------------------------
# 2. Adapt JCG Q30 Pro DTS memory node to 512MB RAM (0x20000000)
# ------------------------------------------------------------------------------
echo "==> [2/7] Patching mt7981b-jcg-q30-pro.dts memory node for 512MB RAM"
Q30_DTS="target/linux/mediatek/dts/mt7981b-jcg-q30-pro.dts"
require_file "$Q30_DTS"

python3 - "$Q30_DTS" <<'PY'
import sys

path = sys.argv[1]
with open(path, "r", encoding="utf-8") as f:
    content = f.read()

old = "reg = <0 0x40000000 0 0x10000000>;"
new = "reg = <0 0x40000000 0 0x20000000>;"
if new not in content:
    if old not in content:
        sys.exit(f"ERROR: Expected 256MB memory anchor {old!r} not found in {path}")
    content = content.replace(old, new, 1)
    with open(path, "w", encoding="utf-8") as f:
        f.write(content)

assert new in content and old not in content
print(f"OK: Updated memory size to 512MB (0x20000000) in {path}")
PY

# ------------------------------------------------------------------------------
# 3. Prevent default-settings from reverting luci.main.lang back to auto
# ------------------------------------------------------------------------------
echo "==> [3/7] Aligning default-settings language default to zh_cn"
DEF_SET="package/emortal/default-settings/files/99-default-settings"
require_file "$DEF_SET"

python3 - "$DEF_SET" <<'PY'
import sys

path = sys.argv[1]
with open(path, "r", encoding="utf-8") as f:
    content = f.read()

old = 'set luci.main.lang="auto"'
new = 'set luci.main.lang="zh_cn"'
if new not in content:
    if old not in content:
        sys.exit(f"ERROR: Expected anchor {old!r} not found in {path}")
    content = content.replace(old, new, 1)
    with open(path, "w", encoding="utf-8") as f:
        f.write(content)

assert new in content
print(f"OK: Updated language default in {path}")
PY

# ------------------------------------------------------------------------------
# 4. Upgrade feeds/packages/lang/golang to 27.x (Go 1.27 for Xray-core / sing-box)
# ------------------------------------------------------------------------------
echo "==> [4/7] Upgrading feeds/packages/lang/golang to sbwml/packages_lang_golang (27.x)"
rm -rf feeds/packages/lang/golang
git clone --depth=1 --single-branch -b 27.x \
    https://github.com/sbwml/packages_lang_golang.git \
    feeds/packages/lang/golang

GOLANG_MK="feeds/packages/lang/golang/golang/Makefile"
require_file "$GOLANG_MK"
grep -Fq 'GO_VERSION_MAJOR_MINOR:=1.27' "$GOLANG_MK" \
    || { echo "ERROR: Expected Go 1.27 in $GOLANG_MK" >&2; exit 1; }

# Refresh local feed index & reinstall golang symlink without hitting network
rm -rf tmp
./scripts/feeds update -i
./scripts/feeds install -p packages -f golang

# ------------------------------------------------------------------------------
# 5. Pull Vantage theme (luci-theme-vantage) & companion dashboard (luci-app-vantage)
# ------------------------------------------------------------------------------
echo "==> [5/7] Fetching anothaDev/luci-theme-vantage (theme + dashboard)"
rm -rf package/vantage feeds/luci/themes/luci-theme-vantage
VANTAGE_TMP="$(mktemp -d)"
trap 'rm -rf "$VANTAGE_TMP"' EXIT

git clone --depth=1 https://github.com/anothaDev/luci-theme-vantage.git "$VANTAGE_TMP/vantage"
mkdir -p package/vantage
cp -a "$VANTAGE_TMP/vantage/luci-theme-vantage" package/vantage/
cp -a "$VANTAGE_TMP/vantage/luci-app-vantage" package/vantage/
rm -rf "$VANTAGE_TMP"
trap - EXIT

require_file "package/vantage/luci-theme-vantage/Makefile"
require_file "package/vantage/luci-app-vantage/Makefile"
grep -Fq 'PKG_NAME:=luci-theme-vantage' package/vantage/luci-theme-vantage/Makefile \
    || { echo "ERROR: Invalid luci-theme-vantage Makefile" >&2; exit 1; }
grep -Fq 'PKG_NAME:=luci-app-vantage' package/vantage/luci-app-vantage/Makefile \
    || { echo "ERROR: Invalid luci-app-vantage Makefile" >&2; exit 1; }

# ------------------------------------------------------------------------------
# 6. System identity: /etc/openwrt_release & /etc/banner
# ------------------------------------------------------------------------------
echo "==> [6/7] Patching /etc/openwrt_release and /etc/banner with branding"
OPENWRT_REL="package/base-files/files/etc/openwrt_release"
BANNER_FILE="package/base-files/files/etc/banner"
require_file "$OPENWRT_REL"
require_file "$BANNER_FILE"

python3 - "$OPENWRT_REL" "$BANNER_FILE" "$BRAND_TEXT" <<'PY'
import sys

rel_path, banner_path, brand = sys.argv[1:4]

with open(rel_path, "r", encoding="utf-8") as f:
    rel = f.read()

old_rel = "DISTRIB_DESCRIPTION='%D %V %C'"
new_rel = f"DISTRIB_DESCRIPTION='%D %V %C | {brand}'"
if brand not in rel:
    if old_rel not in rel:
        sys.exit(f"ERROR: Expected anchor {old_rel!r} not found in {rel_path}")
    rel = rel.replace(old_rel, new_rel, 1)
    with open(rel_path, "w", encoding="utf-8") as f:
        f.write(rel)
assert brand in rel
print(f"OK: Patched {rel_path}")

with open(banner_path, "r", encoding="utf-8") as f:
    banner = f.read()

anchor_banner = " %D %V, %C\n"
add_banner = f" %D %V, %C\n {brand} | JCG Q30 Pro 512MB (MT7981B MTWiFi)\n"
if brand not in banner:
    if anchor_banner not in banner:
        sys.exit(f"ERROR: Expected anchor {anchor_banner!r} not found in {banner_path}")
    banner = banner.replace(anchor_banner, add_banner, 1)
    with open(banner_path, "w", encoding="utf-8") as f:
        f.write(banner)
assert brand in banner
print(f"OK: Patched {banner_path}")
PY

# ------------------------------------------------------------------------------
# 7. LuCI UI Branding: Status -> Overview (10_system.js) & Vantage theme/dashboard
# ------------------------------------------------------------------------------
echo "==> [7/7] Patching Status -> Overview and Vantage theme/dashboard UI"
SYS_JS="feeds/luci/modules/luci-mod-status/htdocs/luci-static/resources/view/status/include/10_system.js"
VANTAGE_FOOTER="package/vantage/luci-theme-vantage/ucode/template/themes/vantage/footer.ut"
VANTAGE_LOGIN="package/vantage/luci-theme-vantage/ucode/template/themes/vantage/sysauth.ut"
VANTAGE_DASH="package/vantage/luci-app-vantage/htdocs/luci-static/resources/view/vantage/overview.js"

require_file "$SYS_JS"
require_file "$VANTAGE_FOOTER"
require_file "$VANTAGE_LOGIN"
require_file "$VANTAGE_DASH"

python3 - "$SYS_JS" "$VANTAGE_FOOTER" "$VANTAGE_LOGIN" "$VANTAGE_DASH" "$BRAND_TEXT" "$DEVICE_TAG" <<'PY'
import sys

sys_js_path, footer_path, login_path, dash_path, brand, device_tag = sys.argv[1:7]

# --- 6a. Status -> Overview (10_system.js): safe E() DOM banner + first table row ---
with open(sys_js_path, "r", encoding="utf-8") as f:
    js = f.read()

table_anchor = "\t\tvar table = E('table', { 'class': 'table' });"
return_anchor = "\t\treturn table;"

if brand not in js:
    if table_anchor not in js:
        sys.exit(f"ERROR: Could not find table anchor in {sys_js_path}")
    if return_anchor not in js:
        sys.exit(f"ERROR: Could not find return anchor in {sys_js_path}")

    row_inject = (
        "\t\tfields.unshift('定制固件 / Builder', '" + brand + "');\n\n"
        + table_anchor
    )
    js = js.replace(table_anchor, row_inject, 1)

    banner_return = (
        "\t\tvar brandBanner = E('div', {\n"
        "\t\t\t'class': 'cbi-section-node',\n"
        "\t\t\t'style': 'margin-bottom: 12px; padding: 10px 14px; border-radius: 8px; "
        "border: 1px solid var(--border, rgba(128,128,128,0.32)); "
        "border-left: 4px solid var(--accent, #2563eb); "
        "background: var(--surface-2, rgba(37,99,235,0.08)); "
        "color: var(--text-1, inherit); "
        "display: flex; align-items: center; justify-content: space-between; "
        "flex-wrap: wrap; gap: 8px;'\n"
        "\t\t}, [\n"
        "\t\t\tE('strong', {\n"
        "\t\t\t\t'style': 'font-size: 14px; letter-spacing: 0.03em; color: var(--accent, inherit);'\n"
        "\t\t\t}, [ '" + brand + "' ]),\n"
        "\t\t\tE('span', {\n"
        "\t\t\t\t'style': 'font-size: 12px; opacity: 0.85;'\n"
        "\t\t\t}, [ '" + device_tag + "' ])\n"
        "\t\t]);\n\n"
        "\t\treturn E('div', {}, [ brandBanner, table ]);"
    )
    js = js.replace(return_anchor, banner_return, 1)

    with open(sys_js_path, "w", encoding="utf-8") as f:
        f.write(js)

assert "定制固件 / Builder" in js and brand in js and "brandBanner" in js
print(f"OK: Patched {sys_js_path}")

# --- 6b. Vantage footer.ut ---
with open(footer_path, "r", encoding="utf-8") as f:
    footer = f.read()

footer_anchor = (
    "\t\t\t<span>{{ entityencode(luci_name ? luci_name[0] : 'LuCI', true) }}"
    "{{ luci_ver ? ' ' + entityencode(luci_ver[0], true) : '' }}</span>"
)
if brand not in footer:
    if footer_anchor not in footer:
        sys.exit(f"ERROR: Expected footer anchor not found in {footer_path}")
    footer_inject = (
        footer_anchor
        + "\n\t\t\t<span class=\"vt-foot-sep\" aria-hidden=\"true\">·</span>\n"
        + f"\t\t\t<span style=\"font-weight:600;color:var(--accent,inherit)\">{brand}</span>"
    )
    footer = footer.replace(footer_anchor, footer_inject, 1)
    with open(footer_path, "w", encoding="utf-8") as f:
        f.write(footer)

assert brand in footer
print(f"OK: Patched {footer_path}")

# --- 6c. Vantage login page sysauth.ut ---
with open(login_path, "r", encoding="utf-8") as f:
    login = f.read()

login_anchor = "\t\t\t<h1 class=\"vt-login-title\">{{ entityencode(host ?? _('Authorization Required'), true) }}</h1>"
if brand not in login:
    if login_anchor not in login:
        sys.exit(f"ERROR: Expected login anchor not found in {login_path}")
    login_inject = (
        login_anchor
        + f"\n\t\t\t<div style=\"margin-top:4px;font-size:12px;font-weight:600;letter-spacing:.04em;color:var(--accent,var(--text-2,inherit))\">{brand}</div>"
    )
    login = login.replace(login_anchor, login_inject, 1)
    with open(login_path, "w", encoding="utf-8") as f:
        f.write(login)

assert brand in login
print(f"OK: Patched {login_path}")

# --- 6d. Vantage Dashboard overview.js (safe E() DOM banner) ---
with open(dash_path, "r", encoding="utf-8") as f:
    dash = f.read()

dash_anchor = "\t\t\tE('div', { 'class': 'vt-body' }, [\n\t\t\t\tthis.buildNews(),"
if brand not in dash:
    if dash_anchor not in dash:
        sys.exit(f"ERROR: Expected dashboard anchor not found in {dash_path}")
    dash_inject = (
        "\t\t\tE('div', { 'class': 'vt-body' }, [\n"
        "\t\t\t\tE('div', {\n"
        "\t\t\t\t\t'style': 'margin-bottom: 12px; padding: 9px 14px; border-radius: 10px; "
        "border: 1px solid var(--border, rgba(128,128,128,0.28)); "
        "border-left: 4px solid var(--accent, #2563eb); "
        "background: var(--surface-1, rgba(37,99,235,0.08)); "
        "color: var(--text-1, inherit); "
        "display: flex; align-items: center; justify-content: space-between; "
        "flex-wrap: wrap; gap: 8px;'\n"
        "\t\t\t\t}, [\n"
        "\t\t\t\t\tE('strong', { 'style': 'font-size: 13px; letter-spacing: 0.03em; color: var(--accent, inherit);' }, [ '" + brand + "' ]),\n"
        "\t\t\t\t\tE('span', { 'style': 'font-size: 12px; color: var(--text-2, inherit); opacity: 0.85;' }, [ '" + device_tag + "' ])\n"
        "\t\t\t\t]),\n"
        "\t\t\t\tthis.buildNews(),"
    )
    dash = dash.replace(dash_anchor, dash_inject, 1)
    with open(dash_path, "w", encoding="utf-8") as f:
        f.write(dash)

assert brand in dash
print(f"OK: Patched {dash_path}")
PY

# Optional JS syntax sanity check if Node.js is available on runner
if command -v node >/dev/null 2>&1; then
    node --check "$SYS_JS"
    node --check "$VANTAGE_DASH"
    echo "OK: Node.js syntax check passed for 10_system.js and overview.js"
fi

echo "==> diy-part2.sh completed successfully!"
