# Xelapse

[English](README.md) | [日本語](README.ja.md)

Xelapse 是一款在 macOS 菜单栏中按项目记录工作时间的应用。

## 截图

<img src="Documentation/Images/en/dashboard.png" alt="显示每月工作时长的仪表盘" width="720">

<img src="Documentation/Images/en/menu-bar.png" alt="用于选择项目并开始计时的菜单栏窗口" width="378">

- 需要 macOS 14 或更高版本
- 所有数据均存储在本机

## 主要功能

- 从菜单栏开始或停止计时，支持同时记录多个项目，也可从过去的时间开始记录。
- 在一段时间没有操作后自动停止计时，并从记录中排除空闲时间。
- 为记录添加工作内容，并可在列表或月度时间线中进行编辑。
- 查看每月工作时长，并将报告导出为 CSV 文件。
- 管理项目，以及设置空闲检测、登录时启动、显示语言等偏好。
- 将所有项目、记录、工作内容和设置备份到单个文件，并可从该文件恢复。

## 隐私

记录只保存在您的 Mac 上，绝不会发送到其他位置。空闲检测不会获取您的输入内容，只会检查距离上次键盘或鼠标操作所经过的时间。无需授予辅助功能或输入监控权限。

## 安装

从[最新版本](https://github.com/HappyOnigiri/Xelapse/releases/latest)下载 `Xelapse-vX.Y.Z.zip`，解压后将 `Xelapse.app` 移到 `/Applications`。

本应用使用 ad-hoc 签名，且未经过 Apple 公证。首次打开时，macOS 可能会因为无法验证开发者而阻止应用运行。尝试打开应用后，请前往**系统设置 > 隐私与安全性**，向下滚动到“安全性”，然后点按**仍要打开**。详情请参阅 [Apple 关于打开来自身份不明开发者的 Mac App 的说明](https://support.apple.com/zh-cn/guide/mac-help/mh40616/mac)。

### 从源代码构建

从源代码构建需要 Xcode 和 XcodeGen。使用 Homebrew 安装 XcodeGen：

```sh
brew install xcodegen
```

克隆仓库，并将应用构建到 `/Applications`：

```sh
git clone https://github.com/HappyOnigiri/Xelapse.git
cd Xelapse
make install
```

`make install` 会替换 `/Applications/Xelapse.app` 中已有的应用，并在 `~/.local/bin/xelapse` 创建用于命令行的包装脚本。如需使用其他目录，请指定 `BIN_DIR`，例如 `make install BIN_DIR="$HOME/bin"`。

### 命令行界面

应用本体也可以作为只读命令运行，以 JSON 格式输出数据（`xelapse daily-csv` 输出 CSV）。它读取与应用相同的数据，不会修改数据，也不会停止正在运行的计时器。

如果是通过 zip 安装的，请自行创建包装脚本。`rm -f` 会先删除已有的 `~/.local/bin/xelapse`，如果该文件不是 Xelapse 的，请事先将其移到别处。

```sh
mkdir -p ~/.local/bin
rm -f ~/.local/bin/xelapse
cat > ~/.local/bin/xelapse <<'EOF'
#!/bin/sh
# Xelapse CLI wrapper
exec "/Applications/Xelapse.app/Contents/MacOS/Xelapse" "$@"
EOF
chmod +x ~/.local/bin/xelapse
```

请使用脚本而不是符号链接：通过链接启动时，应用找不到自身的包（`Bundle.main`），也无法读取应用的设置，因此 `xelapse status` 中的 `lastHeartbeat` 会为 null，`xelapse daily-csv` 的标题行也无法正确输出。

| 命令 | 输出 |
| --- | --- |
| `xelapse projects` | 所有项目 |
| `xelapse status` | 正在运行的计时器及其开始时间 |
| `xelapse logs [--from YYYY-MM-DD] [--to YYYY-MM-DD]` | 日期范围内的记录（默认为今天） |
| `xelapse report [--from YYYY-MM-DD] [--to YYYY-MM-DD]` | 按项目和工作内容统计的总时间 |
| `xelapse daily-csv [--from YYYY-MM-DD] [--to YYYY-MM-DD] [--project NAME\|UUID]` | 按日期统计的时长和工作内容 CSV（与仪表盘的“按日期导出 CSV”内容相同） |
| `xelapse doctor` | 命令读取的数据存储位置 |

如需将 CSV 保存为文件，请重定向输出，例如 `xelapse daily-csv --from 2025-01-01 --to 2025-01-31 > daily.csv`。

日期按日本标准时间解释。运行 `xelapse help` 可查看输出字段、默认值和退出码。

## 参与贡献

请通过 [Issues](https://github.com/HappyOnigiri/Xelapse/issues) 报告问题或提出功能建议，并通过 Pull Request 提交更改。

创建 Pull Request 前，请安装 SwiftLint 并确认 `make ci` 成功：

```sh
brew install swiftlint
make ci
```

## 许可证

本项目基于 [MIT License](LICENSE) 发布。
