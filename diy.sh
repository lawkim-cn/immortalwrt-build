#!/bin/bash
# diy.sh — immortalwrt 云编译/本地定制脚本
set -euo pipefail

REPO_DIR="${REPO_DIR:-$(cd "$(dirname "$0")" && pwd)}"
IWRT_DIR="$(pwd)"
PREPARE_ONLY=0
[ "${1:-}" = "--prepare" ] && PREPARE_ONLY=1

echo "==> REPO_DIR=$REPO_DIR"
echo "==> IWRT_DIR=$IWRT_DIR"

# 1) 追加 kenzok8/small-package feed
grep -q 'kenzok8/small-package' "$IWRT_DIR/feeds.conf.default" || \
  echo 'src-git smpackage https://github.com/kenzok8/small-package' >> "$IWRT_DIR/feeds.conf.default"

# 2) 克隆自定义包（放在 feeds install 之前，使本地包优先于 feed 同名包）
clone() { [ -d "$2" ] || git clone --depth=1 "$1" "$2"; }
# daeuniverse 固定到与预编译 honk/dae 核心匹配的提交；升级核心时同步更新这里。
if [ ! -d package/daeuniverse ]; then
  git init -q package/daeuniverse
  git -C package/daeuniverse remote add origin https://github.com/QiuSimons/luci-app-daeuniverse.git
  git -C package/daeuniverse fetch --depth=1 origin 8a54d12685a9fca0e133ccb2d85075bca9c5c543
  git -C package/daeuniverse checkout -q FETCH_HEAD
fi
# 兼容补丁：新版 luci-app-daeuniverse 的 Makefile（Package config 定义/DAEU_WITH_* 依赖）与 v25.12.0 的 luci.mk 不兼容，去掉它们
python3 - <<'PYEOF'
import re
p='package/daeuniverse/luci-app-daeuniverse/Makefile'
s=open(p).read()
s=re.sub(r'define Package/luci-app-daeuniverse/config.*?\nendef\n\n', '', s, flags=re.S)
s=s.replace(' \\\n\t+DAEU_WITH_HONK:honk \\\n\t+DAEU_WITH_DAE:dae','')
s=re.sub(r'PKG_CONFIG_DEPENDS:=.*\n','',s)
open(p,'w').write(s)
PYEOF
# dae 核心改用随固件内置的 geodata（MetaCubeX geosite + QiuSimons geoip），
# 避免 feeds 的 v2ray-geoip/v2ray-geosite 缺少 telegram/gfw 分类导致 dae 校验失败。
sed -i 's#/usr/share/v2ray#/usr/share/daeuniverse#g' \
  package/daeuniverse/luci-app-daeuniverse/root/etc/init.d/daeuniverse \
  package/daeuniverse/luci-app-daeuniverse/root/usr/share/ucode/daeuniverse_runtime.uc
clone https://github.com/nikkinikki-org/OpenWrt-nikki.git    package/nikki
clone https://github.com/wkccd/quickfile.git                 package/quickfile
# openwrt-daede 固定到已验证的 df6a949 (2026.07.08)（最新版 2026.11.05 在 CI 上构建失败）
if [ ! -d package/openwrt-daede ]; then
  git clone https://github.com/kenzok8/openwrt-daede.git package/openwrt-daede
  git -C package/openwrt-daede checkout df6a949
fi
# openwrt-daede 的 dae 与 daeuniverse 的 dae 包名冲突，移除之（保留 daed 与 luci-app-daede）
rm -rf package/openwrt-daede/dae
clone https://github.com/gdy666/luci-app-lucky.git           package/luci-app-lucky
clone https://github.com/sirpdboy/luci-app-adguardhome.git   package/luci-app-adguardhome

# 3) 更新并安装 feeds
./scripts/feeds update -a
./scripts/feeds install -a

# 4) 移除 feeds/luci 自带的 adguardhome
rm -rf feeds/luci/applications/luci-app-adguardhome

# 5) 覆盖 feeds 里的 UI 定制文件
cp -a "$REPO_DIR/custom/luci/."      feeds/luci/
cp -a "$REPO_DIR/custom/smpackage/." feeds/smpackage/

# 6) 覆盖自定义包内的菜单更名文件
cp "$REPO_DIR/custom/daede/luci-app-daede/root/usr/share/luci/menu.d/luci-app-daede.json" \
   package/openwrt-daede/luci-app-daede/root/usr/share/luci/menu.d/luci-app-daede.json
# 注入 daeuniverse 两个预编译核心（--if-needed 会直接复用，跳过 Rust/Go 现场编译）
mkdir -p package/daeuniverse/honk/files package/daeuniverse/dae/files
cp -f "$REPO_DIR/custom/honk/files/honk-core.bin"        package/daeuniverse/honk/files/honk-core.bin
cp -f "$REPO_DIR/custom/honk/files/honk-core.bin.stamp"  package/daeuniverse/honk/files/honk-core.bin.stamp
cp -f "$REPO_DIR/custom/daeuniverse/files/dae.bin"       package/daeuniverse/dae/files/dae.bin
cp -f "$REPO_DIR/custom/daeuniverse/files/dae.bin.stamp" package/daeuniverse/dae/files/dae.bin.stamp

# 7) 默认 LAN IP 192.168.1.2
sed -i 's/"192\.168\.1\.1"/"192.168.1.2"/' \
  package/base-files/files/bin/config_generate

# 8) 复制 .config 与 files/ 覆盖
cp "$REPO_DIR/configs/x86-64.config" .config
rm -rf files
cp -a "$REPO_DIR/files" files
# 注入 dae 核心使用的地理数据（与 honk config.dae 的 assets 来源一致）
mkdir -p files/usr/share/daeuniverse
cp -f "$REPO_DIR/custom/daeuniverse/assets/geoip.dat"  files/usr/share/daeuniverse/geoip.dat
cp -f "$REPO_DIR/custom/daeuniverse/assets/geosite.dat" files/usr/share/daeuniverse/geosite.dat

# 9) 编译
make defconfig
if [ "$PREPARE_ONLY" = 1 ]; then
  echo "==> 准备完成（--prepare），跳过编译"
  exit 0
fi
# 预置 daed/dae 源码（2026.07.08 已从 GitHub releases 下架）
mkdir -p dl
cp -f "$REPO_DIR/custom/daede/dl/"*.tar.gz dl/
ls -la dl/*.tar.gz 2>/dev/null | grep -E 'daed-src|dae-src' || echo "WARNING: daed/dae tarball 未就绪"
make download -j8
if ! make -j"$(nproc)"; then
  set +e
  echo "================= BUILD FAILED ================="
  echo "--- 磁盘 ---"
  df -h /
  echo "--- target/linux install 详细错误 ---"
  make target/linux/install V=s 2>&1 | tail -200
  exit 1
fi
