#!/usr/bin/env bash
set -euo pipefail

# ============================================================
# init-claude.sh — 一键配置 Claude Code 开发环境
# ============================================================

# --- 颜色定义 ---
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

# --- 日志函数 ---
log_info()  { echo -e "${CYAN}[INFO]${NC}  $*"; }
log_ok()    { echo -e "${GREEN}[OK]${NC}    $*"; }
log_warn()  { echo -e "${YELLOW}[WARN]${NC}  $*"; }
log_err()   { echo -e "${RED}[ERR]${NC}   $*"; }
log_inst()  { echo -e "${CYAN}[INST]${NC}  $*"; }
log_conf()  { echo -e "${CYAN}[CONF]${NC}  $*"; }
log_done()  { echo -e "${GREEN}[DONE]${NC}  $*"; }

# --- 脚本根目录 ---
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TEMPLATES_DIR="$SCRIPT_DIR/templates"

# --- 默认选项 ---
SKIP_NODE=false
SKIP_TMUX=false
SKIP_CLAUDE=false
SKIP_API=false
SKIP_SETTINGS=false
NON_INTERACTIVE=false
API_PRESET=""

# --- 参数解析 ---
parse_args() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --skip-node)     SKIP_NODE=true ;;
            --skip-tmux)     SKIP_TMUX=true ;;
            --skip-claude)   SKIP_CLAUDE=true ;;
            --skip-api)      SKIP_API=true ;;
            --skip-settings) SKIP_SETTINGS=true ;;
            --non-interactive) NON_INTERACTIVE=true ;;
            --api-preset)
                shift
                API_PRESET="${1:-}"
                if [[ -z "$API_PRESET" ]]; then
                    log_err "--api-preset 需要一个参数 (anthropic|custom)"
                    exit 1
                fi
                ;;
            -h|--help)
                show_help
                exit 0
                ;;
            *)
                log_err "未知参数: $1"
                show_help
                exit 1
                ;;
        esac
        shift
    done
}

show_help() {
    cat <<'HELP'
用法: init-claude.sh [选项]

选项:
  --skip-node         跳过 Node.js 安装
  --skip-tmux         跳过 tmux 安装
  --skip-claude       跳过 Claude CLI 安装
  --skip-api          跳过 API 环境配置
  --skip-settings     跳过 settings/CLAUDE.md 部署
  --non-interactive   非交互模式（从环境变量读取配置）
  --api-preset NAME   使用 API 预设 (anthropic)
  -h, --help          显示帮助信息
HELP
}

# --- 全局变量 ---
OS_ID=""
OS_VERSION=""
PKG_MANAGER=""
SHELL_PROFILE=""
NEED_SUDO=""

# --- 阶段 1: 环境检测 ---
detect_environment() {
    log_info "检测系统环境..."

    # 检测 OS
    if [[ -f /etc/os-release ]]; then
        # shellcheck source=/dev/null
        source /etc/os-release
        OS_ID="${ID:-unknown}"
        OS_VERSION="${VERSION_ID:-unknown}"
    else
        OS_ID="unknown"
        OS_VERSION="unknown"
    fi

    # 映射包管理器
    case "$OS_ID" in
        ubuntu|debian|linuxmint|pop)
            PKG_MANAGER="apt"
            ;;
        centos|rhel|rocky|almalinux)
            if command -v dnf &>/dev/null; then
                PKG_MANAGER="dnf"
            else
                PKG_MANAGER="yum"
            fi
            ;;
        fedora)
            PKG_MANAGER="dnf"
            ;;
        alpine)
            PKG_MANAGER="apk"
            ;;
        arch|manjaro)
            PKG_MANAGER="pacman"
            ;;
        *)
            PKG_MANAGER="unknown"
            log_warn "未识别的发行版: $OS_ID，将跳过系统包安装"
            ;;
    esac

    # 检测 shell profile
    if [[ -n "${ZSH_VERSION:-}" ]] || [[ "$SHELL" == *"zsh"* ]]; then
        SHELL_PROFILE="$HOME/.zshrc"
    else
        SHELL_PROFILE="$HOME/.bashrc"
    fi

    # 检测 sudo
    if [[ $EUID -eq 0 ]]; then
        NEED_SUDO=""
    elif command -v sudo &>/dev/null; then
        NEED_SUDO="sudo"
    else
        NEED_SUDO=""
        log_warn "非 root 用户且无 sudo，系统包安装可能失败"
    fi

    log_ok "系统: $OS_ID $OS_VERSION ($PKG_MANAGER)"
    log_ok "Shell profile: $SHELL_PROFILE"
}

# --- 包管理器安装辅助 ---
pkg_install() {
    local pkg="$1"
    log_inst "安装 $pkg..."
    case "$PKG_MANAGER" in
        apt)
            $NEED_SUDO apt-get update -qq && $NEED_SUDO apt-get install -y -qq "$pkg"
            ;;
        dnf)
            $NEED_SUDO dnf install -y -q "$pkg"
            ;;
        yum)
            $NEED_SUDO yum install -y -q "$pkg"
            ;;
        apk)
            $NEED_SUDO apk add --quiet "$pkg"
            ;;
        pacman)
            $NEED_SUDO pacman -S --noconfirm --quiet "$pkg"
            ;;
        *)
            log_err "无法自动安装 $pkg，请手动安装"
            return 1
            ;;
    esac
}

# --- 阶段 2a: 安装 Node.js ---
install_node() {
    if [[ "$SKIP_NODE" == true ]]; then
        log_warn "跳过 Node.js 安装 (--skip-node)"
        return 0
    fi

    if command -v node &>/dev/null; then
        local node_ver
        node_ver=$(node --version)
        log_ok "Node.js $node_ver 已安装，跳过"
        return 0
    fi

    log_inst "通过 nvm 安装 Node.js..."

    # 安装 curl（nvm 需要）
    if ! command -v curl &>/dev/null; then
        pkg_install curl || {
            log_err "无法安装 curl，Node.js 安装失败"
            return 1
        }
    fi

    # 安装 nvm
    export NVM_DIR="${NVM_DIR:-$HOME/.nvm}"
    if [[ ! -d "$NVM_DIR" ]]; then
        curl -fsSL https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.1/install.sh | bash || {
            log_err "nvm 安装失败，请检查网络连接"
            return 1
        }
    fi

    # 加载 nvm（nvm.sh 内部有未绑定变量，需临时关闭 nounset）
    set +u
    # shellcheck source=/dev/null
    [[ -s "$NVM_DIR/nvm.sh" ]] && source "$NVM_DIR/nvm.sh"

    # 安装 LTS 版本
    nvm install --lts || {
        set -u
        log_err "Node.js 安装失败"
        return 1
    }
    nvm use --lts
    nvm alias default 'lts/*'
    set -u

    log_ok "Node.js $(node --version) 安装成功"
}

# --- 阶段 2b: 安装 tmux ---
install_tmux() {
    if [[ "$SKIP_TMUX" == true ]]; then
        log_warn "跳过 tmux 安装 (--skip-tmux)"
        return 0
    fi

    if command -v tmux &>/dev/null; then
        log_ok "tmux 已安装，跳过"
        return 0
    fi

    pkg_install tmux || {
        log_err "tmux 安装失败"
        return 1
    }

    log_ok "tmux 安装成功"
}

# --- 阶段 3: 安装 Claude Code ---
install_claude() {
    if [[ "$SKIP_CLAUDE" == true ]]; then
        log_warn "跳过 Claude Code 安装 (--skip-claude)"
        return 0
    fi

    if command -v claude &>/dev/null; then
        local claude_ver
        claude_ver=$(claude --version 2>/dev/null || echo "unknown")
        log_ok "Claude Code $claude_ver 已安装，跳过"
        return 0
    fi

    # 确保 npm 可用
    if ! command -v npm &>/dev/null; then
        # 尝试加载 nvm（nvm.sh 内部有未绑定变量，需临时关闭 nounset）
        export NVM_DIR="${NVM_DIR:-$HOME/.nvm}"
        set +u
        # shellcheck source=/dev/null
        [[ -s "$NVM_DIR/nvm.sh" ]] && source "$NVM_DIR/nvm.sh"
        set -u

        if ! command -v npm &>/dev/null; then
            log_err "npm 未找到，请先安装 Node.js"
            return 1
        fi
    fi

    log_inst "安装 Claude Code..."
    $NEED_SUDO npm install -g @anthropic-ai/claude-code || {
        log_err "Claude Code 安装失败，请检查 npm 和网络"
        return 1
    }

    # 验证安装
    if command -v claude &>/dev/null; then
        log_ok "Claude Code $(claude --version 2>/dev/null || echo '') 安装成功"
    else
        log_warn "Claude Code 安装完成，但 claude 命令不在 PATH 中，可能需要重新登录"
    fi
}

CONFIG_MARKER_START="# ---- Claude Code API Config (managed by init-claude.sh) ----"
CONFIG_MARKER_END="# ---- End Claude Code API Config ----"

# 移除旧配置块
remove_old_config() {
    local profile="$1"
    if [[ -f "$profile" ]] && grep -q "$CONFIG_MARKER_START" "$profile"; then
        # 使用 sed 删除标记之间的内容（含标记行）
        sed -i "/$CONFIG_MARKER_START/,/$CONFIG_MARKER_END/d" "$profile"
        log_info "已移除旧的 API 配置块"
    fi
}

# 写入配置块
write_api_config() {
    local profile="$1"
    local base_url="$2"
    local api_key="$3"
    local custom_headers="$4"

    remove_old_config "$profile"

    cat >> "$profile" <<EOF

$CONFIG_MARKER_START
export ANTHROPIC_BASE_URL="$base_url"
export ANTHROPIC_API_KEY="$api_key"
EOF

    # 仅在有自定义 headers 时写入
    if [[ -n "$custom_headers" ]]; then
        echo "export ANTHROPIC_CUSTOM_HEADERS=\"$custom_headers\"" >> "$profile"
    fi

    cat >> "$profile" <<EOF
export ANTHROPIC_MODEL="Claude-Opus-4.6"
export ANTHROPIC_DEFAULT_SONNET_MODEL="Claude-Sonnet-4.6"
export ANTHROPIC_DEFAULT_OPUS_MODEL="Claude-Opus-4.6"
export ANTHROPIC_DEFAULT_HAIKU_MODEL="Claude-Haiku-4.5"
export CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1
$CONFIG_MARKER_END
EOF

    log_ok "API 配置已写入 $profile"
}

# --- 阶段 4: API 环境配置 ---
configure_api() {
    if [[ "$SKIP_API" == true ]]; then
        log_warn "跳过 API 配置 (--skip-api)"
        return 0
    fi

    log_conf "配置 API 环境..."

    local base_url=""
    local api_key=""
    local custom_headers=""
    local choice=""

    # 预设处理
    if [[ -n "$API_PRESET" ]]; then
        choice="$API_PRESET"
    elif [[ "$NON_INTERACTIVE" == true ]]; then
        # 非交互模式：从环境变量读取
        base_url="${ANTHROPIC_BASE_URL:-}"
        api_key="${ANTHROPIC_API_KEY:-}"
        custom_headers="${ANTHROPIC_CUSTOM_HEADERS:-}"
        if [[ -n "$base_url" || -n "$api_key" ]]; then
            write_api_config "$SHELL_PROFILE" "$base_url" "$api_key" "$custom_headers"
            return 0
        else
            log_warn "非交互模式但未提供 API 环境变量，跳过 API 配置"
            return 0
        fi
    else
        # 交互式菜单
        echo ""
        echo "请选择 API 配置方式："
        echo "  [1] Anthropic 官方 API（需输入 API Key）"
        echo "  [2] 自定义（手动输入 base URL + API Key + 可选 Headers）"
        echo "  [3] 跳过（稍后手动配置）"
        echo ""
        read -rp "请输入选项 [1-3]: " choice
    fi

    case "$choice" in
        1|anthropic)
            base_url="https://api.anthropic.com"
            read -rsp "请输入 ANTHROPIC_API_KEY: " api_key
            echo ""
            custom_headers=""
            ;;
        2|custom)
            read -rp "请输入 ANTHROPIC_BASE_URL: " base_url
            read -rsp "请输入 ANTHROPIC_API_KEY: " api_key
            echo ""
            read -rp "请输入 ANTHROPIC_CUSTOM_HEADERS (可选，直接回车跳过): " custom_headers
            ;;
        3|skip)
            log_warn "跳过 API 配置"
            return 0
            ;;
        *)
            log_err "无效选项: $choice"
            return 1
            ;;
    esac

    write_api_config "$SHELL_PROFILE" "$base_url" "$api_key" "$custom_headers"
}

# --- 阶段 5: Claude 配置文件部署 ---
deploy_settings() {
    if [[ "$SKIP_SETTINGS" == true ]]; then
        log_warn "跳过配置文件部署 (--skip-settings)"
        return 0
    fi

    log_conf "部署 Claude 配置文件..."

    local claude_dir="$HOME/.claude"
    local settings_file="$claude_dir/settings.json"

    mkdir -p "$claude_dir"

    # --- settings.json ---
    local template_file="$TEMPLATES_DIR/settings.json"
    if [[ ! -f "$template_file" ]]; then
        log_err "模板文件不存在: $template_file"
        return 1
    fi

    local new_settings
    new_settings=$(cat "$template_file")

    if [[ -f "$settings_file" ]]; then
        # 尝试合并（需要 jq）
        if command -v jq &>/dev/null; then
            local merged
            merged=$(jq -s '.[0] * .[1]' "$settings_file" <(echo "$new_settings")) || {
                # jq 合并失败，备份后覆盖
                cp "$settings_file" "${settings_file}.bak"
                log_warn "settings.json 合并失败，已备份为 ${settings_file}.bak"
                echo "$new_settings" > "$settings_file"
                log_ok "settings.json 已覆盖写入"
                return 0
            }
            cp "$settings_file" "${settings_file}.bak"
            echo "$merged" > "$settings_file"
            log_ok "settings.json 已合并更新（原文件备份为 .bak）"
        else
            # 无 jq，备份后覆盖
            cp "$settings_file" "${settings_file}.bak"
            log_warn "未安装 jq，无法合并 settings.json，已备份为 .bak"
            echo "$new_settings" > "$settings_file"
            log_ok "settings.json 已覆盖写入"
        fi
    else
        echo "$new_settings" > "$settings_file"
        log_ok "settings.json 已创建"
    fi
}

deploy_claude_md() {
    if [[ "$SKIP_SETTINGS" == true ]]; then
        return 0
    fi

    local claude_dir="$HOME/.claude"
    local target="$claude_dir/CLAUDE.md"

    local template_file="$TEMPLATES_DIR/CLAUDE.md"
    if [[ ! -f "$template_file" ]]; then
        log_err "模板文件不存在: $template_file"
        return 1
    fi

    local template
    template=$(cat "$template_file")

    if [[ -f "$target" ]]; then
        if [[ "$NON_INTERACTIVE" == true ]]; then
            cp "$target" "${target}.bak"
            echo "$template" > "$target"
            log_ok "CLAUDE.md 已覆盖（原文件备份为 .bak）"
        else
            echo ""
            read -rp "~/.claude/CLAUDE.md 已存在，是否覆盖？(y/N): " overwrite
            if [[ "$overwrite" =~ ^[Yy]$ ]]; then
                cp "$target" "${target}.bak"
                echo "$template" > "$target"
                log_ok "CLAUDE.md 已覆盖（原文件备份为 .bak）"
            else
                log_warn "保留现有 CLAUDE.md"
            fi
        fi
    else
        echo "$template" > "$target"
        log_ok "CLAUDE.md 已创建"
    fi
}

# --- 主入口 ---
main() {
    echo ""
    log_info "===== init-claude.sh 开始执行 ====="
    echo ""

    parse_args "$@"

    # 阶段 1: 环境检测
    detect_environment

    # 阶段 2: 基础依赖安装
    install_node
    install_tmux

    # 阶段 3: Claude Code 安装
    install_claude

    # 阶段 4: API 环境配置
    configure_api

    # 阶段 5: 配置文件部署
    deploy_settings
    deploy_claude_md

    # 完成提示
    echo ""
    log_done "===== 全部完成！====="
    echo ""
    log_info "请执行以下命令使配置生效："
    echo "  source $SHELL_PROFILE"
    echo ""
    log_info "然后运行 claude 验证安装："
    echo "  claude --version"
    echo ""
}

main "$@"
