# init-server 项目文档

> 本文档由 AI 架构师自动生成，用于为 Claude Code 提供项目上下文。
> 生成时间：2026-03-04 17:12:12

## 项目愿景

init-server 是一个**服务器初始化工具集项目**，提供多个独立脚本在全新 Linux 服务器上一键配置各类开发环境。

## 技术栈概览

| 维度 | 技术选型 |
|------|----------|
| 主要语言 | Bash (Shell Script) |
| 运行环境 | Linux (多发行版) |
| 包管理器支持 | apt / dnf / yum / apk / pacman |
| 依赖工具 | nvm (Node.js 版本管理)、npm、jq (可选)、git |
| 测试方案 | Docker 容器化自动测试 |
| 测试矩阵 | Ubuntu 22.04、Debian 12、Fedora 40、Alpine 3.19 |
| 工作流工具 | Spec Workflow (.spec-workflow) |

## 文件索引

| 文件路径 | 职责描述 |
|----------|----------|
| `init-claude.sh` | 一键配置 Claude Code 开发环境 |
| `init-zsh.sh` | 一键配置 Oh My Zsh 终端环境 |
| `init-tmux.sh` | 一键配置 tmux 及插件 |
| `test.sh` | Docker 自动化测试脚本，覆盖多发行版和多场景 |
| `README.md` | 项目说明文档 |
| `templates/CLAUDE.md` | ~/.claude/CLAUDE.md 部署模板 |
| `templates/settings.json` | ~/.claude/settings.json 部署模板 |
| `templates/.tmux.conf` | ~/.tmux.conf 部署模板 |
| `docs/plans/` | 设计文档与实施计划 |

## 核心脚本架构 (init-claude.sh)

`init-claude.sh` 按 **5 个阶段** 顺序执行，每个阶段封装为独立函数，可通过 `--skip-*` 参数跳过：

```
阶段 1: detect_environment()  -- OS 发行版检测、包管理器映射、sudo 检测
阶段 2: install_node()        -- 通过 nvm 安装 Node.js LTS
         install_tmux()        -- 通过系统包管理器安装 tmux
阶段 3: install_claude()      -- npm install -g @anthropic-ai/claude-code
阶段 4: configure_api()       -- 交互式 / 预设 / 非交互式 API 密钥配置
阶段 5: deploy_settings()     -- ~/.claude/settings.json 智能合并
         deploy_claude_md()    -- ~/.claude/CLAUDE.md 模板部署
```

### 关键设计特性

- **配置与脚本分离**：所有配置/模板文件存放在 `templates/` 目录，脚本通过相对路径读取，不在脚本中内嵌 heredoc
- **幂等执行**：已安装组件自动跳过，配置块通过标记注释实现幂等替换
- **多发行版兼容**：通过 `pkg_install()` 辅助函数统一 apt/dnf/yum/apk/pacman 调用
- **敏感信息安全**：API Key 等信息通过交互式输入或环境变量传入，不硬编码
- **配置块管理**：使用 `CONFIG_MARKER_START/END` 标记在 shell profile 中管理配置段

### 命令行参数

| 参数 | 作用 |
|------|------|
| `--skip-node` | 跳过 Node.js 安装 |
| `--skip-tmux` | 跳过 tmux 安装 |
| `--skip-claude` | 跳过 Claude CLI 安装 |
| `--skip-api` | 跳过 API 环境配置 |
| `--skip-settings` | 跳过 settings/CLAUDE.md 部署 |
| `--non-interactive` | 非交互模式（从环境变量读取配置） |
| `--api-preset NAME` | 使用 API 预设 (`anthropic`) |
| `-h, --help` | 显示帮助信息 |

### API 配置预设

| 预设名 | Base URL | 说明 |
|--------|----------|------|
| `anthropic` | `https://api.anthropic.com` | Anthropic 官方 API |
| `custom` | 用户自定义 | 手动输入全部参数 |

## 运行与开发

### 快速开始

```bash
# 全流程交互式安装
bash init-claude.sh

# 使用 Anthropic 官方 API 预设
bash init-claude.sh --api-preset anthropic

# 非交互模式（从环境变量读取 API 配置）
export ANTHROPIC_BASE_URL="https://api.anthropic.com"
export ANTHROPIC_API_KEY="sk-ant-..."
bash init-claude.sh --non-interactive
```

### 运行测试

```bash
# 需要 Docker 环境
./test.sh
```

测试覆盖场景：
- 全新安装测试（4 个发行版）
- 跳过参数测试（skip-node / skip-tmux / skip-claude / skip-all）
- 幂等性测试（同一容器执行两次）

## 测试策略

- **测试框架**：Docker 容器化测试（`test.sh`）
- **测试矩阵**：Ubuntu 22.04、Debian 12、Fedora 40、Alpine 3.19
- **测试类型**：
  - 全新安装测试（干净容器完整执行）
  - 跳过参数测试（验证 `--skip-*` 参数）
  - 幂等性测试（连续执行两次验证无副作用）
- **测试模式**：所有 Docker 测试使用 `--non-interactive --skip-api --skip-settings` 避免交互

## 编码规范

### Shell 脚本规范

- 脚本头部使用 `#!/usr/bin/env bash` 和 `set -euo pipefail`
- 所有日志输出使用统一的 `log_*` 系列函数（info/ok/warn/err/inst/conf/done）
- 日志带颜色前缀标识（CYAN/GREEN/YELLOW/RED）
- 函数内使用 `local` 声明局部变量
- 支持 `shellcheck` 静态分析（关键位置已加 `# shellcheck source=/dev/null`）
- 中文用户提示信息

### 项目目录约定

```
init-server/
  init-claude.sh          -- Claude Code 环境配置脚本
  init-zsh.sh             -- Oh My Zsh 终端环境配置脚本
  init-tmux.sh            -- tmux 配置脚本
  test.sh                 -- Docker 自动化测试
  templates/              -- 配置/模板文件（脚本运行时的实际数据源）
  docs/plans/             -- 设计文档与实施计划
  .spec-workflow/         -- Spec Workflow 模板（项目管理流程）
```

## 分支与仓库策略

本项目采用**双分支 + 双 remote** 管理：

| 分支 | Remote | 用途 | 说明 |
|------|--------|------|------|
| `main` | `origin` (github-personal) | 公开版本 | 不含内部 API 预设 |
| `enterprise` | `enterprise` (GitHub Enterprise) | 内部版本 | 包含 AMD LLM Gateway 等内部预设 |

### 工作流

- 日常开发在 `main` 分支进行
- `enterprise` 分支通过 `git rebase main` 保持同步
- 推送前检查：`main` 分支禁止包含任何内部链接或 API 地址

## AI 使用指引

- **配置与脚本分离**：所有配置/模板内容放在 `templates/` 目录，脚本通过 `SCRIPT_DIR` 相对路径读取，禁止在脚本中用 heredoc 内嵌配置内容
- 修改脚本时需保证：
  - 幂等性：重复执行不产生副作用
  - 多发行版兼容：不引入特定发行版专有命令
- 修改后应通过 `./test.sh` 验证多发行版兼容性
- 配置块操作需保持 `CONFIG_MARKER_START/END` 标记格式一致
- **`main` 分支安全规则**：禁止提交包含内部域名、内部 API 地址的内容

## 变更记录 (Changelog)

| 时间 | 操作 | 说明 |
|------|------|------|
| 2026-03-05 | 双分支策略 | 拆分 main (公开) / enterprise (内部) 分支 |
| 2026-03-04 17:12:12 | 初始生成 | AI 架构师首次全量扫描，生成项目上下文文档 |
