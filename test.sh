#!/usr/bin/env bash
set -euo pipefail

# ============================================================
# test.sh — Docker 自动化测试 init-claude.sh & init-zsh.sh & init-tmux.sh
# 支持并行执行，大幅缩短测试时间
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

# 测试矩阵
IMAGES=(
    "ubuntu:22.04"
    "debian:12"
    "fedora:40"
    "alpine:3.19"
)

# 临时目录存放每个测试结果
RESULTS_DIR=$(mktemp -d)
trap 'rm -rf "$RESULTS_DIR"' EXIT

# 测试计数器（原子文件）
TEST_INDEX=0

# 注册一个测试（写入结果文件，支持并行）
run_test() {
    local image="$1"
    local test_name="$2"
    local cmd="$3"
    local label="[$image] $test_name"

    ((TEST_INDEX++)) || true
    local idx="$TEST_INDEX"
    local result_file="$RESULTS_DIR/$idx"

    (
        local output
        # Alpine 没有预装 bash，需先安装
        local pre_cmd=""
        if [[ "$image" == alpine:* ]]; then
            pre_cmd="apk add --quiet bash && "
        fi

        if output=$(docker run --rm \
            -v "$SCRIPT_DIR:/workspace:ro" \
            "$image" \
            sh -c "${pre_cmd}cd /workspace && $cmd" 2>&1); then
            echo "PASS|$label" > "$result_file"
        else
            local tail_output
            tail_output=$(echo "$output" | tail -5)
            echo "FAIL|$label|$tail_output" > "$result_file"
        fi
    ) &
}

# 等待所有后台测试完成，汇总并打印结果
wait_and_report() {
    wait

    local pass=0
    local fail=0

    for f in $(ls "$RESULTS_DIR"/ | sort -n); do
        local line
        line=$(cat "$RESULTS_DIR/$f")
        local status="${line%%|*}"
        local rest="${line#*|}"

        if [[ "$status" == "PASS" ]]; then
            local label="$rest"
            echo -e "  测试: $label ... ${GREEN}PASS${NC}"
            ((pass++)) || true
        else
            local label="${rest%%|*}"
            local output="${rest#*|}"
            echo -e "  测试: $label ... ${RED}FAIL${NC}"
            echo "    输出: $output"
            ((fail++)) || true
        fi
    done

    # 清理结果文件，为下一批测试准备
    rm -f "$RESULTS_DIR"/*
    TEST_INDEX=0

    # 返回 pass/fail 计数（通过全局变量累加）
    TOTAL_PASS=$((TOTAL_PASS + pass))
    TOTAL_FAIL=$((TOTAL_FAIL + fail))
}

TOTAL_PASS=0
TOTAL_FAIL=0

echo "===== init-server 自动化测试 ====="
echo ""

# 检查 Docker
if ! command -v docker &>/dev/null; then
    echo -e "${RED}错误: 未安装 Docker${NC}"
    exit 1
fi

# ============================================================
# init-claude.sh 测试
# ============================================================
echo -e "${CYAN}====== init-claude.sh 测试 ======${NC}"
echo ""

# 全新安装测试（并行跑多个发行版）
# Alpine 跳过：nvm 在 musl libc 上需要源码编译 Node.js，依赖 python/make/g++，不适合最小化容器
echo "--- 全新安装测试 ---"
for img in "${IMAGES[@]}"; do
    if [[ "$img" == alpine:* ]]; then
        echo -e "  测试: [$img] 全新安装 ... ${YELLOW}SKIP${NC} (Alpine 不支持 nvm 预编译)"
        continue
    fi
    run_test "$img" "全新安装" \
        "bash init-claude.sh --non-interactive --skip-api --skip-settings"
done
wait_and_report

echo ""

# 跳过参数测试（并行）
echo "--- 跳过参数测试 ---"
run_test "ubuntu:22.04" "skip-node" \
    "bash init-claude.sh --non-interactive --skip-api --skip-settings --skip-node --skip-claude"
run_test "ubuntu:22.04" "skip-tmux" \
    "bash init-claude.sh --non-interactive --skip-api --skip-settings --skip-tmux"
run_test "ubuntu:22.04" "skip-claude" \
    "bash init-claude.sh --non-interactive --skip-api --skip-settings --skip-claude"
run_test "ubuntu:22.04" "skip-all" \
    "bash init-claude.sh --non-interactive --skip-api --skip-settings --skip-node --skip-tmux --skip-claude"
wait_and_report

echo ""

# 幂等性测试
echo "--- 幂等性测试 ---"
run_test "ubuntu:22.04" "幂等性" \
    "bash init-claude.sh --non-interactive --skip-api --skip-settings && bash init-claude.sh --non-interactive --skip-api --skip-settings"
wait_and_report

echo ""

# ============================================================
# init-zsh.sh 测试
# ============================================================
echo -e "${CYAN}====== init-zsh.sh 测试 ======${NC}"
echo ""

# 全新安装测试（并行跑 4 个发行版）
echo "--- 全新安装测试 ---"
for img in "${IMAGES[@]}"; do
    run_test "$img" "全新安装" \
        "bash init-zsh.sh --non-interactive"
done
wait_and_report

echo ""

# 跳过参数测试（并行）
echo "--- 跳过参数测试 ---"
run_test "ubuntu:22.04" "skip-zsh" \
    "bash init-zsh.sh --non-interactive --skip-zsh --skip-omz --skip-plugins --skip-fzf --skip-theme"
run_test "ubuntu:22.04" "skip-omz" \
    "bash init-zsh.sh --non-interactive --skip-omz --skip-plugins --skip-fzf --skip-theme"
run_test "ubuntu:22.04" "skip-plugins" \
    "bash init-zsh.sh --non-interactive --skip-plugins"
run_test "ubuntu:22.04" "skip-fzf" \
    "bash init-zsh.sh --non-interactive --skip-fzf"
wait_and_report

echo ""

# 主题参数测试
echo "--- 主题参数测试 ---"
run_test "ubuntu:22.04" "theme-agnoster" \
    "bash init-zsh.sh --non-interactive --skip-plugins --skip-fzf --theme agnoster && grep -q 'ZSH_THEME=\"agnoster\"' ~/.zshrc"
wait_and_report

echo ""

# 幂等性测试
echo "--- 幂等性测试 ---"
run_test "ubuntu:22.04" "幂等性" \
    "bash init-zsh.sh --non-interactive && bash init-zsh.sh --non-interactive"
wait_and_report

echo ""

# ============================================================
# init-tmux.sh 测试
# ============================================================
echo -e "${CYAN}====== init-tmux.sh 测试 ======${NC}"
echo ""

# 全新安装测试（并行跑 4 个发行版）
echo "--- 全新安装测试 ---"
for img in "${IMAGES[@]}"; do
    run_test "$img" "全新安装" \
        "bash init-tmux.sh --non-interactive"
done
wait_and_report

echo ""

# 跳过参数测试（并行）
echo "--- 跳过参数测试 ---"
run_test "ubuntu:22.04" "skip-tmux" \
    "bash init-tmux.sh --non-interactive --skip-tmux"
run_test "ubuntu:22.04" "skip-config" \
    "bash init-tmux.sh --non-interactive --skip-config"
run_test "ubuntu:22.04" "skip-tpm" \
    "bash init-tmux.sh --non-interactive --skip-tpm"
run_test "ubuntu:22.04" "skip-plugins" \
    "bash init-tmux.sh --non-interactive --skip-plugins"
run_test "ubuntu:22.04" "skip-all" \
    "bash init-tmux.sh --non-interactive --skip-tmux --skip-config --skip-tpm --skip-plugins"
wait_and_report

echo ""

# 配置部署测试
echo "--- 配置部署测试 ---"
run_test "ubuntu:22.04" "config-deploy" \
    "bash init-tmux.sh --non-interactive --skip-tpm --skip-plugins && grep -q 'prefix C-a' ~/.tmux.conf"
wait_and_report

echo ""

# 幂等性测试
echo "--- 幂等性测试 ---"
run_test "ubuntu:22.04" "幂等性" \
    "bash init-tmux.sh --non-interactive && bash init-tmux.sh --non-interactive"
wait_and_report

echo ""

# ============================================================
# 汇总
# ============================================================
echo "===== 测试汇总 ====="
echo -e "  通过: ${GREEN}$TOTAL_PASS${NC}"
echo -e "  失败: ${RED}$TOTAL_FAIL${NC}"
echo ""

if [[ $TOTAL_FAIL -gt 0 ]]; then
    exit 1
fi
