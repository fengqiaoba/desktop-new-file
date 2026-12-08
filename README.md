# 桌面右键新建文件工具（Desktop New File）

一个轻量、纯原生的 macOS 小工具：在桌面空白处右键，通过 **「新建文件」** 子菜单直接创建常用文档与脚本文件。

## 核心特性

- **原生零依赖**：基于 Swift（主程序）与 Objective-C（Finder Sync 扩展）编写，无需 Xcode 工程，仅需 Apple Command Line Tools 即可直接编译。
- **19 种常用文件类型**：
  - 文本与代码：`TXT`、`RTF`、`Markdown (.md)`、`XML`、`Plist`、`Python (.py)`、`Ruby (.rb)`、`Shell (.sh)`
  - 办公文档：`DOC`、`DOCX`、`XLS`、`XLSX`、`PPT`、`PPTX`、`WPS`、`WPS ET`、`WPS DPS`
  - 设计文档：`Adobe Illustrator (.ai)`、`Adobe Photoshop (.psd)`
- **有效文档内容**：
  - `DOC` / `DPS` / `ET` / `WPS` / `XLS` / `PPT` 优先复用本机 WPS Office 空白模板；
  - `DOCX` / `XLSX` / `PPTX` 在无 WPS 模板时自动生成合法标准 OOXML 文档；
  - `AI` 为空白 PDF 兼容文档，`PSD` 为有效 1×1 像素 RGB 文档。
- **可自定义菜单与行为**：通过顶部菜单栏图标打开设置窗口，自由勾选需要显示的文件类型，并可配置新建后是否自动打开文件（设置保存在 `~/Desktop/.desktop-new-file-settings.json`）。

## 系统要求

- macOS 15.0 或更高版本
- 本地编译需要 Apple Command Line Tools（`xcode-select --install`）

## 目录结构

```text
.
├── Configuration/
│   ├── App-Info.plist          # 主程序 Bundle 配置与版本号
│   ├── Extension-Info.plist    # Finder Sync 扩展配置与版本号
│   └── Extension.entitlements  # 扩展沙盒权限声明
├── Resources/
│   └── FileTypes.json          # 支持的文件类型与图标定义
├── Sources/
│   ├── Shared/Models.swift     # 共享数据模型与配置读写
│   ├── NewFileApp/             # 菜单栏主程序、设置界面与文件生成器
│   └── FinderExtension/        # FinderSync 右键菜单扩展
├── Scripts/
│   ├── build.sh                # 编译并 Ad-hoc 签名输出到 build/桌面右键新建文件工具.app
│   ├── package.sh              # 构建并打包发布版 zip 到 dist/
│   └── bump-version.sh         # 统一同步主程序与扩展版本号
└── docs/
    └── VERSIONING.md           # 语义化版本与发版规范
```

## 构建与安装

```bash
# 1. 编译应用（产物位于 build/桌面右键新建文件工具.app）
./Scripts/build.sh

# 2. 复制到「应用程序」目录并启动
cp -R "./build/桌面右键新建文件工具.app" /Applications/
open "/Applications/桌面右键新建文件工具.app"
```

如需打包用于分发的压缩包：

```bash
./Scripts/package.sh
# 产物位于 dist/desktop-new-file-vX.Y.Z-macos.zip
```

## 启用 Finder 扩展

1. 打开 `/Applications/桌面右键新建文件工具.app`，程序将常驻顶部菜单栏。
2. 点击「扩展设置…」（或前往「系统设置 → 通用 → 登录项与扩展 → 访达」）。
3. 勾选启用 **「桌面右键新建文件工具」**。
4. 在桌面空白处右键，展开 **「新建文件」** 即可使用。

## 版本管理与发版

请参考 [docs/VERSIONING.md](./docs/VERSIONING.md) 与 [CHANGELOG.md](./CHANGELOG.md)。

## 开源协议

[MIT](./LICENSE)
