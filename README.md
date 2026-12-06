# RightClick

轻量、零第三方依赖的原生 macOS 访达（Finder）右键增强工具（纯 Swift / AppKit + FinderSync 扩展）。

## 功能特点

- **新建文件**（自动处理重名递增，内置标准空白 Office / WPS 模板）：
  - `TXT (.txt)`、`Markdown (.md)`
  - `Word (.docx)`、`Excel (.xlsx)`、`PPT (.pptx)`
  - `WPS 文字 (.wps)`、`WPS 表格 (.et)`、`WPS 演示 (.dps)`
  - 支持总开关及按格式单独勾选启停。
- **四项快捷右键功能**（均支持独立开关）：
  - **彻底删除**：直接从磁盘移除选中项目（弹窗二次确认，不进废纸篓）。
  - **进入终端**：在当前目录或选中文件夹中打开系统终端。
  - **剪切**：剪切所选文件/文件夹，在目标目录右键「粘贴到此位置（移动）」直接移动。
  - **拷贝路径**：将选中项目或当前目录的完整路径拷贝到剪贴板。
- **标配体验**：
  - 隐藏 Dock 图标，支持隐藏顶部菜单栏图标（再次打开 `RightClick.app` 可唤出设置窗口）。
  - 用户级 LaunchAgent 开机自启。
  - 基于 GitHub Releases `latest.json` 的自动更新（校验 SHA256、`codesign` 与 Bundle ID 后原子替换重启）。

## 让 AI 一键安装并启动（新电脑）

直接把下面这句话发给新电脑上的 AI 即可自动完成下载、校验、安装与启动：

> 帮我安装并启动 macOS 应用 RightClick：从 https://github.com/vancats/van-rightclick/releases/latest/download/latest.json 获取最新版本的 `zipUrl` 和 `sha256`，下载并校验 SHA256 后解压出 `RightClick.app` 安装到 `/Applications/RightClick.app`，执行 `xattr -cr /Applications/RightClick.app` 清除隔离属性、刷新 LaunchServices 并通过 `pluginkit -a /Applications/RightClick.app/Contents/PlugIns/RightClickFinderSync.appex && pluginkit -e use -i me.vancats.rightclick.finder-sync` 启用访达扩展后打开运行。

## 本地构建与发版

```bash
# 运行自测并打包 .app 与 .zip
./scripts/build.sh --self-test --zip

# 发布新版本到 GitHub Releases
./scripts/release.sh 0.1.0 "首个可用版本"
```

配置文件位置：`~/Library/Application Support/RightClick/settings.json`
