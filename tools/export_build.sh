#!/usr/bin/env bash
# 白金英雄坛说 · 构建脚本（发行版）
#
# M3「双击可运行产物」的构建入口。此脚本只负责“把已有素材按预设导出”，
# 不生成模板。若本机缺少对应版本的导出模板，或引擎 CLI 未注册导出平台，
# 会明确报错并给出手动步骤，而不是悄悄产出半成品。
#
# 用法：
#   tools/export_build.sh [preset...]        # 默认 macOS Linux Windows
#   GODOT=/path/to/Godot tools/export_build.sh macOS
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT="$ROOT/godot_project"
GODOT="${GODOT:-$ROOT/Godot_v4/MacOS/Godot.app/Contents/MacOS/Godot}"

if [[ ! -x "$GODOT" ]]; then
  echo "[export] 找不到 Godot 可执行：$GODOT" >&2
  exit 1
fi
if [[ ! -f "$PROJECT/export_presets.cfg" ]]; then
  echo "[export] 缺少导出预设：$PROJECT/export_presets.cfg" >&2
  exit 1
fi

# 版本串形如 4.7.2.stable.official.ed1daf0bf -> 模板目录 4.7.2.stable
RAW_VER="$("$GODOT" --headless --version 2>/dev/null | head -n1 | tr -d '\r')"
TPL_VER="$(echo "$RAW_VER" | awk '{print $1}' | awk -F. '{print $1"."$2"."$3"."$4}')"
echo "[export] 引擎版本: $RAW_VER  (模板目录: $TPL_VER)"
if [[ -z "$TPL_VER" ]]; then
  echo "[export] 无法解析引擎版本串，退出" >&2
  exit 1
fi

# 导出模板搜索路径（macOS 与 Linux 常见位置）
TMPL_DIRS=(
  "$HOME/Library/Application Support/Godot/export_templates/$TPL_VER"
  "$HOME/.local/share/godot/export_templates/$TPL_VER"
  "$HOME/.steam/steam/steamapps/common/Godot Engine/export_templates/$TPL_VER"
)
FOUND=""
for d in "${TMPL_DIRS[@]}"; do
  if [[ -d "$d" ]]; then FOUND="$d"; break; fi
done

if [[ -z "$FOUND" ]]; then
  cat >&2 <<EOF
[export] 缺少导出模板（M3 受阻根因之一）。
  需要目录：export_templates/$TPL_VER
  搜索过：
$(printf '    %s\n' "${TMPL_DIRS[@]}")
  获取方式（联网环境）：下载与引擎完全一致的
    Godot_v${TPL_VER}_export_templates.tpz
  解压到上述任一 export_templates/ 目录（解压后应得 $TPL_VER/ 子目录）。
EOF
  exit 2
fi
echo "[export] 使用模板: $FOUND"

PRESETS=("$@")
if [[ ${#PRESETS[@]} -eq 0 ]]; then PRESETS=(macOS Linux Windows); fi

mkdir -p "$ROOT/builds"
rc=0
for p in "${PRESETS[@]}"; do
  # 从预设读取 export_path
  out="$(awk -v p="name=\"$p\"" '
    /^\[preset\./ {inp=0}
    $0 ~ p {inp=1; next}
    inp && /^export_path=/ {gsub(/^export_path="|"$/,"",$0); print; exit}
  ' "$PROJECT/export_presets.cfg")"
  [[ -z "$out" ]] && out="builds/$p.out"
  out="$ROOT/${out#"$ROOT/"}"
  mkdir -p "$(dirname "$out")"
  echo "[export] 导出 $p -> $out"
  if "$GODOT" --headless --path "$PROJECT" --export-release "$p" "$out"; then
    echo "[export] OK $p"
  else
    echo "[export] 失败 $p（若报 'Invalid export preset name'，说明本机引擎 CLI 未注册导出平台，见 docs/20 M3 记录）" >&2
    rc=1
  fi
done
exit $rc
