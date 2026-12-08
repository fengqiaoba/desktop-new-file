# 更新日志（Changelog）

本项目遵循 [语义化版本 2.0.0](./docs/VERSIONING.md) 规范。

## [1.1.0] - 2026-08-24

### 新增
- 原生 macOS 桌面右键「新建文件」Finder Sync 扩展与菜单栏主程序（Swift + Objective-C，无第三方依赖）。
- 支持 19 种常用文件类型：TXT、RTF、DOC、DOCX、WPS、WPS DPS、WPS ET、PPT、PPTX、XLS、XLSX、Markdown、XML、Plist、Python、Ruby、Shell、Adobe Illustrator（AI）、Adobe Photoshop（PSD）。
- 智能模板生成：DOC/DPS/ET/WPS/XLS/PPT 优先复用本机 WPS Office 空白模板；DOCX/XLSX/PPTX 在无 WPS 模板时自动生成标准 OOXML 文档；AI 生成兼容空白 PDF；PSD 生成有效 1×1 RGB 文档。
- 顶部菜单栏设置界面：支持按需勾选启用的文件类型、配置创建后是否自动打开，以及一键跳转系统 Finder 扩展设置。
- 独立化项目工程规范：整理为标准 Git 仓库，新增版本同步脚本、打包脚本与 GitHub Actions 自动发版流水线。
