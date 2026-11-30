#!/usr/bin/env bash
# xiaohongshu-agent-skill 一键安装脚本（macOS / Linux）
#
# 默认：下载预编译的 xhs（无需安装 Go）到 ~/.local/bin，并把 12 个 skill 装到 ~/.claude/skills/。
# 如果还没有对应版本的预编译包，且本机装了 Go 1.22+，会自动退回源码编译。
#
# 用法：
#   curl -fsSL https://raw.githubusercontent.com/venciallee/xiaohongshu-agent-skill/main/install.sh | bash
#   ./install.sh                     # 安装 xhs + Claude Code skills
#   ./install.sh --codex             # 安装 xhs + Codex skills
#   ./install.sh --all               # 安装 xhs + Claude Code & Codex skills
#   ./install.sh --bin-only          # 只装 xhs 二进制（适合 /plugin 装完后补工具）
#   ./install.sh --from-source       # 强制用本机 Go 从源码编译
#   ./install.sh --version v1.2.0    # 指定发布版本
#   ./install.sh --bin-dir DIR       # 指定 xhs 安装目录（默认 ~/.local/bin）

set -euo pipefail

REPO="${XHS_REPO:-venciallee/xiaohongshu-agent-skill}"
BIN_DIR="${XHS_BIN_DIR:-$HOME/.local/bin}"
INSTALL_CLAUDE=1
INSTALL_CODEX=0
BIN_ONLY=0
FROM_SOURCE=0
VERSION=""

usage() {
  cat <<'EOF'
xiaohongshu-agent-skill 安装脚本

选项：
  --claude          安装 skill 到 ~/.claude/skills/（默认）
  --codex           安装 skill 到 ~/.codex/skills/（不装到 Claude，除非同时传 --claude）
  --all             同时安装 skill 到 ~/.claude/skills/ 和 ~/.codex/skills/
  --bin-only        只安装 xhs 工具，不复制 skill（适合 /plugin 安装后补二进制）
  --from-source     使用本机 Go 从源码编译 xhs（跳过预编译下载）
  --version TAG     指定 Release 标签（如 v1.2.0），默认拉取 latest
  --bin-dir DIR     指定 xhs 安装目录（默认 ~/.local/bin）
  -h, --help        显示帮助
EOF
}

EXPLICIT_TARGET=0
while [ $# -gt 0 ]; do
  case "$1" in
    --claude)
      if [ "$EXPLICIT_TARGET" -eq 0 ]; then INSTALL_CLAUDE=0; INSTALL_CODEX=0; EXPLICIT_TARGET=1; fi
      INSTALL_CLAUDE=1
      ;;
    --codex)
      if [ "$EXPLICIT_TARGET" -eq 0 ]; then INSTALL_CLAUDE=0; INSTALL_CODEX=0; EXPLICIT_TARGET=1; fi
      INSTALL_CODEX=1
      ;;
    --all)
      INSTALL_CLAUDE=1
      INSTALL_CODEX=1
      EXPLICIT_TARGET=1
      ;;
    --bin-only)
      BIN_ONLY=1
      INSTALL_CLAUDE=0
      INSTALL_CODEX=0
      ;;
    --from-source)
      FROM_SOURCE=1
      ;;
    --version)
      shift
      [ $# -gt 0 ] || { echo "错误：--version 需要参数" >&2; exit 2; }
      VERSION="$1"
      ;;
    --bin-dir)
      shift
      [ $# -gt 0 ] || { echo "错误：--bin-dir 需要参数" >&2; exit 2; }
      BIN_DIR="$1"
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "未知参数：$1" >&2
      usage >&2
      exit 2
      ;;
  esac
  shift
done

info() { printf '==> %s\n' "$*"; }
warn() { printf '警告：%s\n' "$*" >&2; }
die()  { printf '错误：%s\n' "$*" >&2; exit 1; }

detect_platform() {
  local uos uarch
  uos="$(uname -s)"
  uarch="$(uname -m)"
  case "$uos" in
    Darwin) OS="darwin" ;;
    Linux)  OS="linux" ;;
    *)      die "暂不支持该系统：$uos（Windows 请使用 install.ps1）" ;;
  esac
  case "$uarch" in
    x86_64|amd64)  ARCH="amd64" ;;
    arm64|aarch64) ARCH="arm64" ;;
    *)             die "暂不支持该架构：$uarch" ;;
  esac
}

download() {
  local url="$1" out="$2"
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL "$url" -o "$out"
  elif command -v wget >/dev/null 2>&1; then
    wget -qO "$out" "$url"
  else
    die "需要 curl 或 wget 才能下载文件"
  fi
}

fetch_text() {
  local url="$1"
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL "$url"
  elif command -v wget >/dev/null 2>&1; then
    wget -qO- "$url"
  else
    return 1
  fi
}

verify_sha256() {
  local file="$1" checksums="$2" name expected actual
  name="$(basename "$file")"
  expected="$(awk -v f="$name" '$2 == f || $2 == ("*" f) { print $1; exit }' "$checksums")"
  [ -n "$expected" ] || return 0
  if command -v sha256sum >/dev/null 2>&1; then
    actual="$(sha256sum "$file" | awk '{print $1}')"
  elif command -v shasum >/dev/null 2>&1; then
    actual="$(shasum -a 256 "$file" | awk '{print $1}')"
  else
    warn "未找到 sha256sum / shasum，跳过校验"
    return 0
  fi
  if [ "$actual" != "$expected" ]; then
    die "校验失败：$name 预期 $expected，实际 $actual"
  fi
}

TMP_DIR="$(mktemp -d)"
cleanup() { rm -rf "$TMP_DIR"; }
trap cleanup EXIT

# 判断是否就在本地仓库目录里运行
LOCAL_REPO=""
if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "${BASH_SOURCE[0]}" ]; then
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  if [ -d "$SCRIPT_DIR/skills" ] && [ -f "$SCRIPT_DIR/tool/go.mod" ]; then
    LOCAL_REPO="$SCRIPT_DIR"
  fi
fi

SOURCE_DIR="$LOCAL_REPO"
ensure_source_dir() {
  if [ -n "$SOURCE_DIR" ] && [ -d "$SOURCE_DIR/skills" ]; then
    return 0
  fi
  local ref="main"
  [ -n "$VERSION" ] && ref="$VERSION"
  local url
  if [ -n "$VERSION" ]; then
    url="https://github.com/${REPO}/archive/refs/tags/${VERSION}.tar.gz"
  else
    url="https://github.com/${REPO}/archive/refs/heads/${ref}.tar.gz"
  fi
  info "下载仓库源码包（${ref}）..."
  download "$url" "$TMP_DIR/repo.tar.gz"
  mkdir -p "$TMP_DIR/repo"
  tar -xzf "$TMP_DIR/repo.tar.gz" -C "$TMP_DIR/repo" --strip-components=1
  SOURCE_DIR="$TMP_DIR/repo"
}

resolve_latest_tag() {
  local loc tag json
  if command -v curl >/dev/null 2>&1; then
    loc="$(curl -fsSI "https://github.com/${REPO}/releases/latest" 2>/dev/null | tr -d '\r' | sed -n 's/^[Ll]ocation:[[:space:]]*//p' | tail -n 1)"
    tag="${loc##*/}"
    case "$tag" in
      v*|[0-9]*) printf '%s' "$tag"; return 0 ;;
    esac
  fi
  json="$(fetch_text "https://api.github.com/repos/${REPO}/releases/latest" 2>/dev/null || true)"
  tag="$(printf '%s\n' "$json" | sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)"
  printf '%s' "$tag"
}

install_binary_prebuilt() {
  local tag="$VERSION"
  if [ -z "$tag" ]; then
    tag="$(resolve_latest_tag)"
  fi
  [ -n "$tag" ] || return 1

  local ver="${tag#v}"
  local archive="xhs_${ver}_${OS}_${ARCH}.tar.gz"
  local base_url="https://github.com/${REPO}/releases/download/${tag}"

  info "下载预编译 xhs ${tag}（${OS}/${ARCH}）..."
  download "${base_url}/${archive}" "${TMP_DIR}/${archive}" || return 1
  if download "${base_url}/checksums.txt" "${TMP_DIR}/checksums.txt" 2>/dev/null; then
    verify_sha256 "${TMP_DIR}/${archive}" "${TMP_DIR}/checksums.txt"
  fi

  mkdir -p "${TMP_DIR}/bin" "$BIN_DIR"
  tar -xzf "${TMP_DIR}/${archive}" -C "${TMP_DIR}/bin"
  [ -f "${TMP_DIR}/bin/xhs" ] || return 1
  install -m 0755 "${TMP_DIR}/bin/xhs" "${BIN_DIR}/xhs"
  return 0
}

install_binary_source() {
  command -v go >/dev/null 2>&1 || return 1
  ensure_source_dir
  info "使用本机 Go 从源码编译 xhs..."
  mkdir -p "$BIN_DIR"
  (cd "$SOURCE_DIR/tool" && go build -trimpath -o "${BIN_DIR}/xhs" .)
  chmod 0755 "${BIN_DIR}/xhs"
  return 0
}

install_skills_to() {
  local target="$1"
  ensure_source_dir
  mkdir -p "$target"
  local count=0
  for d in "$SOURCE_DIR"/skills/xhs-*; do
    [ -d "$d" ] || continue
    local name
    name="$(basename "$d")"
    rm -rf "${target}/${name}"
    cp -R "$d" "${target}/${name}"
    count=$((count + 1))
  done
  info "已安装 ${count} 个 skill 到 ${target}"
}

detect_platform

if [ "$FROM_SOURCE" -eq 1 ]; then
  install_binary_source || die "未找到 Go 1.22+：https://go.dev/dl/"
else
  if ! install_binary_prebuilt; then
    warn "未找到可用的预编译版本，尝试改用本机 Go 源码编译..."
    install_binary_source || die "下载预编译包失败且本机未安装 Go 1.22+。请到 https://github.com/${REPO}/releases 查看发布包，或安装 Go 后重试。"
  fi
fi

info "xhs 已安装：$("${BIN_DIR}/xhs" version) -> ${BIN_DIR}/xhs"

if [ "$BIN_ONLY" -eq 0 ]; then
  [ "$INSTALL_CLAUDE" -eq 1 ] && install_skills_to "$HOME/.claude/skills"
  [ "$INSTALL_CODEX" -eq 1 ]  && install_skills_to "$HOME/.codex/skills"
fi

case ":${PATH}:" in
  *":${BIN_DIR}:"*) ;;
  *)
    echo ""
    echo "注意：${BIN_DIR} 还不在你的 PATH 里。运行下面这行（并加到 ~/.zshrc 或 ~/.bashrc）："
    echo "  export PATH=\"${BIN_DIR}:\$PATH\""
    ;;
esac

echo ""
echo "接下来："
echo "  1. xhs init                  # 在 ~/.xiaohongshu 生成账号配置模板"
echo "  2. 填好 voice.md 和 sources.md（也可以把 3 篇旧笔记发给 Claude 帮你写）"
echo "  3. 对 Claude 说「今天写什么」或跑 xhs status"
