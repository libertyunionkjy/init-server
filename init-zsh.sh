#!/usr/bin/env bash
set -euo pipefail

# ============================================================
# init-zsh.sh — 一键配置 Oh My Zsh 开发环境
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
log_done()  { echo -e "${GREEN}[DONE]${NC}  $*"; }

# --- 默认选项 ---
SKIP_ZSH=false
SKIP_OMZ=false
SKIP_PLUGINS=false
SKIP_FZF=false
SKIP_THEME=false
NON_INTERACTIVE=false
ZSH_THEME_NAME="ys"

# --- 参数解析 ---
parse_args() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --skip-zsh)     SKIP_ZSH=true ;;
            --skip-omz)     SKIP_OMZ=true ;;
            --skip-plugins) SKIP_PLUGINS=true ;;
            --skip-fzf)     SKIP_FZF=true ;;
            --skip-theme)   SKIP_THEME=true ;;
            --non-interactive) NON_INTERACTIVE=true ;;
            --theme)
                shift
                ZSH_THEME_NAME="${1:-}"
                if [[ -z "$ZSH_THEME_NAME" ]]; then
                    log_err "--theme 需要一个参数 (例如 ys, robbyrussell, agnoster)"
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
用法: init-zsh.sh [选项]

一键安装并配置 Oh My Zsh 开发环境，包括 zsh、oh-my-zsh、常用插件和 fzf。

选项:
  --skip-zsh          跳过 zsh 安装
  --skip-omz          跳过 Oh My Zsh 安装
  --skip-plugins      跳过插件安装 (autojump, zsh-autosuggestions, zsh-syntax-highlighting)
  --skip-fzf          跳过 fzf 安装
  --skip-theme        跳过主题配置
  --non-interactive   非交互模式（跳过所有确认提示）
  --theme NAME        设置 Oh My Zsh 主题 (默认: ys)
  -h, --help          显示帮助信息

示例:
  bash init-zsh.sh                      # 全流程交互式安装
  bash init-zsh.sh --non-interactive    # 非交互模式
  bash init-zsh.sh --theme agnoster    # 使用 agnoster 主题
  bash init-zsh.sh --skip-fzf          # 跳过 fzf 安装
HELP
}

# --- 全局变量 ---
OS_ID=""
PKG_MANAGER=""
NEED_SUDO=""
ZSH_CUSTOM="${ZSH_CUSTOM:-}"

# --- 环境检测 ---
detect_environment() {
    log_info "检测系统环境..."

    # 检测 OS
    if [[ -f /etc/os-release ]]; then
        # shellcheck source=/dev/null
        source /etc/os-release
        OS_ID="${ID:-unknown}"
    else
        OS_ID="unknown"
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

    # 检测 sudo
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

# --- 阶段 1: 安装 zsh ---
install_zsh() {
    if [[ "$SKIP_ZSH" == true ]]; then
        log_warn "跳过 zsh 安装 (--skip-zsh)"
        return 0
    fi

    if command -v zsh &>/dev/null; then
        log_ok "zsh 已安装 ($(zsh --version 2>/dev/null | head -1))，跳过"
    else
        pkg_install zsh || {
            log_err "zsh 安装失败"
            return 1
        }
        log_ok "zsh 安装成功"
    fi

    # 设置 zsh 为默认 shell（仅在当前 shell 不是 zsh 时）
    if [[ "$SHELL" != *"zsh"* ]]; then
        local zsh_path
        zsh_path=$(command -v zsh)
        # 确保 zsh 在 /etc/shells 中
        if ! grep -q "$zsh_path" /etc/shells 2>/dev/null; then
            echo "$zsh_path" | $NEED_SUDO tee -a /etc/shells >/dev/null
            log_info "已将 $zsh_path 添加到 /etc/shells"
        fi
        # 修改默认 shell
        if [[ "$NON_INTERACTIVE" == true ]]; then
            $NEED_SUDO chsh -s "$zsh_path" "$(whoami)" 2>/dev/null || {
                log_warn "自动切换默认 shell 失败，请手动执行: chsh -s $zsh_path"
            }
        else
            echo ""
            read -rp "是否将 zsh 设为默认 shell？(Y/n): " set_default
            if [[ ! "$set_default" =~ ^[Nn]$ ]]; then
                chsh -s "$zsh_path" 2>/dev/null || {
                    log_warn "切换默认 shell 失败，请手动执行: chsh -s $zsh_path"
                }
            fi
        fi
        log_ok "默认 shell 已设置为 zsh"
    else
        log_ok "当前 shell 已是 zsh"
    fi
}

# --- 阶段 2: 安装 Oh My Zsh ---
install_ohmyzsh() {
    if [[ "$SKIP_OMZ" == true ]]; then
        log_warn "跳过 Oh My Zsh 安装 (--skip-omz)"
        return 0
    fi

    local omz_dir="${HOME}/.oh-my-zsh"

    if [[ -d "$omz_dir" ]]; then
        log_ok "Oh My Zsh 已安装，跳过"
    else
        log_inst "安装 Oh My Zsh..."

        # 确保 git 可用
        if ! command -v git &>/dev/null; then
            pkg_install git || {
                log_err "无法安装 git，Oh My Zsh 安装失败"
                return 1
            }
        fi

        # 确保 curl 或 wget 可用
        if ! command -v curl &>/dev/null && ! command -v wget &>/dev/null; then
            pkg_install curl || {
                log_err "无法安装 curl，Oh My Zsh 安装失败"
                return 1
            }
        fi

        # 非交互式安装 oh-my-zsh（RUNZSH=no 防止安装后自动切换 shell）
        if command -v curl &>/dev/null; then
            RUNZSH=no KEEP_ZSHRC=yes sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" || {
                log_err "Oh My Zsh 安装失败，请检查网络连接"
                return 1
            }
        else
            RUNZSH=no KEEP_ZSHRC=yes sh -c "$(wget -qO- https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" || {
                log_err "Oh My Zsh 安装失败，请检查网络连接"
                return 1
            }
        fi

        log_ok "Oh My Zsh 安装成功"
    fi

    # 设置 ZSH_CUSTOM 路径
    ZSH_CUSTOM="${ZSH_CUSTOM:-$omz_dir/custom}"
}

# --- 阶段 3: 安装插件 ---
install_plugins() {
    if [[ "$SKIP_PLUGINS" == true ]]; then
        log_warn "跳过插件安装 (--skip-plugins)"
        return 0
    fi

    # 确保 ZSH_CUSTOM 已设置
    ZSH_CUSTOM="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}"

    # 确保 git 可用
    if ! command -v git &>/dev/null; then
        pkg_install git || {
            log_err "无法安装 git，插件安装失败"
            return 1
        }
    fi

    # --- autojump ---
    log_inst "安装 autojump..."
    if command -v autojump &>/dev/null; then
        log_ok "autojump 已安装，跳过"
    else
        pkg_install autojump || {
            log_warn "autojump 安装失败，跳过（不影响其他功能）"
        }
    fi

    # --- zsh-autosuggestions ---
    local autosuggestions_dir="${ZSH_CUSTOM}/plugins/zsh-autosuggestions"
    if [[ -d "$autosuggestions_dir" ]]; then
        log_ok "zsh-autosuggestions 已安装，跳过"
    else
        log_inst "安装 zsh-autosuggestions..."
        git clone https://github.com/zsh-users/zsh-autosuggestions.git "$autosuggestions_dir" || {
            log_warn "zsh-autosuggestions 安装失败，跳过"
        }
    fi

    # --- zsh-syntax-highlighting ---
    local highlighting_dir="${ZSH_CUSTOM}/plugins/zsh-syntax-highlighting"
    if [[ -d "$highlighting_dir" ]]; then
        log_ok "zsh-syntax-highlighting 已安装，跳过"
    else
        log_inst "安装 zsh-syntax-highlighting..."
        git clone https://github.com/zsh-users/zsh-syntax-highlighting.git "$highlighting_dir" || {
            log_warn "zsh-syntax-highlighting 安装失败，跳过"
        }
    fi

    log_ok "插件安装完成"
}

# --- 阶段 4: 安装 fzf ---
install_fzf() {
    if [[ "$SKIP_FZF" == true ]]; then
        log_warn "跳过 fzf 安装 (--skip-fzf)"
        return 0
    fi

    if command -v fzf &>/dev/null; then
        log_ok "fzf 已安装 ($(fzf --version 2>/dev/null | head -1))，跳过"
        return 0
    fi

    log_inst "安装 fzf..."

    # 确保 git 可用
    if ! command -v git &>/dev/null; then
        pkg_install git || {
            log_err "无法安装 git，fzf 安装失败"
            return 1
        }
    fi

    local fzf_dir="$HOME/.fzf"
    if [[ -d "$fzf_dir" ]]; then
        log_info "fzf 目录已存在，更新中..."
        cd "$fzf_dir" && git pull --depth 1 && cd - >/dev/null
    else
        git clone --depth 1 https://github.com/junegunn/fzf.git "$fzf_dir" || {
            log_err "fzf 仓库克隆失败"
            return 1
        }
    fi

    # 非交互式安装 fzf（key-bindings + completion + no-update-rc 由我们自己管理 .zshrc）
    "$fzf_dir/install" --all --no-update-rc || {
        log_err "fzf 安装失败"
        return 1
    }

    log_ok "fzf 安装成功"
}

# --- 阶段 5: 配置 .zshrc ---
configure_zshrc() {
    local zshrc="$HOME/.zshrc"

    # 如果 .zshrc 不存在（oh-my-zsh 安装后通常会有），创建一个基本的
    if [[ ! -f "$zshrc" ]]; then
        log_warn ".zshrc 不存在，将创建新文件"
        touch "$zshrc"
    fi

    # 备份
    cp "$zshrc" "${zshrc}.bak.$(date +%Y%m%d%H%M%S)"
    log_info "已备份 .zshrc"

    # --- 配置主题 ---
    if [[ "$SKIP_THEME" != true ]]; then
        if grep -q '^ZSH_THEME=' "$zshrc"; then
            sed -i "s/^ZSH_THEME=.*/ZSH_THEME=\"${ZSH_THEME_NAME}\"/" "$zshrc"
            log_ok "主题已设置为 ${ZSH_THEME_NAME}"
        else
            echo "ZSH_THEME=\"${ZSH_THEME_NAME}\"" >> "$zshrc"
            log_ok "主题已添加: ${ZSH_THEME_NAME}"
        fi
    fi

    # --- 配置插件 ---
    if [[ "$SKIP_PLUGINS" != true ]]; then
        # 构建插件列表
        local plugin_list="git"

        # autojump: 检查是否安装成功
        if command -v autojump &>/dev/null; then
            plugin_list="$plugin_list autojump"
        fi

        # zsh-autosuggestions: 检查插件目录
        local custom_dir="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}"
        if [[ -d "$custom_dir/plugins/zsh-autosuggestions" ]]; then
            plugin_list="$plugin_list zsh-autosuggestions"
        fi

        # zsh-syntax-highlighting: 检查插件目录
        if [[ -d "$custom_dir/plugins/zsh-syntax-highlighting" ]]; then
            plugin_list="$plugin_list zsh-syntax-highlighting"
        fi

        # 替换或添加 plugins 行
        if grep -q '^plugins=' "$zshrc"; then
            sed -i "s/^plugins=.*/plugins=(${plugin_list})/" "$zshrc"
            log_ok "插件列表已更新: ${plugin_list}"
        else
            echo "plugins=(${plugin_list})" >> "$zshrc"
            log_ok "插件列表已添加: ${plugin_list}"
        fi
    fi

    # --- 配置 fzf ---
    if [[ "$SKIP_FZF" != true ]] && [[ -f "$HOME/.fzf.zsh" ]]; then
        if ! grep -q '\.fzf\.zsh' "$zshrc"; then
            cat >> "$zshrc" <<'EOF'

# fzf
[ -f ~/.fzf.zsh ] && source ~/.fzf.zsh
EOF
            log_ok "fzf 配置已添加到 .zshrc"
        else
            log_ok "fzf 配置已存在于 .zshrc 中"
        fi
    fi

    log_ok ".zshrc 配置完成"
}

# --- 主入口 ---
main() {
    echo ""
    log_info "===== init-zsh.sh 开始执行 ====="
    echo ""

    parse_args "$@"

    # 环境检测
    detect_environment

    # 阶段 1: 安装 zsh
    install_zsh

    # 阶段 2: 安装 Oh My Zsh
    install_ohmyzsh

    # 阶段 3: 安装插件
    install_plugins

    # 阶段 4: 安装 fzf
    install_fzf

    # 阶段 5: 配置 .zshrc
    configure_zshrc

    # 完成提示
    echo ""
    log_done "===== 全部完成！====="
    echo ""
    log_info "已安装/配置："
    echo "  - zsh + 设为默认 shell"
    echo "  - Oh My Zsh (主题: ${ZSH_THEME_NAME})"
    echo "  - 插件: git, autojump, zsh-autosuggestions, zsh-syntax-highlighting"
    echo "  - fzf (模糊搜索)"
    echo ""
    log_info "请执行以下命令启动 zsh："
    echo "  exec zsh"
    echo ""
}

main "$@"
