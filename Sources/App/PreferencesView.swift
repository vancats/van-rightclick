import AppKit
import SwiftUI
import UniformTypeIdentifiers

enum PreferencesTab: String, CaseIterable, Identifiable {
    case menuFeatures = "右键功能"
    case openWith = "打开方式"
    case general = "通用"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .menuFeatures: return "cursorarrow.click.2"
        case .openWith: return "arrow.up.forward.app"
        case .general: return "gearshape"
        }
    }
}

struct PreferencesView: View {
    @ObservedObject var store: AppSettingsStore
    let onCheckUpdate: () -> Void

    @State private var selectedTab: PreferencesTab = .menuFeatures

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(width: 580, height: 470)
        .onAppear {
            store.refreshExtensionStatus()
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(PreferencesTab.allCases) { tab in
                Button {
                    selectedTab = tab
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: tab.symbol)
                            .frame(width: 16)
                        Text(tab.rawValue)
                            .font(.system(size: 13, weight: selectedTab == tab ? .semibold : .regular))
                        Spacer()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 7)
                            .fill(selectedTab == tab ? Color.accentColor.opacity(0.16) : Color.clear)
                    )
                    .foregroundColor(selectedTab == tab ? .accentColor : .primary)
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
        .padding(.horizontal, 10)
        .padding(.top, 16)
        .padding(.bottom, 12)
        .frame(width: 146)
        .background(Color(nsColor: .windowBackgroundColor).opacity(0.6))
    }

    @ViewBuilder
    private var content: some View {
        VStack(alignment: .leading, spacing: 14) {
            switch selectedTab {
            case .menuFeatures:
                menuFeaturesTab
            case .openWith:
                openWithTab
            case .general:
                generalTab
            }

            if !store.statusMessage.isEmpty {
                Text(store.statusMessage)
                    .font(.system(size: 12))
                    .foregroundColor(.red)
            }

            Spacer(minLength: 0)
        }
        .padding(18)
    }

    // MARK: - 右键功能

    private var menuFeaturesTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            card {
                VStack(alignment: .leading, spacing: 10) {
                    Text("快捷操作")
                        .font(.system(size: 13, weight: .semibold))

                    featureToggleRow(
                        icon: "trash.slash",
                        title: "彻底删除",
                        subtitle: "直接从磁盘删除所选项目（弹窗二次确认，不进废纸篓）",
                        isOn: Binding(
                            get: { store.settings.enablePermanentDelete },
                            set: { val in store.update { $0.enablePermanentDelete = val } }
                        )
                    )
                    Divider()
                    featureToggleRow(
                        icon: "scissors",
                        title: "剪切",
                        subtitle: "剪切文件后在目标目录右键「粘贴到此位置」直接移动",
                        isOn: Binding(
                            get: { store.settings.enableCut },
                            set: { val in store.update { $0.enableCut = val } }
                        )
                    )
                    Divider()
                    featureToggleRow(
                        icon: "link",
                        title: "拷贝路径",
                        subtitle: "将选中文件或当前文件夹的完整路径拷贝到剪贴板",
                        isOn: Binding(
                            get: { store.settings.enableCopyPath },
                            set: { val in store.update { $0.enableCopyPath = val } }
                        )
                    )
                }
            }

            card {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("新建文件")
                            .font(.system(size: 13, weight: .semibold))
                        Spacer()
                        Toggle("", isOn: Binding(
                            get: { store.settings.enableNewFile },
                            set: { val in store.update { $0.enableNewFile = val } }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                    }

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 8) {
                        ForEach(NewFileType.allCases) { type in
                            Toggle(isOn: Binding(
                                get: { store.settings.isFileTypeEnabled(type) },
                                set: { val in store.update { $0.setFileType(type, enabled: val) } }
                            )) {
                                HStack(spacing: 5) {
                                    Text(type.title)
                                        .font(.system(size: 12.5))
                                    Text(".\(type.fileExtension)")
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundColor(.secondary)
                                }
                            }
                            .toggleStyle(.checkbox)
                            .disabled(!store.settings.enableNewFile)
                        }
                    }
                    .opacity(store.settings.enableNewFile ? 1.0 : 0.45)
                }
            }
        }
    }

    // MARK: - 打开方式

    private var openWithTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            card {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("右键打开方式")
                            .font(.system(size: 13, weight: .semibold))
                        Spacer()
                        Toggle("", isOn: Binding(
                            get: { store.settings.enableOpenTerminal },
                            set: { val in store.update { $0.enableOpenTerminal = val } }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                    }

                    Text("仅勾选 1 个应用时直接平铺在一级菜单；勾选多个时自动收进「打开方式」子菜单。")
                        .font(.system(size: 11.5))
                        .foregroundColor(.secondary)

                    Divider()

                    if store.settings.openWithApps.isEmpty {
                        Text("尚未添加任何应用，点击下方「添加应用」选择终端或编辑器。")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                            .padding(.vertical, 8)
                    } else {
                        ScrollView {
                            VStack(spacing: 6) {
                                ForEach(store.settings.openWithApps) { app in
                                    openWithRow(app)
                                }
                            }
                        }
                        .frame(maxHeight: 240)
                    }

                    Divider()

                    HStack(spacing: 8) {
                        Button("添加应用...") {
                            pickCustomApp()
                        }
                        .controlSize(.small)

                        Button("扫描常用应用") {
                            scanInstalledPresets()
                        }
                        .controlSize(.small)

                        Spacer()
                    }
                }
                .opacity(store.settings.enableOpenTerminal ? 1.0 : 0.55)
            }
        }
    }

    private func openWithRow(_ app: OpenWithApp) -> some View {
        HStack(spacing: 8) {
            Toggle("", isOn: Binding(
                get: { app.isEnabled },
                set: { val in
                    store.update { s in
                        if let idx = s.openWithApps.firstIndex(where: { $0.id == app.id }) {
                            s.openWithApps[idx].isEnabled = val
                        }
                    }
                }
            ))
            .labelsHidden()
            .toggleStyle(.checkbox)
            .disabled(!store.settings.enableOpenTerminal)

            Image(nsImage: NSWorkspace.shared.icon(forFile: app.appPath))
                .resizable()
                .frame(width: 18, height: 18)

            VStack(alignment: .leading, spacing: 1) {
                Text(app.name)
                    .font(.system(size: 12.5, weight: .medium))
                Text(app.appPath)
                    .font(.system(size: 10.5))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer()

            Button {
                store.update { s in
                    s.openWithApps.removeAll { $0.id == app.id }
                }
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
            }
            .buttonStyle(.plain)
            .help("移除")
        }
        .padding(.vertical, 2)
    }

    private func pickCustomApp() {
        let panel = NSOpenPanel()
        panel.title = "选择要添加的应用"
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK else { return }

        store.update { s in
            for url in panel.urls {
                let path = url.path
                guard !s.openWithApps.contains(where: { $0.appPath == path }) else { continue }
                let displayName = url.deletingPathExtension().lastPathComponent
                s.openWithApps.append(OpenWithApp(
                    id: path,
                    name: displayName,
                    appPath: path,
                    isEnabled: true
                ))
            }
        }
    }

    private func scanInstalledPresets() {
        let detected = OpenWithApp.detectInstalledPresets()
        store.update { s in
            for preset in detected {
                if !s.openWithApps.contains(where: { $0.appPath == preset.appPath }) {
                    s.openWithApps.append(preset)
                }
            }
        }
    }

    // MARK: - 通用

    private var generalTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            card {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("访达扩展")
                            .font(.system(size: 13, weight: .semibold))
                        Spacer()
                        Button("刷新") {
                            store.refreshExtensionStatus()
                        }
                        .controlSize(.small)
                    }

                    HStack(spacing: 8) {
                        Circle()
                            .fill(store.isExtensionEnabled ? Color.green : Color.orange)
                            .frame(width: 8, height: 8)
                        Text(store.isExtensionEnabled ? "访达右键扩展已启用" : "访达右键扩展尚未启用")
                            .font(.system(size: 12.5))
                        Spacer()
                        if !store.isExtensionEnabled {
                            Button("一键启用") {
                                store.enableExtensionNow()
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                        Button("打开系统设置") {
                            FinderExtensionManager.openExtensionsSettings()
                        }
                        .controlSize(.small)
                    }
                }
            }

            card {
                VStack(alignment: .leading, spacing: 12) {
                    Text("启动与显示")
                        .font(.system(size: 13, weight: .semibold))

                    Toggle("在顶部菜单栏显示图标", isOn: Binding(
                        get: { store.settings.showMenuBarIcon },
                        set: { val in store.update { $0.showMenuBarIcon = val } }
                    ))
                    .font(.system(size: 12.5))

                    Text("隐藏后可在「应用程序」中再次打开 RightClick 唤出设置窗口。")
                        .font(.system(size: 11.5))
                        .foregroundColor(.secondary)

                    Toggle("开机自动启动 RightClick", isOn: Binding(
                        get: { store.settings.launchAtLogin },
                        set: { val in store.update { $0.launchAtLogin = val } }
                    ))
                    .font(.system(size: 12.5))
                }
            }

            card {
                VStack(alignment: .leading, spacing: 10) {
                    Text("应用更新")
                        .font(.system(size: 13, weight: .semibold))

                    Toggle("每小时自动检查一次更新", isOn: Binding(
                        get: { store.settings.autoCheckUpdates },
                        set: { val in store.update { $0.autoCheckUpdates = val } }
                    ))
                    .font(.system(size: 12.5))

                    HStack {
                        Text("当前版本：v\(UpdateManager.currentVersion)")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                        Spacer()
                        Button("立即检查更新") {
                            onCheckUpdate()
                        }
                        .controlSize(.small)
                    }
                }
            }
        }
    }

    private func featureToggleRow(icon: String, title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.accentColor)
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12.5, weight: .medium))
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 1)
            )
    }
}
