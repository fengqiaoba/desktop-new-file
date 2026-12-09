# 更新日志（Changelog）

本项目遵循 [语义化版本 2.0.0](./docs/VERSIONING.md) 规范。

## [1.2.0] - 2026-12-09

### 新增
- 全套自定义应用图标与视觉资产：支持应用图标（`AppIcon.icns`）、菜单栏与右键菜单图标（`MenuIcon.png`）及设置窗口 Logo（`AppLogo.png`），并新增图标生成脚本 `Scripts/generate-icons.swift`。
- Finder 工具栏快捷按钮：支持在 Finder 窗口工具栏直接点击「新建文件」下拉菜单创建常用文件。
- 顶部菜单栏快速新建子菜单：新增「在桌面新建文件」入口，并随已启用文件类型实时同步，兼容开启 iCloud 桌面同步导致系统限制右键菜单的场景。
- 一键「刷新扩展」功能：在设置窗口与顶部菜单栏均提供刷新 Finder 扩展并重启访达的快捷操作。

### 优化
- 扩大 Finder Sync 扩展监听范围至根目录 `/` 并按当前目标目录（`targetedURL`）创建文件，支持在桌面及任意 Finder 文件夹内新建文件。
- 优化设置窗口顶部布局与提示文案，展示应用 Logo 并补充 iCloud 桌面同步场景的使用说明。
- 优化构建脚本 `Scripts/build.sh`：自动打包图标资源，并在构建后注销 `build/` 开发产物在 LaunchServices 中的注册，避免与 `/Applications` 安装版本冲突。
- 为 Finder 扩展补充 `os_log` 诊断日志，便于排查系统扩展加载状态。

## [1.1.0] - 2026-08-24

### 新增
- 原生 macOS 桌面右键「新建文件」Finder Sync 扩展与菜单栏主程序（Swift + Objective-C，无第三方依赖）。
- 支持 19 种常用文件类型：TXT、RTF、DOC、DOCX、WPS、WPS DPS、WPS ET、PPT、PPTX、XLS、XLSX、Markdown、XML、Plist、Python、Ruby、Shell、Adobe Illustrator（AI）、Adobe Photoshop（PSD）。
- 智能模板生成：DOC/DPS/ET/WPS/XLS/PPT 优先复用本机 WPS Office 空白模板；DOCX/XLSX/PPTX 在无 WPS 模板时自动生成标准 OOXML 文档；AI 生成兼容空白 PDF；PSD 生成有效 1×1 RGB 文档。
- 顶部菜单栏设置界面：支持按需勾选启用的文件类型、配置创建后是否自动打开，以及一键跳转系统 Finder 扩展设置。
- 独立化项目工程规范：整理为标准 Git 仓库，新增版本同步脚本、打包脚本与 GitHub Actions 自动发版流水线。
