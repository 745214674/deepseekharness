#!/bin/bash
# =============================================================================
# dsh-patches — 重新应用 DeepSeek Harness 图片识别修复
# =============================================================================
# 把本仓库里的补丁文件复制回 DSH 的安装目录（npx 缓存）。
# 适用于：npm 缓存被清 / dsh 版本重装 / 换机器后重新拉取本仓库。
#
# 用法:
#   ./apply.sh                # 自动探测 npx 缓存目录并应用
#   ./apply.sh <dsh-root>     # 手动指定 node_modules 根目录
#
# 应用后需要重启 dsh web 才生效:
#   pkill -f "dsh web"; sleep 2; npm exec @deepseek-ai/dsh web
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# --- 定位 DSH 的 node_modules 根目录 ---------------------------------------
find_dsh_root() {
	local candidates=(
		"$HOME/.npm/_npx/"*/node_modules
	)
	for c in "${candidates[@]}"; do
		if [ -d "$c/@deepseek-ai/dsh-host-apiproxy" ]; then
			echo "$c"
			return 0
		fi
	done
	return 1
}

DSH_ROOT="${1:-}"
if [ -z "$DSH_ROOT" ]; then
	DSH_ROOT="$(find_dsh_root)" || { echo "错误: 找不到 DSH node_modules 目录"; exit 1; }
fi
echo "DSH node_modules 根目录: $DSH_ROOT"

# --- 应用补丁 ---------------------------------------------------------------
apply_patch() {
	local target="$1" src="$2" name="$3"
	if [ ! -f "$src" ]; then
		echo "跳过 $name: 补丁文件不存在 ($src)"
		return
	fi
	if [ ! -f "$target" ]; then
		echo "警告: 目标不存在, 跳过 $name ($target)"
		return
	fi
	cp "$src" "$target"
	echo "✓ $name 已应用 -> $target"
}

apply_patch "$DSH_ROOT/@deepseek-ai/dsh-host-apiproxy/lib/index.js" \
	"$SCRIPT_DIR/patches/dsh-host-apiproxy.index.js" \
	"dsh-host-apiproxy (vision bridge: 快模型/120s超时/不吞消息)"

apply_patch "$DSH_ROOT/@deepseek-ai/dsh-client-ui-conversation/lib/client.js" \
	"$SCRIPT_DIR/patches/dsh-client-ui-conversation.client.js" \
	"dsh-client-ui-conversation (发送中提示)"

# --- cordis.patch.yml (持久区, 直接覆盖) ------------------------------------
DSH_PROFILE_WEB="$HOME/.dsh/profiles/web"
if [ -f "$DSH_PROFILE_WEB/cordis.patch.yml" ] && [ -f "$SCRIPT_DIR/config/cordis.patch.yml" ]; then
	cp "$SCRIPT_DIR/config/cordis.patch.yml" "$DSH_PROFILE_WEB/cordis.patch.yml"
	echo "✓ cordis.patch.yml 已应用 (vision-toolkit 模型 qwen-vl-max / 120s 超时)"
else
	echo "警告: cordis.patch.yml 未应用 (缺 $DSH_PROFILE_WEB/cordis.patch.yml 或补丁文件)"
fi

echo
echo "全部完成。请重启 dsh web 使补丁生效:"
echo "  pkill -f \"dsh web\"; sleep 2; npm exec @deepseek-ai/dsh web"
