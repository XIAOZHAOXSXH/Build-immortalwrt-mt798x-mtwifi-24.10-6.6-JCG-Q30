# ImmortalWrt 24.10 (Linux 6.6) 定制固件 — JCG Q30 / Q30 Pro（512MB 内存版）

> **Powered By 小赵先生**

本仓库用于通过 **GitHub Actions** 自动编译适用于 **JCG Q30 / Q30 Pro（MT7981B，512MB 内存版）** 的 **ImmortalWrt 24.10（Linux 6.6 + MTK 闭源 MTWiFi + HWNAT/PPE + Vantage + PassWall）** 定制固件，并自动发布至 GitHub Releases。

---

## 一、默认连接信息

| 项目 | 默认值 |
| --- | --- |
| 默认后台管理地址 | `http://192.168.6.1` |
| 子网掩码 | `255.255.255.0` |
| 默认用户名 | `root` |
| 默认密码 | 空（首次登录后请及时修改） |
| 默认主题 | **Vantage**（保留 `Bootstrap` 保底回退） |
| 默认语言 / 时区 | 简体中文（`zh_cn`） / `Asia/Shanghai (CST-8)` |

---

## 二、上游源码与内置核心组件

- **上游源码**：[`padavanonly/immortalwrt-mt798x-mtwifi`](https://github.com/padavanonly/immortalwrt-mt798x-mtwifi)（分支：`openwrt-24.10-6.6`）
- **目标平台**：`mediatek/filogic` / `jcg_q30-pro`（`aarch64` / Cortex-A53，**512MB RAM 适配**）
- **512MB 内存专项优化**：
  - 编译期自动将设备树 `mt7981b-jcg-q30-pro.dts` 的 `memory` 节点从 `0x10000000`（256 MB）调整为 `0x20000000`（**512 MB**）
  - 关闭面向 256 MB 机型的 `CONFIG_MTK_MEMORY_SHRINK` / `CONFIG_MTK_MEMORY_SHRINK_AGGRESS`，释放完整 MT7981 无线 RX 缓冲环与 `15360` RX Token 及 WED/WARP 缓冲池
- **闭源无线与硬件加速**：
  - MTK 闭源无线驱动 `mt_wifi`（完整启用 `mt7981-ax3000.config` 所需的 `mt_wifi`、`conninfra`、`warp`、`mtwifi-cfg`、`luci-app-mtwifi-cfg`、`wifi-dats` 特性集）
  - MTK 硬件加速 `kmod-mediatek_hnat`（HWNAT/PPE + WED/WARP）与 `luci-app-turboacc-mtk`
  - **已严格禁用**主线 Flow Offloading（`kmod-nft-offload` / `kmod-ipt-offload`）及 Shortcut-FE，避免与 MTK HWNAT/PPE 冲突
- **主题与仪表盘**：
  - 默认启用 **Vantage** 主题（`luci-theme-vantage`）及配套仪表盘（`luci-app-vantage`），含简体中文语言包
  - 保留 `luci-theme-bootstrap` 作为保底回退主题
  - 在「状态 → 概览」、Vantage 仪表盘、登录页、页脚、`/etc/openwrt_release` 与 `/etc/banner` 中均展示 `Powered By 小赵先生`
- **PassWall（fw4 / nftables 透明代理）**：
  - 源码来自 [`Openwrt-Passwall/openwrt-passwall`](https://github.com/Openwrt-Passwall/openwrt-passwall) 与 [`Openwrt-Passwall/openwrt-passwall-packages`](https://github.com/Openwrt-Passwall/openwrt-passwall-packages)（`main` 分支）
  - 内置 `luci-app-passwall`、`luci-i18n-passwall-zh-cn`、`dnsmasq-full`（已替换普通 `dnsmasq`）
  - 内置 `kmod-nft-tproxy`、`kmod-nft-socket`、`xray-core`、`sing-box`、`chinadns-ng`、`geoview`、`v2ray-geoip`、`v2ray-geosite`
  - 编译期自动将 `feeds/packages/lang/golang` 升级至 Go 1.27（`sbwml/packages_lang_golang` `27.x`），确保最新 `xray-core` / `sing-box` 编译通过

---

## 三、JCG Q30 / Q30 Pro（512MB 版）分区与刷机注意事项

1. **硬件与闪存分区布局**（基于 `mt7981b-jcg-q30-pro.dts` + 512MB 内存补丁）：
   - 处理器：MediaTek MT7981B（双核 Cortex-A53）
   - 内存：**512 MB RAM**（DTS `memory`：`0x40000000` / `0x20000000`）
   - 闪存：128 MB SPI-NAND（启用 MediaTek NMBM 坏块管理）
   - 分区布局：
     - `bl2`：`0x000000 - 0x100000`（1 MiB，只读）
     - `u-boot-env`：`0x100000 - 0x180000`（512 KiB）
     - `Factory`：`0x180000 - 0x380000`（2 MiB，含无线校准与 MAC 地址，**刷机前务必完整备份！**）
     - `fip`：`0x380000 - 0x580000`（2 MiB，U-Boot / ATF）
     - `ubi`：`0x580000 - 0x7580000`（**112 MiB**，OpenWrt/ImmortalWrt 固件分区）
2. **刷机要求**：
   - 请确认路由器已刷入适配 **NMBM / 112M UBI** 且支持 **512MB DDR3 内存初始化** 的第三方 BL2 / U-Boot（`sysupgrade.bin` 不会覆盖 BL2/U-Boot；若底层 BL2 仍锁定 256MB，系统将仅识别 256MB）。
   - **切勿**将本 512MB 适配固件刷入 256MB 内存机型或未更换 U-Boot 的原厂分区 / 非 NMBM 主线 `ubootmod` 分区，否则可能导致无法启动或内存越界重启。
   - 若已处于兼容分区的 ImmortalWrt/OpenWrt，可直接通过 LuCI 系统升级刷入 `*-jcg_q30-pro-squashfs-sysupgrade.bin`（建议首次跨分支刷入时**取消勾选“保留配置”**）。
   - 刷机前请核对 Release 中附带的 `sha256sums.txt` 校验值，确保镜像完整无损。

---

## 四、触发 GitHub Actions 编译

1. 进入仓库页面点击顶部 **Actions** → 选择 **Build ImmortalWrt for JCG Q30 Pro**。
2. 点击 **Run workflow**，按需设置输入参数：
   - `publish_release`（默认 `true`）：编译完成后是否自动创建 GitHub Release 并上传固件与 `sha256sums.txt`。
   - `release_tag`（默认留空）：自定义 Release 标签名；留空时自动按 `JCG-Q30-Pro-512M-YYYYMMDD-HHMM` 生成。
   - `ssh_debug`（默认 `false`）：是否在 `make defconfig` 校验后开启 tmate SSH 调试会话。
3. 编译完成后，可在本次 Workflow 的 **Artifacts** 或仓库 **Releases** 页面下载固件文件与校验和。

---

## 五、目录结构

```text
.
├── .github/workflows/build.yml         # GitHub Actions 自动编译与发布工作流
├── configs/jcg_q30-pro.config          # JCG Q30 Pro 精简 seed 配置
├── files/etc/uci-defaults/
│   └── 99-custom-defaults              # 首次启动默认配置（IP/主题/语言/时区/HWNAT）
├── scripts/
│   ├── diy-part1.sh                    # feeds 更新前脚本（注入 PassWall feeds）
│   └── diy-part2.sh                    # feeds 安装后脚本（Go 1.27/Vantage/IP/定制声明补丁）
└── README.md
```
