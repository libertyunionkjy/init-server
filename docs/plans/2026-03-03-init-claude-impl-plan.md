# init-claude.sh 实施计划

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** 创建一个单文件 Shell 脚本，在新服务器上一键配置 Claude Code 开发环境。

**Architecture:** 单个 `init-claude.sh` 脚本，按阶段顺序执行：环境检测 → 依赖安装 → Claude 安装 → API 配置 → 配置文件部署。每个阶段封装为独立函数，通过命令行参数控制跳过。敏感信息交互式收集，不硬编码。

**Tech Stack:** Bash（POSIX 兼容）、nvm、npm、jq（可选，用于 JSON 合并）、Docker（测试）

**Design Doc:** `docs/plans/2026-03-03-init-claude-design.md`

---

### Task 1: 脚本骨架 — 参数解析 + 日志工具函数

**Files:**
- Create: `init-claude.sh`

**Step 1: 创建脚本骨架，包含日志函数和参数解析**

```bash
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

# --- 主入口（占位，后续 Task 填充） ---
main() {
    echo ""
    log_info "===== init-claude.sh 开始执行 ====="
    echo ""

    parse_args "$@"

    # 阶段占位
    log_done "全部完成！"
}

main "$@"
```

**Step 2: 赋予执行权限并验证参数解析**

Run: `chmod +x init-claude.sh && bash init-claude.sh --help`
Expected: 显示帮助信息并退出

Run: `bash init-claude.sh --skip-node --skip-tmux`
Expected: 显示 "[DONE] 全部完成！" 无报错

Run: `bash init-claude.sh --unknown-flag`
Expected: 显示 "[ERR] 未知参数" 并退出

---

### Task 2: 环境检测 — OS 发行版 + 包管理器 + 已安装组件

**Files:**
- Modify: `init-claude.sh`

**Step 1: 在 `main()` 函数之前添加环境检测函数**

```bash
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
```

**Step 2: 在 `main()` 中调用 `detect_environment`**

在 `parse_args "$@"` 之后添加：

```bash
    detect_environment
```

**Step 3: 测试环境检测**

Run: `bash init-claude.sh`
Expected: 输出当前系统信息，如 `[OK] 系统: ubuntu 22.04 (apt)` 和 shell profile 路径

Run (Docker): `docker run --rm -v $(pwd):/w alpine:3.19 sh /w/init-claude.sh`
Expected: 输出 `[OK] 系统: alpine 3.19 (apk)`

---

### Task 3: 基础依赖安装 — Node.js (nvm) + tmux

**Files:**
- Modify: `init-claude.sh`

**Step 1: 添加包管理器安装辅助函数**

```bash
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
```

**Step 2: 添加 Node.js 安装函数（通过 nvm）**

```bash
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

    # 加载 nvm
    # shellcheck source=/dev/null
    [[ -s "$NVM_DIR/nvm.sh" ]] && source "$NVM_DIR/nvm.sh"

    # 安装 LTS 版本
    nvm install --lts || {
        log_err "Node.js 安装失败"
        return 1
    }
    nvm use --lts
    nvm alias default 'lts/*'

    log_ok "Node.js $(node --version) 安装成功"
}
```

**Step 3: 添加 tmux 安装函数**

```bash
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
```

**Step 4: 在 `main()` 中调用**

```bash
    install_node
    install_tmux
```

**Step 5: 测试**

Run: `bash init-claude.sh --skip-node --skip-tmux`
Expected: 两条 `[WARN] 跳过...` 日志

Run: `bash init-claude.sh`（本机已有 node 和 tmux 的情况）
Expected: `[OK] Node.js vXX 已安装，跳过` 和 `[OK] tmux 已安装，跳过`

Run (Docker, 干净环境):
```bash
docker run --rm -v $(pwd):/w ubuntu:22.04 bash /w/init-claude.sh --skip-api --skip-settings --skip-claude
```
Expected: nvm 安装成功 + Node.js 安装成功 + tmux 安装成功

---

### Task 4: Claude Code CLI 安装

**Files:**
- Modify: `init-claude.sh`

**Step 1: 添加 Claude Code 安装函数**

```bash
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
        # 尝试加载 nvm
        export NVM_DIR="${NVM_DIR:-$HOME/.nvm}"
        # shellcheck source=/dev/null
        [[ -s "$NVM_DIR/nvm.sh" ]] && source "$NVM_DIR/nvm.sh"

        if ! command -v npm &>/dev/null; then
            log_err "npm 未找到，请先安装 Node.js"
            return 1
        fi
    fi

    log_inst "安装 Claude Code..."
    npm install -g @anthropic-ai/claude-code || {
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
```

**Step 2: 在 `main()` 中调用**

```bash
    install_claude
```

**Step 3: 测试**

Run: `bash init-claude.sh --skip-claude`
Expected: `[WARN] 跳过 Claude Code 安装`

Run: `bash init-claude.sh --skip-api --skip-settings`（本机已有 claude）
Expected: `[OK] Claude Code xxx 已安装，跳过`

---

### Task 5: API 环境配置 — 交互式 + 预设 + 非交互

**Files:**
- Modify: `init-claude.sh`

**Step 1: 添加 shell profile 配置块管理函数**

```bash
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
```

**Step 2: 添加 API 配置主函数**

```bash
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
        3|custom)
            read -rp "请输入 ANTHROPIC_BASE_URL: " base_url
            read -rsp "请输入 ANTHROPIC_API_KEY: " api_key
            echo ""
            read -rp "请输入 ANTHROPIC_CUSTOM_HEADERS (可选，直接回车跳过): " custom_headers
            ;;
        4|skip)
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
```

**Step 3: 在 `main()` 中调用**

```bash
    configure_api
```

**Step 4: 测试**

Run: `bash init-claude.sh --skip-node --skip-tmux --skip-claude --skip-settings --api-preset anthropic`
Expected: 提示输入 API Key，写入 shell profile

Run: `bash init-claude.sh --skip-node --skip-tmux --skip-claude --skip-settings --skip-api`
Expected: `[WARN] 跳过 API 配置`

Run (幂等): 执行两次带 `--api-preset anthropic`，检查 profile 中只有一个配置块
Expected: `grep -c "Claude Code API Config" ~/.bashrc` 返回 1（而非 2）

---

### Task 6: Claude 配置文件部署 — settings.json + CLAUDE.md

**Files:**
- Modify: `init-claude.sh`

**Step 1: 添加 settings.json 合并函数**

```bash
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
    local new_settings
    new_settings=$(cat <<'JSON'
{
  "env": {
    "CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS": "1"
  },
  "teammateMode": "tmux"
}
JSON
    )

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
```

**Step 2: 添加 CLAUDE.md 同步函数**

```bash
deploy_claude_md() {
    if [[ "$SKIP_SETTINGS" == true ]]; then
        return 0
    fi

    local claude_dir="$HOME/.claude"
    local target="$claude_dir/CLAUDE.md"

    # 内嵌默认模板（用户可替换此处内容）
    local template
    template=$(cat <<'TEMPLATE'
Always respond in Chinese-simplified
TEMPLATE
    )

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
```

**Step 3: 在 `main()` 中调用**

```bash
    deploy_settings
    deploy_claude_md
```

**Step 4: 测试**

Run: `bash init-claude.sh --skip-node --skip-tmux --skip-claude --skip-api`
Expected: 创建 `~/.claude/settings.json` 和 `~/.claude/CLAUDE.md`

Run: 检查 settings.json 内容
```bash
cat ~/.claude/settings.json
```
Expected: 包含 `teammateMode` 和 `CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS`

---

### Task 7: 组装 main() 主流程 + 完成提示

**Files:**
- Modify: `init-claude.sh`

**Step 1: 完善 `main()` 函数**

```bash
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
```

**Step 2: 本地完整运行测试**

Run: `bash init-claude.sh --skip-api`（避免修改现有 API 配置）
Expected: 所有已安装组件显示跳过，配置文件正确生成，结尾显示完成提示

---

### Task 8: Docker 自动化测试脚本

**Files:**
- Create: `test.sh`

**Step 1: 创建测试脚本**

```bash
#!/usr/bin/env bash
set -euo pipefail

# ============================================================
# test.sh — Docker 自动化测试 init-claude.sh
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SCRIPT="$SCRIPT_DIR/init-claude.sh"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

PASS=0
FAIL=0
SKIP=0

# 测试矩阵
IMAGES=(
    "ubuntu:22.04"
    "debian:12"
    "fedora:40"
    "alpine:3.19"
)

run_test() {
    local image="$1"
    local test_name="$2"
    local extra_args="$3"
    local label="[$image] $test_name"

    echo -n "  测试: $label ... "

    # 构建 Docker 命令 — 非交互模式，跳过 API（需要交互输入）
    local output
    if output=$(docker run --rm \
        -v "$SCRIPT_DIR:/workspace:ro" \
        "$image" \
        bash -c "cd /workspace && bash init-claude.sh --non-interactive --skip-api --skip-settings $extra_args" 2>&1); then
        echo -e "${GREEN}PASS${NC}"
        ((PASS++))
    else
        echo -e "${RED}FAIL${NC}"
        echo "    输出: $(echo "$output" | tail -5)"
        ((FAIL++))
    fi
}

run_idempotent_test() {
    local image="$1"
    local label="[$image] 幂等性测试"

    echo -n "  测试: $label ... "

    local output
    if output=$(docker run --rm \
        -v "$SCRIPT_DIR:/workspace:ro" \
        "$image" \
        bash -c "
            cd /workspace
            bash init-claude.sh --non-interactive --skip-api --skip-settings
            bash init-claude.sh --non-interactive --skip-api --skip-settings
        " 2>&1); then
        echo -e "${GREEN}PASS${NC}"
        ((PASS++))
    else
        echo -e "${RED}FAIL${NC}"
        echo "    输出: $(echo "$output" | tail -5)"
        ((FAIL++))
    fi
}

echo "===== init-claude.sh 自动化测试 ====="
echo ""

# 检查 Docker
if ! command -v docker &>/dev/null; then
    echo -e "${RED}错误: 未安装 Docker${NC}"
    exit 1
fi

# 全新安装测试
echo "--- 全新安装测试 ---"
for img in "${IMAGES[@]}"; do
    run_test "$img" "全新安装" ""
done

echo ""

# 跳过参数测试
echo "--- 跳过参数测试 ---"
run_test "ubuntu:22.04" "skip-node" "--skip-node"
run_test "ubuntu:22.04" "skip-tmux" "--skip-tmux"
run_test "ubuntu:22.04" "skip-claude" "--skip-claude"
run_test "ubuntu:22.04" "skip-all" "--skip-node --skip-tmux --skip-claude"

echo ""

# 幂等性测试
echo "--- 幂等性测试 ---"
run_idempotent_test "ubuntu:22.04"

echo ""

# 汇总
echo "===== 测试汇总 ====="
echo -e "  通过: ${GREEN}$PASS${NC}"
echo -e "  失败: ${RED}$FAIL${NC}"
echo ""

if [[ $FAIL -gt 0 ]]; then
    exit 1
fi
```

**Step 2: 赋予执行权限**

Run: `chmod +x test.sh`

**Step 3: 运行测试**

Run: `./test.sh`
Expected: 所有发行版测试通过，汇总报告无失败项

> 注意：Docker 测试涉及下载镜像和安装包，首次运行较慢（5-10 分钟）。后续运行由于 Docker 缓存会快很多。

---

### Task 9: 创建模板参考文件

**Files:**
- Create: `templates/CLAUDE.md`
- Create: `templates/settings.json`

**Step 1: 创建 CLAUDE.md 模板**

```markdown
Always respond in Chinese-simplified
```

> 此文件仅作开发参考，实际内容以 `init-claude.sh` 中的 heredoc 为准。用户可修改此文件作为自己的模板来源。

**Step 2: 创建 settings.json 模板**

```json
{
  "env": {
    "CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS": "1"
  },
  "teammateMode": "tmux"
}
```

**Step 3: 验证**

Run: `ls templates/`
Expected: 显示 `CLAUDE.md` 和 `settings.json`

---

### 任务依赖关系

```
Task 1 (骨架)
  ↓
Task 2 (环境检测)
  ↓
Task 3 (Node + tmux)
  ↓
Task 4 (Claude CLI)
  ↓
Task 5 (API 配置)
  ↓
Task 6 (配置文件)
  ↓
Task 7 (组装 main)
  ↓
Task 8 (Docker 测试)
  ↓
Task 9 (模板文件)
```

所有任务严格顺序执行，每个任务依赖前一个任务的产出。
