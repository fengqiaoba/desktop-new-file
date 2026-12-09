import AppKit
import FinderSync
import Foundation
import UniformTypeIdentifiers

final class AppDelegate: NSObject, NSApplicationDelegate, NSTableViewDataSource, NSTableViewDelegate, NSWindowDelegate {
    private let types = SharedData.loadTypes()
    private lazy var settings = SharedData.loadSettings(types: types)
    private let creator = FileCreator()
    private let startupPickerDirectory: URL?
    private var window: NSWindow?
    private var tableView: NSTableView?
    private var extensionStatusLabel: NSTextField?
    private var handledActionURL = false
    private var pendingPickerDirectory: URL?
    private var pickerPanel: NSWindow?
    private var statusItem: NSStatusItem?

    init(startupPickerDirectory: URL? = nil) {
        self.startupPickerDirectory = startupPickerDirectory
        super.init()
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSAppleEventManager.shared().setEventHandler(
            self,
            andSelector: #selector(handleGetURLEvent(_:withReplyEvent:)),
            forEventClass: AEEventClass(kInternetEventClass),
            andEventID: AEEventID(kAEGetURL)
        )
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let appIconURL = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
           let appIcon = NSImage(contentsOf: appIconURL) {
            NSApp.applicationIconImage = appIcon
        }
        configureStatusItem()
        if let startupPickerDirectory {
            handledActionURL = true
            DispatchQueue.main.async { [weak self] in
                self?.showTypePicker(in: startupPickerDirectory)
            }
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            guard let self, !self.handledActionURL else { return }
            self.showWindow()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        NSAppleEventManager.shared().removeEventHandler(
            forEventClass: AEEventClass(kInternetEventClass),
            andEventID: AEEventID(kAEGetURL)
        )
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showWindow()
        return true
    }

    @objc private func handleGetURLEvent(_ event: NSAppleEventDescriptor, withReplyEvent reply: NSAppleEventDescriptor) {
        guard let raw = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue,
              let url = URL(string: raw),
              url.scheme == "desktopnewfile",
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return }

        handledActionURL = true
        let values = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).compactMap { item in
            item.value.map { (item.name, $0) }
        })
        guard let directoryPath = values["directory"] else { return }
        let directory = URL(fileURLWithPath: directoryPath, isDirectory: true)

        if url.host == "picker" {
            showTypePicker(in: directory)
            return
        }

        guard url.host == "create", let typeID = values["type"] else { return }
        createFile(typeID: typeID, in: directory)
    }

    private func createFile(typeID: String, in directory: URL) {
        do {
            let created = try creator.create(
                typeID: typeID,
                in: directory,
                types: types
            )
            settings = SharedData.loadSettings(types: types)
            if settings.openAfterCreation {
                NSWorkspace.shared.open(created)
            }
        } catch {
            showError(error)
        }
    }

    private func showTypePicker(in directory: URL) {
        pendingPickerDirectory = directory
        let settings = SharedData.loadSettings(types: types)
        let enabled = Set(settings.enabledTypeIDs)
        let enabledTypes = types.filter { enabled.contains($0.id) }
        let panel = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 286, height: 520),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        panel.title = "新建文件"
        panel.level = .floating
        panel.delegate = self
        panel.collectionBehavior = [.moveToActiveSpace]

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 2
        stack.edgeInsets = NSEdgeInsets(top: 6, left: 6, bottom: 6, right: 6)

        for type in enabledTypes {
            let item = NSButton(title: type.name, target: self, action: #selector(createFromPicker(_:)))
            item.identifier = NSUserInterfaceItemIdentifier(type.id)
            item.bezelStyle = .recessed
            item.isBordered = false
            item.alignment = .left
            item.font = .systemFont(ofSize: 14)
            item.imagePosition = .imageLeading
            item.contentTintColor = .labelColor
            if let utType = UTType(filenameExtension: type.extension) {
                let icon = NSWorkspace.shared.icon(for: utType)
                icon.size = NSSize(width: 20, height: 20)
                item.image = icon
            }
            item.translatesAutoresizingMaskIntoConstraints = false
            item.widthAnchor.constraint(equalToConstant: 258).isActive = true
            item.heightAnchor.constraint(equalToConstant: 32).isActive = true
            stack.addArrangedSubview(item)
        }

        let documentView = NSView()
        documentView.translatesAutoresizingMaskIntoConstraints = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        documentView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: documentView.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: documentView.trailingAnchor),
            stack.topAnchor.constraint(equalTo: documentView.topAnchor),
            stack.bottomAnchor.constraint(equalTo: documentView.bottomAnchor),
            documentView.widthAnchor.constraint(equalToConstant: 274)
        ])

        let scroll = NSScrollView()
        scroll.documentView = documentView
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        scroll.translatesAutoresizingMaskIntoConstraints = false
        panel.contentView = scroll

        let mouse = NSEvent.mouseLocation
        let visible = NSScreen.screens.first(where: { $0.visibleFrame.contains(mouse) })?.visibleFrame
            ?? NSScreen.main?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let panelSize = panel.frame.size
        let originX = min(max(mouse.x - 24, visible.minX), visible.maxX - panelSize.width)
        let originY = min(max(mouse.y - panelSize.height + 24, visible.minY), visible.maxY - panelSize.height)
        panel.setFrameOrigin(NSPoint(x: originX, y: originY))

        pickerPanel = panel
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    @objc private func createFromPicker(_ sender: NSButton) {
        guard let typeID = sender.identifier?.rawValue,
              let directory = pendingPickerDirectory else { return }
        createFile(typeID: typeID, in: directory)
        pickerPanel?.close()
    }

    func windowWillClose(_ notification: Notification) {
        guard let closing = notification.object as? NSWindow else { return }
        if closing === pickerPanel {
            pickerPanel = nil
            pendingPickerDirectory = nil
        } else if closing === window {
            NSApp.setActivationPolicy(.accessory)
        }
    }

    private func loadMenuBarIcon() -> NSImage? {
        if let url = Bundle.main.url(forResource: "MenuIcon", withExtension: "png"),
           let image = NSImage(contentsOf: url) {
            image.size = NSSize(width: 18, height: 18)
            image.isTemplate = false
            return image
        }
        let fallback = NSImage(
            systemSymbolName: "doc.badge.plus",
            accessibilityDescription: "桌面右键新建文件工具"
        )
        fallback?.isTemplate = true
        return fallback
    }

    private func configureStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.image = loadMenuBarIcon()
            button.toolTip = "桌面右键新建文件工具"
        }
        statusItem = item
        rebuildStatusMenu()
    }

    private func rebuildStatusMenu() {
        let menu = NSMenu(title: "桌面右键新建文件工具")

        let quickCreateItem = NSMenuItem(title: "在桌面新建文件", action: nil, keyEquivalent: "")
        let quickSubmenu = NSMenu(title: "在桌面新建文件")
        let enabledSet = Set(settings.enabledTypeIDs)
        for type in types where enabledSet.contains(type.id) {
            let item = NSMenuItem(title: type.name, action: #selector(createOnDesktopFromStatusItem(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = type.id
            if let utType = UTType(filenameExtension: type.extension) {
                let icon = NSWorkspace.shared.icon(for: utType)
                icon.size = NSSize(width: 16, height: 16)
                item.image = icon
            }
            quickSubmenu.addItem(item)
        }
        if quickSubmenu.numberOfItems == 0 {
            let empty = NSMenuItem(title: "没有启用的文件类型", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            quickSubmenu.addItem(empty)
        }
        quickCreateItem.submenu = quickSubmenu
        menu.addItem(quickCreateItem)

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: "打开设置…", action: #selector(openSettingsFromStatusItem), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        let refreshItem = NSMenuItem(title: "刷新 Finder 扩展（重启访达）", action: #selector(refreshFinderExtension), keyEquivalent: "")
        refreshItem.target = self
        menu.addItem(refreshItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "退出桌面右键新建文件工具", action: #selector(quitFromStatusItem), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem?.menu = menu
    }

    @objc private func createOnDesktopFromStatusItem(_ sender: NSMenuItem) {
        guard let typeID = sender.representedObject as? String else { return }
        let desktop = SharedData.userHomeDirectory.appendingPathComponent("Desktop", isDirectory: true)
        createFile(typeID: typeID, in: desktop)
    }

    @objc private func openSettingsFromStatusItem() {
        showWindow()
    }

    @objc private func quitFromStatusItem() {
        NSApp.terminate(nil)
    }

    @objc private func refreshFinderExtension() {
        let appPath = Bundle.main.bundlePath
        let extPath = (appPath as NSString).appendingPathComponent("Contents/PlugIns/桌面右键新建文件工具.appex")
        let extBundleID = "com.fengqiao.desktopnewfile.finder"

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            self?.runTool("/usr/bin/pluginkit", arguments: ["-e", "ignore", "-i", extBundleID])
            self?.runTool("/usr/bin/pluginkit", arguments: ["-a", extPath])
            self?.runTool("/usr/bin/pluginkit", arguments: ["-e", "use", "-i", extBundleID])
            self?.runTool("/usr/bin/pkill", arguments: ["-x", "DesktopNewFileFinder"])
            self?.runTool("/usr/bin/killall", arguments: ["Finder"])

            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
                self?.updateExtensionStatus()
            }
        }
    }

    private func runTool(_ launchPath: String, arguments: [String]) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: launchPath)
        process.arguments = arguments
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        try? process.run()
        process.waitUntilExit()
    }

    private func showError(_ error: Error) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "文件创建失败"
        alert.informativeText = error.localizedDescription
        alert.addButton(withTitle: "好")
        alert.runModal()
    }

    private func showWindow() {
        if window == nil { window = makeWindow() }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        updateExtensionStatus()
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 720, height: 680),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.title = "桌面右键新建文件工具"
        window.titlebarAppearsTransparent = true
        window.minSize = NSSize(width: 620, height: 520)
        window.center()

        let root = NSView()
        root.translatesAutoresizingMaskIntoConstraints = false
        window.contentView = root

        let title = NSTextField(labelWithString: "桌面右键新建文件工具")
        title.font = .systemFont(ofSize: 26, weight: .bold)
        let subtitle = NSTextField(labelWithString: "选择要显示在右键菜单与菜单栏中的文件类型")
        subtitle.font = .systemFont(ofSize: 13)
        subtitle.textColor = .secondaryLabelColor

        let titleStack = NSStackView(views: [title, subtitle])
        titleStack.orientation = .vertical
        titleStack.alignment = .leading
        titleStack.spacing = 4

        let header: NSStackView
        if let logoURL = Bundle.main.url(forResource: "AppLogo", withExtension: "png"),
           let logoImage = NSImage(contentsOf: logoURL) {
            let logoView = NSImageView(image: logoImage)
            logoView.imageScaling = .scaleProportionallyUpOrDown
            logoView.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                logoView.widthAnchor.constraint(equalToConstant: 54),
                logoView.heightAnchor.constraint(equalToConstant: 54)
            ])
            header = NSStackView(views: [logoView, titleStack])
            header.orientation = .horizontal
            header.alignment = .centerY
            header.spacing = 14
        } else {
            header = titleStack
        }

        let statusCard = NSVisualEffectView()
        statusCard.material = .contentBackground
        statusCard.state = .active
        statusCard.wantsLayer = true
        statusCard.layer?.cornerRadius = 8

        let statusIcon = NSImageView(image: NSImage(systemSymbolName: "puzzlepiece.extension", accessibilityDescription: nil)!)
        statusIcon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 21, weight: .medium)
        statusIcon.contentTintColor = .controlAccentColor

        let statusLabel = NSTextField(labelWithString: "正在检查 Finder 扩展…")
        statusLabel.font = .systemFont(ofSize: 13, weight: .medium)
        extensionStatusLabel = statusLabel

        let refreshButton = NSButton(title: "刷新扩展", target: self, action: #selector(refreshFinderExtension))
        refreshButton.bezelStyle = .rounded

        let extensionButton = NSButton(title: "扩展设置…", target: self, action: #selector(openExtensionSettings))
        extensionButton.bezelStyle = .rounded

        let statusRow = NSStackView(views: [statusIcon, statusLabel, NSView(), refreshButton, extensionButton])
        statusRow.orientation = .horizontal
        statusRow.alignment = .centerY
        statusRow.spacing = 8
        statusRow.translatesAutoresizingMaskIntoConstraints = false
        statusCard.addSubview(statusRow)
        NSLayoutConstraint.activate([
            statusRow.leadingAnchor.constraint(equalTo: statusCard.leadingAnchor, constant: 14),
            statusRow.trailingAnchor.constraint(equalTo: statusCard.trailingAnchor, constant: -14),
            statusRow.topAnchor.constraint(equalTo: statusCard.topAnchor, constant: 11),
            statusRow.bottomAnchor.constraint(equalTo: statusCard.bottomAnchor, constant: -11)
        ])

        let table = NSTableView()
        table.style = .inset
        table.headerView = nil
        table.rowHeight = 36
        table.intercellSpacing = NSSize(width: 8, height: 1)
        table.dataSource = self
        table.delegate = self
        table.usesAlternatingRowBackgroundColors = true

        let nameColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("name"))
        nameColumn.title = "名称"
        nameColumn.width = 430
        nameColumn.resizingMask = .autoresizingMask
        let extensionColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("extension"))
        extensionColumn.title = "扩展名"
        extensionColumn.width = 100
        let toggleColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("toggle"))
        toggleColumn.title = "显示"
        toggleColumn.width = 72
        table.addTableColumn(nameColumn)
        table.addTableColumn(extensionColumn)
        table.addTableColumn(toggleColumn)
        tableView = table

        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = true
        scroll.wantsLayer = true
        scroll.layer?.cornerRadius = 6
        scroll.layer?.borderWidth = 1
        scroll.layer?.borderColor = NSColor.separatorColor.cgColor

        let openToggle = NSButton(checkboxWithTitle: "创建后自动打开文件", target: self, action: #selector(openAfterChanged(_:)))
        openToggle.state = settings.openAfterCreation ? .on : .off
        openToggle.font = .systemFont(ofSize: 13)

        let hint = NSTextField(wrappingLabelWithString: "提示：若开启了 iCloud 桌面同步导致右键菜单被系统限制，可直接点击顶部菜单栏图标 →「在桌面新建文件」，或点「刷新扩展」重启访达。")
        hint.textColor = .secondaryLabelColor
        hint.font = .systemFont(ofSize: 12)

        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "-"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "-"
        let versionLabel = NSTextField(labelWithString: "版本 \(version)（构建 \(build)）")
        versionLabel.textColor = .tertiaryLabelColor
        versionLabel.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        versionLabel.alignment = .right
        versionLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        for view in [header, statusCard, scroll, openToggle, hint, versionLabel] {
            view.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(view)
        }
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: root.topAnchor, constant: 48),
            header.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 28),
            header.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -28),

            statusCard.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 18),
            statusCard.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 28),
            statusCard.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -28),

            scroll.topAnchor.constraint(equalTo: statusCard.bottomAnchor, constant: 16),
            scroll.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 28),
            scroll.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -28),
            scroll.bottomAnchor.constraint(equalTo: openToggle.topAnchor, constant: -15),

            openToggle.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 30),
            openToggle.bottomAnchor.constraint(equalTo: hint.topAnchor, constant: -10),

            hint.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 30),
            hint.trailingAnchor.constraint(lessThanOrEqualTo: versionLabel.leadingAnchor, constant: -16),
            hint.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -22),

            versionLabel.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -30),
            versionLabel.firstBaselineAnchor.constraint(equalTo: hint.firstBaselineAnchor)
        ])

        return window
    }

    private func updateExtensionStatus() {
        if #available(macOS 15.0, *) {
            let enabled = FIFinderSyncController.isExtensionEnabled
            extensionStatusLabel?.stringValue = enabled ? "Finder 扩展已启用" : "Finder 扩展尚未启用"
            extensionStatusLabel?.textColor = enabled ? .systemGreen : .systemOrange
        }
    }

    @objc private func openExtensionSettings() {
        if #available(macOS 15.0, *) {
            FIFinderSyncController.showExtensionManagementInterface()
        } else if let url = URL(string: "x-apple.systempreferences:com.apple.ExtensionsPreferences") {
            NSWorkspace.shared.open(url)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.updateExtensionStatus() }
    }

    @objc private func openAfterChanged(_ sender: NSButton) {
        settings.openAfterCreation = sender.state == .on
        persistSettings()
    }

    @objc private func typeToggleChanged(_ sender: NSSwitch) {
        guard types.indices.contains(sender.tag) else { return }
        let id = types[sender.tag].id
        if sender.state == .on {
            if !settings.enabledTypeIDs.contains(id) { settings.enabledTypeIDs.append(id) }
        } else {
            settings.enabledTypeIDs.removeAll { $0 == id }
        }
        persistSettings()
    }

    private func persistSettings() {
        do {
            try SharedData.saveSettings(settings)
            rebuildStatusMenu()
            DistributedNotificationCenter.default().post(name: .init("DesktopNewFileSettingsChanged"), object: nil)
        } catch {
            showError(error)
        }
    }

    func numberOfRows(in tableView: NSTableView) -> Int { types.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let type = types[row]
        switch tableColumn?.identifier.rawValue {
        case "name":
            let icon: NSImage
            if let utType = UTType(filenameExtension: type.extension) {
                icon = NSWorkspace.shared.icon(for: utType)
            } else {
                icon = NSImage(systemSymbolName: type.symbol, accessibilityDescription: nil)!
            }
            icon.size = NSSize(width: 22, height: 22)
            let imageView = NSImageView(image: icon)
            imageView.setContentHuggingPriority(.required, for: .horizontal)
            let label = NSTextField(labelWithString: type.name)
            label.font = .systemFont(ofSize: 13)
            let stack = NSStackView(views: [imageView, label])
            stack.orientation = .horizontal
            stack.alignment = .centerY
            stack.spacing = 10
            let cell = NSTableCellView()
            stack.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(stack)
            NSLayoutConstraint.activate([
                stack.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 8),
                stack.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
            ])
            return cell
        case "extension":
            let label = NSTextField(labelWithString: type.extension)
            label.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
            label.textColor = .secondaryLabelColor
            return label
        case "toggle":
            let toggle = NSSwitch()
            toggle.controlSize = .small
            toggle.tag = row
            toggle.target = self
            toggle.action = #selector(typeToggleChanged(_:))
            toggle.state = settings.enabledTypeIDs.contains(type.id) ? .on : .off
            return toggle
        default:
            return nil
        }
    }
}

@main
enum DesktopNewFileMain {
    static func main() {
        let app = NSApplication.shared
        let arguments = CommandLine.arguments
        if arguments.contains("--benchmark-settings") {
            let types = SharedData.loadTypes()
            let started = CFAbsoluteTimeGetCurrent()
            let settings = SharedData.loadSettings(types: types)
            let milliseconds = (CFAbsoluteTimeGetCurrent() - started) * 1000
            print(String(format: "%.3f %d", milliseconds, settings.enabledTypeIDs.count))
            return
        }
        let pickerDirectory: URL?
        if let index = arguments.firstIndex(of: "--picker"), arguments.indices.contains(index + 1) {
            pickerDirectory = URL(fileURLWithPath: arguments[index + 1], isDirectory: true)
        } else {
            pickerDirectory = nil
        }
        let delegate = AppDelegate(startupPickerDirectory: pickerDirectory)
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}
