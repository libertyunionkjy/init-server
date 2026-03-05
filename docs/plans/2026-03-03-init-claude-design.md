# init-claude.sh 设计文档

> 日期：2026-03-03
> 状态：已批准

## 概述

一个单文件 Shell 脚本，用于在新服务器上一键配置 Claude Code 开发环境。支持多 Linux 发行版，交互式收集敏感信息，幂等可重复执行。

## 需求

- 安装 Node.js（通过 nvm）、npm、npx
- 安装 tmux
- 安装 Claude Code CLI（npm 全局安装）
- 配置 API 环境（第三方代理/官方，支持多种 base URL）
- 配置 Claude settings（agent teams + tmux 模式）
- 同步全局 CLAUDE.md 文件
- **敏感信息不硬编码在脚本中**
- **兼容多种 Linux 发行版**（Ubuntu/Debian/CentOS/Fedora/Alpine/Arch）

## 执行方式

```bash
# 从远程下载执行
curl -fsSL <URL>/init-claude.sh | bash

# 本地执行
chmod +x init-claude.sh && ./init-claude.sh

# 带参数
./init-claude.sh --skip-node --skip-tmux --api-preset anthropic
```

## 执行流程

### 阶段 1：环境检测

- 读取 `/etc/os-release` 获取发行版 ID
- 映射包管理器：ubuntu/debian→apt, centos/rhel→yum/dnf, fedora→dnf, alpine→apk, arch→pacman
- 检测已安装组件（`command -v node/npm/tmux/claude`），已存在则跳过
- 不支持的发行版：打印警告，跳过自动安装步骤，继续执行配置阶段

### 阶段 2：基础依赖安装

**Node.js：**
- 通过 nvm 安装，不依赖系统包管理器的 Node 版本
- 安装 nvm → nvm install --lts → 配置 shell profile 加载 nvm

**tmux：**
- 使用系统包管理器安装（apt/yum/dnf/apk/pacman）

### 阶段 3：Claude Code 安装

```bash
npm install -g @anthropic-ai/claude-code
```

安装后验证：`claude --version`

### 阶段 4：API 环境配置（交互式）

交互式菜单：

```
? 选择 API 配置方式：
  [1] Anthropic 官方 API（需输入 API Key）
  [2] 自定义（手动输入 base URL + API Key + 可选 Headers）
  [3] 跳过（稍后手动配置）
```

写入 shell profile（~/.bashrc 或 ~/.zshrc），使用标记注释包裹：

```bash
# ---- Claude Code API Config (managed by init-claude.sh) ----
export ANTHROPIC_BASE_URL="..."
export ANTHROPIC_API_KEY="..."
export ANTHROPIC_CUSTOM_HEADERS="..."
export ANTHROPIC_MODEL="Claude-Opus-4.6"
export ANTHROPIC_DEFAULT_SONNET_MODEL="Claude-Sonnet-4.6"
export ANTHROPIC_DEFAULT_OPUS_MODEL="Claude-Opus-4.6"
export ANTHROPIC_DEFAULT_HAIKU_MODEL="Claude-Haiku-4.5"
export CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1
# ---- End Claude Code API Config ----
```

幂等：如果已存在旧配置块，先移除再写入。

### 阶段 5：Claude 配置文件部署

**settings.json（~/.claude/settings.json）：**

合并写入以下字段（保留用户已有设置）：

```json
{
  "env": {
    "CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS": "1"
  },
  "teammateMode": "tmux"
}
```

**CLAUDE.md 同步：**
- 从脚本内嵌的 heredoc 模板写入 ~/.claude/CLAUDE.md
- 目标已存在时询问是否覆盖（备份后覆盖）

## 命令行参数

| 参数 | 作用 |
|------|------|
| `--skip-node` | 跳过 Node.js 安装 |
| `--skip-tmux` | 跳过 tmux 安装 |
| `--skip-claude` | 跳过 Claude CLI 安装 |
| `--skip-api` | 跳过 API 配置 |
| `--skip-settings` | 跳过 settings/CLAUDE.md 部署 |
| `--non-interactive` | 非交互模式，所有值从环境变量读取 |
| `--api-preset <name>` | 直接使用预设（如 `anthropic`） |

## 错误处理

| 场景 | 处理方式 |
|------|---------|
| 网络不可用 | 提示检查网络/代理，退出并给出手动安装建议 |
| 包管理器安装失败 | 打印具体错误，跳过当前步骤继续后续 |
| nvm 安装失败 | 回退提示使用系统包管理器安装 Node |
| npm install 失败 | 提示检查 Node 版本和网络 |
| 无 root/sudo 权限 | 检测并提示需要 sudo |
| settings.json 合并冲突 | 备份原文件为 .bak，再写入新配置 |

## 日志输出

彩色前缀标识状态：

```
[INFO]  检测系统: Ubuntu 22.04 (apt)
[OK]    Node.js v22.x 已安装，跳过
[INST]  安装 tmux...
[OK]    tmux 安装成功
[INST]  安装 Claude Code...
[OK]    Claude Code v1.x.x 安装成功
[CONF]  配置 API 环境...
[OK]    API 配置写入 ~/.zshrc
[OK]    settings.json 已更新
[DONE]  全部完成！请执行 source ~/.zshrc 或重新登录
```

## 项目文件结构

```
init-server/
├── init-claude.sh              # 主脚本（单文件可独立运行）
├── templates/
│   ├── CLAUDE.md               # 全局 CLAUDE.md 模板（开发参考用）
│   └── settings.json           # Claude settings 模板（开发参考用）
└── docs/
    └── plans/
        └── 2026-03-03-init-claude-design.md
```

脚本目标：**单文件可独立运行**。templates/ 目录内容以 heredoc 形式内嵌到脚本中，`curl | bash` 一键完成。

## 测试方案

使用 Docker 容器模拟干净的服务器环境，覆盖多发行版和多场景。

### 测试矩阵

| 发行版 | 镜像 | 包管理器 |
|--------|------|---------|
| Ubuntu 22.04 | `ubuntu:22.04` | apt |
| Debian 12 | `debian:12` | apt |
| CentOS Stream 9 | `centos:stream9` | dnf |
| Fedora 40 | `fedora:40` | dnf |
| Alpine 3.19 | `alpine:3.19` | apk |

### 测试场景

1. **全新安装测试** — 干净容器中完整执行脚本，验证所有组件安装成功
2. **幂等性测试** — 同一容器中执行两次，验证第二次全部跳过且无报错
3. **跳过参数测试** — 测试 `--skip-*` 参数是否正确跳过对应步骤
4. **非交互模式测试** — 通过环境变量预传入配置，`--non-interactive` 执行
5. **已有配置合并测试** — 预置 settings.json，验证合并而非覆盖

### 测试执行方式

```bash
# 手动测试单个发行版
docker run -it --rm -v $(pwd):/workspace ubuntu:22.04 bash /workspace/init-claude.sh

# 自动化测试（test.sh 脚本批量跑所有发行版）
./test.sh
```

### test.sh 自动化脚本

遍历测试矩阵中的所有镜像，在每个容器中执行脚本，检查退出码和关键组件是否存在。输出汇总报告。

### 项目文件结构（更新）

```
init-server/
├── init-claude.sh              # 主脚本（单文件可独立运行）
├── test.sh                     # Docker 自动化测试脚本
├── templates/
│   ├── CLAUDE.md               # 全局 CLAUDE.md 模板（开发参考用）
│   └── settings.json           # Claude settings 模板（开发参考用）
└── docs/
    └── plans/
        └── 2026-03-03-init-claude-design.md
```

## 敏感信息处理原则

- 脚本中不硬编码任何 token/key/subscription key
- API Key、Custom Headers 通过交互式提示输入
- 预设配置中 base URL 可内置，但密钥部分留空
- 支持通过环境变量预传入（CI/自动化场景）
