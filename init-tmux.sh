#!/usr/bin/env bash
set -euo pipefail

# ============================================================
# init-tmux.sh — 一键配置 tmux 及插件
# ============================================================

# --- 脚本根目录 ---
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TEMPLATES_DIR="$SCRIPT_DIR/templates"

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
log_done()  { echo -e "${GREEN}[DONE]${NC}  $*"; }

# --- 默认选项 ---
SKIP_TMUX=false
SKIP_CONFIG=false
SKIP_TPM=false
SKIP_PLUGINS=false
NON_INTERACTIVE=false

# --- 全局变量 ---
OS_ID=""
PKG_MANAGER=""
NEED_SUDO=""

# --- 参数解析 ---
parse_args() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --skip-tmux)    SKIP_TMUX=true ;;
            --skip-config)  SKIP_CONFIG=true ;;
            --skip-tpm)     SKIP_TPM=true ;;
            --skip-plugins) SKIP_PLUGINS=true ;;
            --non-interactive) NON_INTERACTIVE=true ;;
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
用法: init-tmux.sh [选项]

一键安装 tmux 并配置 TPM 插件管理器和常用插件。

选项:
  --skip-tmux         跳过 tmux 安装
  --skip-config       跳过 .tmux.conf 部署
  --skip-tpm          跳过 TPM 安装
  --skip-plugins      跳过插件安装
  --non-interactive   非交互模式（跳过所有确认提示）
  -h, --help          显示帮助信息

示例:
  bash init-tmux.sh                      # 全流程安装
  bash init-tmux.sh --non-interactive    # 全自动安装
  bash init-tmux.sh --skip-tmux         # 仅配置（tmux 已安装）
HELP
}

# --- 环境检测 ---
detect_environment() {
    log_info "检测系统环境..."

    if [[ -f /etc/os-release ]]; then
        # shellcheck source=/dev/null
        source /etc/os-release
        OS_ID="${ID:-unknown}"
    else
        OS_ID="unknown"
    fi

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

    if [[ $EUID -eq 0 ]]; then
        NEED_SUDO=""
    elif command -v sudo &>/dev/null; then
        NEED_SUDO="sudo"
    else
        NEED_SUDO=""
        log_warn "非 root 用户且无 sudo，系统包安装可能失败"
    fi

    log_ok "系统: $OS_ID ($PKG_MANAGER)"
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

# --- 阶段 1: 安装 tmux ---
install_tmux() {
    if [[ "$SKIP_TMUX" == true ]]; then
        log_warn "跳过 tmux 安装 (--skip-tmux)"
        return 0
    fi

    if command -v tmux &>/dev/null; then
        log_ok "tmux 已安装 ($(tmux -V 2>/dev/null))，跳过"
        return 0
    fi

    pkg_install tmux || {
        log_err "tmux 安装失败"
        return 1
    }

    log_ok "tmux 安装成功"
}

# --- 阶段 2: 部署 .tmux.conf ---
deploy_config() {
    if [[ "$SKIP_CONFIG" == true ]]; then
        log_warn "跳过 .tmux.conf 部署 (--skip-config)"
        return 0
    fi

    local src="$TEMPLATES_DIR/.tmux.conf"
    local dest="$HOME/.tmux.conf"

    if [[ ! -f "$src" ]]; then
        log_err "模板文件不存在: $src"
        return 1
    fi

    if [[ -f "$dest" ]]; then
        if diff -q "$src" "$dest" &>/dev/null; then
            log_ok ".tmux.conf 内容一致，跳过"
            return 0
        fi

        if [[ "$NON_INTERACTIVE" == true ]]; then
            cp "$dest" "${dest}.bak"
            log_info "已备份 .tmux.conf 为 .tmux.conf.bak"
        else
            echo ""
            read -rp "~/.tmux.conf 已存在且内容不同，是否覆盖？(Y/n): " overwrite
            if [[ "$overwrite" =~ ^[Nn]$ ]]; then
                log_warn "保留现有 .tmux.conf"
                return 0
            fi
            cp "$dest" "${dest}.bak"
            log_info "已备份 .tmux.conf 为 .tmux.conf.bak"
        fi
    fi

    cp "$src" "$dest"
    log_ok ".tmux.conf 已部署"
}

# --- 阶段 3: 安装 TPM ---
install_tpm() {
    if [[ "$SKIP_TPM" == true ]]; then
        log_warn "跳过 TPM 安装 (--skip-tpm)"
        return 0
    fi

    # 确保 git 可用
    if ! command -v git &>/dev/null; then
        pkg_install git || {
            log_err "无法安装 git，TPM 安装失败"
            return 1
        }
    fi

    local tpm_dir="$HOME/.tmux/plugins/tpm"

    if [[ -d "$tpm_dir" ]]; then
        log_ok "TPM 已安装，更新中..."
        git -C "$tpm_dir" pull --quiet || {
            log_warn "TPM 更新失败，保留现有版本"
        }
    else
        log_inst "安装 TPM..."
        git clone --quiet https://github.com/tmux-plugins/tpm "$tpm_dir" || {
            log_err "TPM 安装失败，请检查网络连接"
            return 1
        }
        log_ok "TPM 安装成功"
    fi
}

# --- 阶段 4: 安装 tmux 插件 ---
install_plugins() {
    if [[ "$SKIP_PLUGINS" == true ]]; then
        log_warn "跳过插件安装 (--skip-plugins)"
        return 0
    fi

    local tpm_install="$HOME/.tmux/plugins/tpm/bin/install_plugins"

    if [[ ! -x "$tpm_install" ]]; then
        log_warn "TPM 未安装，跳过插件安装"
        return 0
    fi

    log_inst "安装 tmux 插件..."
    "$tpm_install" || {
        log_warn "部分插件安装失败"
    }

    log_ok "tmux 插件安装完成"
}

# --- 主入口 ---
main() {
    echo ""
    log_info "===== init-tmux.sh 开始执行 ====="
    echo ""

    parse_args "$@"

    # 环境检测
    detect_environment

    # 阶段 1: 安装 tmux
    install_tmux

    # 阶段 2: 部署 .tmux.conf
    deploy_config

    # 阶段 3: 安装 TPM
    install_tpm

    # 阶段 4: 安装插件
    install_plugins

    # 完成提示
    echo ""
    log_done "===== 全部完成！====="
    echo ""
    log_info "已安装/配置："
    echo "  - tmux"
    echo "  - .tmux.conf (Ctrl+a 前缀, 鼠标模式, vi 按键)"
    echo "  - TPM + 插件 (sensible, resurrect, continuum, yank)"
    echo ""
    log_info "启动 tmux："
    echo "  tmux new -s main"
    echo ""
}

main "$@"
