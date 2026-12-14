#!/usr/bin/env bash
# verify-checksums.sh — 校验本仓库登记的产物哈希
# 用法：
#   ./scripts/verify-checksums.sh repo     校验 release/SHA256SUMS.txt（对本仓库 release/ 目录）
#   ./scripts/verify-checksums.sh local <发布集解压路径>   校验发布集 45 文件 MANIFEST（个人备份对账）
set -e
case "${1:-repo}" in
  repo)
    cd "$(dirname "$0")/../release"
    sha256sum -c SHA256SUMS.txt
    ;;
  local)
    [ -d "$2" ] || { echo "用法: $0 local <发布集解压路径>"; exit 1; }
    ( cd "$2" && sha256sum -c MANIFEST.sha256 )
    ;;
  *)
    echo "未知模式：$1（用 repo 或 local）"; exit 1 ;;
esac
