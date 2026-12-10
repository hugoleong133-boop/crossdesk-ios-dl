#!/usr/bin/env bash
# Build Xuankong macOS Intel (x86_64) locally on an Intel Mac.
# Usage: bash build_xuankong_macos.sh [version]
set -euo pipefail

VERSION="${1:-1.7.9-1-20261209}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
cd "$ROOT"

echo "==> 检查工具"
for tool in xmake cmake ninja git; do
  command -v "$tool" >/dev/null || { echo "缺少 $tool，请先安装"; exit 1; }
done
xcode-select -p >/dev/null || { echo "缺少 Xcode Command Line Tools，请先运行 xcode-select --install"; exit 1; }

echo "==> 同步子模块"
git submodule update --init --recursive

echo "==> 配置 xmake (macOS x86_64)"
xmake repo -u
xmake f -v -p macosx -a x86_64 -m release \
  --CROSSDESK_VERSION="$VERSION" --CROSSDESK_PORTABLE=false -y

echo "==> 编译"
xmake b -vy crossdesk crossdesk_updater

echo "==> 打包 .app/.pkg/.dmg"
chmod +x apps/desktop/scripts/macos/*.sh
bash apps/desktop/scripts/macos/pkg_x64.sh "$VERSION"

echo "==> 完成，产物："
ls -lh ./*.pkg ./*.dmg 2>/dev/null || true
