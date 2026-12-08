# 版本号管理与发版规范（VERSIONING）

本项目（`desktop-new-file`）遵循 **语义化版本 2.0.0（Semantic Versioning 2.0.0）** 规范。主程序、Finder 扩展、Git Tag 与 GitHub Release 均保持同一版本号。

---

## 1. 版本号格式与递增规则

版本号格式为 `MAJOR.MINOR.PATCH`（Git Tag 与 Release 标题统一带 `v` 前缀，如 `v1.1.0`）：

| 位数 | 名称 | 示例 | 何时递增 |
| :---: | --- | --- | --- |
| **MAJOR** | 主版本号 | `1.1.0` → `2.0.0` | **不兼容升级**：最低 macOS 系统版本提升、设置文件结构发生破坏性变更、扩展 Bundle ID 或架构重大调整 |
| **MINOR** | 次版本号 | `1.1.0` → `1.2.0` | **向下兼容的新功能**：新增文件模板类型、新增菜单栏/设置窗口功能、支持自定义模板目录或更多右键场景 |
| **PATCH** | 修订号 | `1.1.0` → `1.1.1` | **向下兼容的修复与微调**：Bug 修复、图标/菜单显示细节修复、模板文件兼容性改进、构建脚本修正 |

### 预发布版本（Pre-release，可选）

在正式发布前如需测试，可附加预发布标识符（例如 `v1.2.0-beta.1`、`v1.2.0-rc.1`）。推送含 `-` 的 Tag 时，GitHub Release 会自动标记为 **Pre-release**。

---

## 2. 版本号同步范围

每次发版以下位置必须保持完全一致：

1. [Configuration/App-Info.plist](../Configuration/App-Info.plist)（`CFBundleShortVersionString` 与 `CFBundleVersion`）
2. [Configuration/Extension-Info.plist](../Configuration/Extension-Info.plist)（`CFBundleShortVersionString` 与 `CFBundleVersion`）
3. [CHANGELOG.md](../CHANGELOG.md)（记录本版本新增 / 优化 / 修复内容）
4. Git Tag：`vX.Y.Z`

项目内置了一键同步脚本，**禁止手工逐个改漏**：

```bash
./Scripts/bump-version.sh 1.1.1
```

---

## 3. 标准发版流程

所有发版操作均在开发仓库目录 `desktop-new-file/agents/` 中执行：

### 步骤 1：同步版本号

```bash
./Scripts/bump-version.sh 1.1.1
```

### 步骤 2：更新 `CHANGELOG.md`

在 [CHANGELOG.md](../CHANGELOG.md) 顶部按 Keep a Changelog 格式补充本次发布条目（分为 `新增` / `优化` / `修复` 三类）。

### 步骤 3：本地构建与打包校验

```bash
./Scripts/build.sh
./Scripts/package.sh
```

确认签名校验通过且工作区干净（`git status` 不包含 `build/`、`dist/`、`AGENTS.md` 等本地文件）。

### 步骤 4：提交、打 Tag 并推送触发自动发布

```bash
git add -A
git commit -m "chore(release): v1.1.1"
git tag -a v1.1.1 -m "Release v1.1.1"
git push origin main --follow-tags
```

推送 `v*.*.*` Tag 后，[.github/workflows/release.yml](../.github/workflows/release.yml) 会自动在 macOS Runner 上编译、打包并发布 GitHub Release（附带可直接下载的 `.zip` 安装包）。

### 步骤 5：同步安装到本机（可选）

如需将新版本同步到本机 `/Applications/桌面右键新建文件工具.app`：

```bash
../local/deploy-from-agents.sh
```
