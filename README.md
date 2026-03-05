# init-server

新服务器一键初始化工具集。

## 脚本一览

| 脚本 | 功能 |
|------|------|
| `init-claude.sh` | 一键配置 Claude Code 开发环境 |
| `init-zsh.sh` | 一键配置 Oh My Zsh 终端环境 |
| `init-tmux.sh` | 一键配置 tmux 及插件 |

---

## init-claude.sh

在新服务器上一键配置 [Claude Code](https://docs.anthropic.com/en/docs/claude-code) 开发环境。

### 功能

- **环境检测** — 自动识别 Linux 发行版与包管理器
- **Node.js 安装** — 通过 nvm 安装 LTS 版本
- **tmux 安装** — 通过系统包管理器安装
- **Claude Code 安装** — 通过 npm 全局安装 `@anthropic-ai/claude-code`
- **API 配置** — 交互式菜单 / 预设 / 非交互模式，写入 shell profile
- **配置文件部署** — `settings.json` 智能合并 + `CLAUDE.md` 模板部署
- **幂等执行** — 已安装组件自动跳过，配置块自动替换

### 支持的发行版

| 发行版 | 包管理器 |
|--------|----------|
| Ubuntu / Debian / Linux Mint / Pop!_OS | apt |
| CentOS / RHEL / Rocky / AlmaLinux | dnf / yum |
| Fedora | dnf |
| Alpine | apk |
| Arch / Manjaro | pacman |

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

### 命令行参数

```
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
```

### 执行阶段

脚本按以下阶段顺序执行，每个阶段可通过 `--skip-*` 参数独立跳过：

```
1. 环境检测      → OS 发行版、包管理器、shell profile、sudo 状态
2. Node.js 安装  → curl → nvm → Node.js LTS
3. tmux 安装     → 系统包管理器
4. Claude Code   → npm install -g @anthropic-ai/claude-code
5. API 配置      → 写入 shell profile（支持 Anthropic / 自定义）
6. 配置文件部署  → ~/.claude/settings.json + ~/.claude/CLAUDE.md
```

### API 配置方式

#### 交互式（默认）

运行脚本后会显示菜单，选择 API 提供商并输入密钥：

```
请选择 API 配置方式：
  [1] Anthropic 官方 API（需输入 API Key）
  [2] 自定义（手动输入 base URL + API Key + 可选 Headers）
  [3] 跳过（稍后手动配置）
```

#### 预设模式

```bash
bash init-claude.sh --api-preset anthropic     # 仅需输入 API Key
```

#### 非交互模式

适用于自动化部署场景，从环境变量读取配置：

```bash
export ANTHROPIC_BASE_URL="..."
export ANTHROPIC_API_KEY="..."
export ANTHROPIC_CUSTOM_HEADERS="..."  # 可选
bash init-claude.sh --non-interactive
```

### settings.json 合并策略

- **有 jq** — 新配置与现有 `~/.claude/settings.json` 深度合并，原文件备份为 `.bak`
- **无 jq** — 备份原文件后覆盖写入

默认写入的配置：

```json
{
  "env": {
    "CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS": "1"
  },
  "teammateMode": "tmux"
}
```

---

## init-zsh.sh

一键安装并配置 Oh My Zsh 终端环境，包括 zsh、oh-my-zsh、常用插件和 fzf。

### 功能

- **zsh 安装** — 安装 zsh 并设为默认 shell
- **Oh My Zsh 安装** — 非交互式安装，自动处理依赖
- **插件安装** — autojump、zsh-autosuggestions、zsh-syntax-highlighting
- **fzf 安装** — 模糊搜索工具，支持命令行快捷键绑定
- **主题配置** — 默认 ys 主题，可通过 `--theme` 自定义
- **幂等执行** — 已安装组件自动跳过，.zshrc 修改前自动备份

### 快速开始

```bash
# 全流程交互式安装
bash init-zsh.sh

# 全自动安装
bash init-zsh.sh --non-interactive

# 指定主题
bash init-zsh.sh --theme agnoster
```

### 命令行参数

```
用法: init-zsh.sh [选项]

选项:
  --skip-zsh          跳过 zsh 安装
  --skip-omz          跳过 Oh My Zsh 安装
  --skip-plugins      跳过插件安装
  --skip-fzf          跳过 fzf 安装
  --skip-theme        跳过主题配置
  --non-interactive   非交互模式
  --theme NAME        设置主题 (默认: ys)
  -h, --help          显示帮助信息
```

### 执行阶段

```
1. zsh 安装        → 安装 zsh + 设为默认 shell
2. Oh My Zsh 安装  → 非交互式安装 oh-my-zsh
3. 插件安装        → autojump, zsh-autosuggestions, zsh-syntax-highlighting
4. fzf 安装        → git clone + install
5. 配置 .zshrc     → 主题、插件列表、fzf source
```

---

## init-tmux.sh

一键安装 tmux 并配置 TPM 插件管理器和常用插件。

### 功能

- **tmux 安装** — 通过系统包管理器安装
- **配置部署** — 从 `templates/.tmux.conf` 部署配置（Ctrl+a 前缀、鼠标模式、vi 按键）
- **TPM 安装** — 自动安装 Tmux Plugin Manager
- **插件安装** — tmux-sensible、tmux-resurrect、tmux-continuum、tmux-yank
- **幂等执行** — 已安装组件自动跳过，配置文件覆盖前自动备份

### 快速开始

```bash
# 全流程安装
bash init-tmux.sh

# 全自动安装
bash init-tmux.sh --non-interactive

# 仅配置（tmux 已安装）
bash init-tmux.sh --skip-tmux
```

### 命令行参数

```
用法: init-tmux.sh [选项]

选项:
  --skip-tmux         跳过 tmux 安装
  --skip-config       跳过 .tmux.conf 部署
  --skip-tpm          跳过 TPM 安装
  --skip-plugins      跳过插件安装
  --non-interactive   非交互模式
  -h, --help          显示帮助信息
```

### 执行阶段

```
1. tmux 安装       → 系统包管理器
2. 部署配置        → templates/.tmux.conf → ~/.tmux.conf
3. 安装 TPM        → git clone tmux-plugins/tpm
4. 安装插件        → TPM bin/install_plugins
```

### 快捷键

| 按键 | 功能 |
|------|------|
| `Ctrl+a` | 前缀键（替代 `Ctrl+b`） |
| `Ctrl+a I` | 安装插件 |
| `Ctrl+a r` | 重载配置 |
| 鼠标拖选 | 选中并复制，不跳到底部 |

---

## 支持的发行版（通用）

| 发行版 | 包管理器 |
|--------|----------|
| Ubuntu / Debian / Linux Mint / Pop!_OS | apt |
| CentOS / RHEL / Rocky / AlmaLinux | dnf / yum |
| Fedora | dnf |
| Alpine | apk |
| Arch / Manjaro | pacman |

## 测试

提供 Docker 自动化测试脚本，覆盖多发行版全新安装、跳过参数和幂等性场景：

```bash
# 需要 Docker 环境
./test.sh
```

测试矩阵：Ubuntu 22.04、Debian 12、Fedora 40、Alpine 3.19。

所有脚本均纳入测试覆盖。

## 项目结构

```
.
├── init-claude.sh          # Claude Code 环境配置脚本
├── init-zsh.sh             # Oh My Zsh 终端环境配置脚本
├── init-tmux.sh            # tmux 配置脚本
├── test.sh                 # Docker 自动化测试
├── templates/              # 配置/模板文件（脚本运行时的实际数据源）
│   ├── CLAUDE.md           # ~/.claude/CLAUDE.md 部署模板
│   ├── settings.json       # ~/.claude/settings.json 部署模板
│   └── .tmux.conf          # ~/.tmux.conf 部署模板
└── docs/
    └── plans/              # 设计文档与实施计划
```

## License

MIT
