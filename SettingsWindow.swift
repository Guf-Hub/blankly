// Окно настроек и окно «Форматы». Пользуется настройками и App из main.swift — только в сборке приложения, не в test.sh.
import AppKit
import Carbon.HIToolbox
import FinderSync
import ServiceManagement
import UniformTypeIdentifiers

// MARK: - Окно настроек

final class SettingsWindow: NSObject, NSWindowDelegate {
    let app: App
    let window: NSWindow
    let hotLabel = NSTextField(labelWithString: "")
    let langLabel = NSTextField(labelWithString: "")
    let hotButton = NSButton()
    let note = NSTextField(labelWithString: "")
    let langPopup = NSPopUpButton()
    let loginBox = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    let updatesBox = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    let openBox = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    let renameBox = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    let finderLabel = NSTextField(labelWithString: "")
    let finderButton = NSButton()
    let version = NSTextField(labelWithString: "")
    let templatesButton = NSButton()
    let templatesHint = NSTextField(labelWithString: "")
    let templatesChange = NSButton()
    let templatesPath = NSTextField(labelWithString: "")
    let fmtLabel = NSTextField(labelWithString: "")
    let fmtButton = NSButton()
    var monitor: Any?
    struct Recording { let owner: String; let button: NSButton; let note: NSTextField }
    var recording: Recording?
    // окно «Форматы»
    var fmtWindow: NSWindow?
    let fmtNote = NSTextField(labelWithString: "")
    let fmtHint = NSTextField(labelWithString: "")
    var fmtButtons: [String: NSButton] = [:]
    var fmtTable: NSTableView?
    var fmtRows: [(format: Format, group: Int)] = []
    let fmtDragType = NSPasteboard.PasteboardType("app.blankly.format")

    init(app: App) {
        self.app = app
        window = SettingsNSWindow(contentRect: NSRect(x: 0, y: 0, width: 380, height: 474),
                          styleMask: [.titled, .closable], backing: .buffered, defer: false)
        super.init()
        window.isReleasedWhenClosed = false
        window.delegate = self
        let v = window.contentView!
        // Запись сочетания ловит клавиши, только пока Blankly впереди; ушли в другую программу — отменяем,
        // иначе все сочетания так и остались бы выключенными
        NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            if self?.monitor != nil { self?.finish(nil) }
        }

        layoutTop()
        layoutBottom()

        [hotLabel, hotButton, note, fmtLabel, fmtButton, langLabel, langPopup, loginBox, updatesBox, openBox, renameBox, finderLabel, finderButton, templatesPath, templatesButton, templatesChange, templatesHint, version]
            .forEach { v.addSubview($0) }
    }

    // сочетание, «Форматы», язык
    private func layoutTop() {
        hotLabel.frame = NSRect(x: 20, y: 426, width: 150, height: 20)
        hotButton.frame = NSRect(x: 175, y: 419, width: 185, height: 32)
        hotButton.bezelStyle = .rounded
        hotButton.identifier = NSUserInterfaceItemIdentifier("main")
        hotButton.target = self; hotButton.action = #selector(record(_:))
        note.frame = NSRect(x: 20, y: 402, width: 340, height: 16)
        note.alignment = .right
        note.font = .systemFont(ofSize: 11); note.textColor = .systemRed

        fmtLabel.frame = NSRect(x: 20, y: 376, width: 150, height: 20)
        fmtButton.frame = NSRect(x: 175, y: 369, width: 185, height: 32)
        fmtButton.bezelStyle = .rounded
        fmtButton.target = self; fmtButton.action = #selector(showFormatKeys)

        langLabel.frame = NSRect(x: 20, y: 326, width: 150, height: 20)
        langPopup.frame = NSRect(x: 175, y: 320, width: 185, height: 30)
        for l in supportedLangs {
            langPopup.addItem(withTitle: l.name)
            langPopup.lastItem?.representedObject = l.code
        }
        langPopup.target = self; langPopup.action = #selector(changeLang)
    }

    // флажки, Finder, шаблоны, версия
    private func layoutBottom() {
        loginBox.frame = NSRect(x: 20, y: 282, width: 340, height: 20)
        loginBox.target = self; loginBox.action = #selector(toggleLogin)
        updatesBox.frame = NSRect(x: 20, y: 252, width: 340, height: 20)
        updatesBox.target = self; updatesBox.action = #selector(toggleUpdates)
        openBox.frame = NSRect(x: 20, y: 222, width: 340, height: 20)
        openBox.target = self; openBox.action = #selector(toggleOpenAfter)
        renameBox.frame = NSRect(x: 20, y: 192, width: 340, height: 20)
        renameBox.target = self; renameBox.action = #selector(toggleRename)
        finderLabel.frame = NSRect(x: 20, y: 154, width: 230, height: 20)
        finderButton.frame = NSRect(x: 245, y: 147, width: 120, height: 32)
        finderButton.bezelStyle = .rounded
        finderButton.target = self; finderButton.action = #selector(openFinderExtensions)

        let ver = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        version.stringValue = "Blankly \(ver)"
        version.frame = NSRect(x: 20, y: 16, width: 340, height: 16)
        version.font = .systemFont(ofSize: 11); version.textColor = .tertiaryLabelColor

        templatesButton.frame = NSRect(x: 14, y: 84, width: 186, height: 32)
        templatesButton.bezelStyle = .rounded
        templatesButton.target = self; templatesButton.action = #selector(openTemplates)
        templatesHint.frame = NSRect(x: 20, y: 46, width: 340, height: 34)
        templatesHint.font = .systemFont(ofSize: 11); templatesHint.textColor = .secondaryLabelColor
        templatesChange.frame = NSRect(x: 202, y: 84, width: 164, height: 32)
        templatesChange.bezelStyle = .rounded
        templatesChange.target = self; templatesChange.action = #selector(changeTemplates)
        templatesPath.frame = NSRect(x: 20, y: 120, width: 340, height: 16)
        templatesPath.font = .systemFont(ofSize: 11); templatesPath.textColor = .secondaryLabelColor
        templatesPath.lineBreakMode = .byTruncatingMiddle
    }

    func refresh() {
        window.title = L("winTitle")
        hotLabel.stringValue = L("hotkey")
        fmtLabel.stringValue = L("fmtKeys")
        fmtButton.title = L("fmtSetup")
        langLabel.stringValue = L("language")
        loginBox.title = L("login")
        updatesBox.title = L("checkUpdates")
        let finderOn = FIFinderSyncController.isExtensionEnabled
        finderLabel.stringValue = String(format: L("finderRow"), finderOn ? L("on") : L("off"))
        finderButton.title = L("finderBtn")
        finderButton.isHidden = finderOn
        updatesBox.state = checkUpdates ? .on : .off
        openBox.title = L("openAfter")
        openBox.state = openAfterCreate ? .on : .off
        renameBox.title = L("renameFinder")
        renameBox.toolTip = L("tipRename")
        renameBox.state = renameInFinder ? .on : .off
        templatesChange.title = L("templatesChange")
        templatesChange.toolTip = L("tipTemplatesChange")
        templatesPath.stringValue = (userTemplatesDir.path as NSString).abbreviatingWithTildeInPath
        templatesPath.toolTip = userTemplatesDir.path
        templatesButton.title = L("templatesBtn")
        templatesHint.stringValue = L("templatesHint")
        hotButton.title = shortcutText(code: hotKeyCode, mods: hotKeyMods)
        langPopup.selectItem(at: supportedLangs.firstIndex { $0.code == lang } ?? 0)
        loginBox.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    func show() {
        refresh()
        note.stringValue = ""
        window.center()
        showInDock(true)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    var hasOpenWindows: Bool { window.isVisible || fmtWindow?.isVisible == true }

    // У фоновой программы нет значка в Доке и в ⌘Tab: ушли в другую программу — окна не вернуть.
    // Поэтому, пока открыты настройки или «Форматы», Blankly показывается в Доке, закрыли всё — прячется.
    func showInDock(_ on: Bool) {
        NSApp.setActivationPolicy(on || app.updateWindowOpen ? .regular : .accessory)
    }

    // Запись сочетания: главное (owner "main") или для формата (owner — расширение)
    @objc func record(_ sender: NSButton) {
        if recording != nil { finish(nil) }
        let owner = sender.identifier?.rawValue ?? "main"
        let n = owner == "main" ? note : fmtNote
        recording = Recording(owner: owner, button: sender, note: n)
        sender.title = L("press")
        n.stringValue = ""
        // пока записываем, старые сочетания не должны срабатывать
        if let r = app.hotKeyRef { UnregisterEventHotKey(r); app.hotKeyRef = nil }
        app.unregisterFormatKeys()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self else { return e }
            if e.keyCode == UInt16(kVK_Escape) { self.finish(nil); return nil }
            let mods = carbonMods(e.modifierFlags)
            if let need = missingModifier(mods, owner: owner) { n.stringValue = L(need); return nil }
            self.finish((UInt32(e.keyCode), mods))
            return nil
        }
    }

    func finish(_ combo: (UInt32, UInt32)?) {
        stopRecording()
        guard let r = recording else { return }
        recording = nil
        if let (code, mods) = combo {
            if let why = shortcutConflict(code: code, mods: mods, owner: r.owner) {
                r.note.stringValue = why
            } else if r.owner == "main" {
                if app.registerHotKey(code: code, mods: mods) { hotKeyCode = code; hotKeyMods = mods }
                else { r.note.stringValue = L("busy") }
            } else {
                formatKeys[r.owner] = [Int(code), Int(mods)]
                if app.registerFormatKeys().contains(r.owner) {
                    formatKeys[r.owner] = nil
                    r.note.stringValue = L("busy")
                }
            }
        }
        if app.hotKeyRef == nil { _ = app.registerHotKey(code: hotKeyCode, mods: hotKeyMods) }
        _ = app.registerFormatKeys()
        hotButton.title = shortcutText(code: hotKeyCode, mods: hotKeyMods)
        refreshFormatKeys()
    }

    func stopRecording() {
        if let m = monitor { NSEvent.removeMonitor(m); monitor = nil }
    }

    @objc func openTemplates() {
        try? FileManager.default.createDirectory(at: userTemplatesDir, withIntermediateDirectories: true)
        NSWorkspace.shared.open(userTemplatesDir)
    }

    @objc func changeLang() {
        lang = langPopup.selectedItem?.representedObject as? String ?? "en"
        applyLanguage()
        buildMainMenu()
        fmtWindow?.close(); fmtWindow = nil; fmtTable = nil; fmtButtons = [:] // пересоберётся на новом языке
        refresh()
    }

    @objc func openFinderExtensions() {
        FIFinderSyncController.showExtensionManagementInterface()
    }

    @objc func toggleOpenAfter() { openAfterCreate = openBox.state == .on }

    // Включили — macOS один раз спросит «Универсальный доступ» (нужен, чтобы нажать Enter в Finder)
    @objc func toggleRename() {
        renameInFinder = renameBox.state == .on
        if renameInFinder, !AXIsProcessTrusted() {
            _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
        }
    }

    // Другая папка шаблонов. Старые шаблоны копируем в новую (что там уже есть — не трогаем), старая остаётся как была.
    @objc func changeTemplates() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = userTemplatesDir
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let dir = panel.url,
              dir.standardizedFileURL != userTemplatesDir.standardizedFileURL else { return }
        // копия ушла бы сама в себя: сотни вложенных папок
        if isInside(dir, of: userTemplatesDir) { note.stringValue = L("templatesInside"); return }
        note.stringValue = ""
        let fm = FileManager.default
        // dot-шаблоны (.env) переносим тоже, служебное (.DS_Store) — нет
        for item in templateCandidates(in: userTemplatesDir) {
            let to = dir.appendingPathComponent(item.lastPathComponent)
            guard !fm.fileExists(atPath: to.path) else { continue }
            do { try fm.copyItem(at: item, to: to) }
            catch { log.error("copy template to new folder failed: \(why(error), privacy: .public)") }
        }
        userTemplatesDir = dir
        refresh()
    }

    @objc func toggleUpdates() {
        checkUpdates = updatesBox.state == .on
        app.updater.updater.automaticallyChecksForUpdates = checkUpdates
    }

    @objc func toggleLogin() {
        do {
            if loginBox.state == .on { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch {
            log.error("open at login failed: \(why(error), privacy: .public)")
            note.stringValue = L("loginFail")
        }
        refresh()
    }

    func windowDidBecomeKey(_ n: Notification) { refresh() }

    func windowWillClose(_ n: Notification) {
        if monitor != nil { finish(nil) }
        // окно ещё видно во время willClose — проверяем после закрытия
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.hasOpenWindows else { return }
            self.showInDock(false)
        }
    }
}

// MARK: - Окно «Форматы»: папка и форматы, которые есть чем открыть — показ, порядок, клавиша, программа

extension SettingsWindow: NSTableViewDataSource, NSTableViewDelegate {
    @objc func showFormatKeys() {
        if fmtWindow == nil { buildFormatWindow() }
        fmtWindow?.title = L("fmtTitle")
        fmtHint.stringValue = L("fmtHint")
        fmtNote.stringValue = ""
        fmtRows = menuFormats().all
        fmtTable?.reloadData()
        fmtWindow?.center()
        showInDock(true)
        fmtWindow?.makeKeyAndOrderFront(nil)
    }

    func buildFormatWindow() {
        fmtRows = menuFormats().all
        let h = CGFloat(min(fmtRows.count, 14) * 30 + 28 + 100)
        let w = SettingsNSWindow(contentRect: NSRect(x: 0, y: 0, width: 780, height: h), styleMask: [.titled, .closable],
                         backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        w.delegate = self
        let v = w.contentView!
        fmtHint.frame = NSRect(x: 20, y: h - 50, width: 740, height: 34)
        fmtHint.font = .systemFont(ofSize: 11); fmtHint.textColor = .secondaryLabelColor
        v.addSubview(fmtHint)

        let table = NSTableView()
        for (id, title, width) in [("show", L("colShow"), Int(fmtShowColumnWidth)), ("name", L("base"), Int(fmtNameColumnWidth)), ("key", L("colKey"), Int(fmtKeyColumnWidth)), ("open", L("colOpen"), Int(fmtOpenColumnWidth))] {
            let c = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(id))
            c.title = title; c.width = CGFloat(width); c.resizingMask = []
            table.addTableColumn(c)
        }
        table.rowHeight = 30
        table.allowsColumnReordering = false
        table.allowsColumnResizing = false
        table.allowsMultipleSelection = false
        table.usesAlternatingRowBackgroundColors = true
        table.dataSource = self; table.delegate = self
        table.registerForDraggedTypes([fmtDragType])
        table.setDraggingSourceOperationMask(.move, forLocal: true)
        table.draggingDestinationFeedbackStyle = .gap
        let scroll = NSScrollView(frame: NSRect(x: 20, y: 44, width: 740, height: h - 100))
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        v.addSubview(scroll)

        fmtNote.frame = NSRect(x: 20, y: 16, width: 740, height: 16)
        fmtNote.font = .systemFont(ofSize: 11); fmtNote.textColor = .systemRed
        v.addSubview(fmtNote)
        fmtTable = table
        fmtWindow = w
    }

    func numberOfRows(in tableView: NSTableView) -> Int { fmtRows.count }

    func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
        guard row < fmtRows.count else { return nil }
        let f = fmtRows[row].format
        let id = NSUserInterfaceItemIdentifier(f.ext)
        switch column?.identifier.rawValue {
        case "show":
            let b = NSButton(checkboxWithTitle: "", target: self, action: #selector(toggleShown(_:)))
            b.identifier = id
            b.state = hiddenFormats.contains(f.ext) ? .off : .on
            b.setAccessibilityLabel(f.title)
            let cell = NSView()
            b.frame = NSRect(x: (fmtShowColumnWidth - 20) / 2, y: 5, width: 20, height: 20)
            cell.addSubview(b)
            return cell
        case "name":
            let cell = NSView()
            let t = NSTextField(labelWithString: f.title)
            t.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(t)
            NSLayoutConstraint.activate([t.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
                                         t.trailingAnchor.constraint(lessThanOrEqualTo: cell.trailingAnchor),
                                         t.centerYAnchor.constraint(equalTo: cell.centerYAnchor)])
            return cell
        case "key":
            let cell = NSView()
            let b = NSButton(frame: NSRect(x: 0, y: 1, width: 124, height: 28))
            b.bezelStyle = .rounded
            b.identifier = id
            b.target = self; b.action = #selector(record(_:))
            b.setAccessibilityLabel("\(f.title): \(L("colKey"))")
            b.toolTip = L("tipKey")
            let x = NSButton(frame: NSRect(x: 126, y: 3, width: 26, height: 24))
            x.bezelStyle = .inline; x.isBordered = false
            x.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: L("fmtClear"))
            x.toolTip = L("fmtClear")
            x.identifier = id
            x.target = self; x.action = #selector(clearFormatKey(_:))
            cell.addSubview(b); cell.addSubview(x)
            fmtButtons[f.ext] = b
            b.title = shortcutTitle(formatKeys[f.ext])
            return cell
        case "open":
            return f.ext.isEmpty ? NSView() : openPopup(for: f)
        default:
            return nil
        }
    }

    // «Открывать в…»: программы, которые умеют открывать тип; выбрана текущая по умолчанию
    func openPopup(for f: Format) -> NSView {
        let cell = NSView()
        let p = NSPopUpButton(frame: NSRect(x: 0, y: 2, width: fmtOpenColumnWidth - 8, height: 26), pullsDown: false)
        p.identifier = NSUserInterfaceItemIdentifier(f.ext)
        p.setAccessibilityLabel("\(f.title): \(L("colOpen"))")
        p.toolTip = L(f.ext == "html" ? "tipOpenHtml" : "tipOpen")
        p.target = self; p.action = #selector(openChanged(_:))
        fillApps(p, ext: f.ext)
        cell.addSubview(p)
        return cell
    }

    func fillApps(_ p: NSPopUpButton, ext: String) {
        p.removeAllItems()
        guard let type = UTType(filenameExtension: ext) else { return }
        var apps = NSWorkspace.shared.urlsForApplications(toOpen: type)
        // HTML — только браузеры: macOS вместе с программой для .html меняет и браузер для ссылок http/https
        if ext == "html", let web = URL(string: "https://example.com") {
            let browsers = NSWorkspace.shared.urlsForApplications(toOpen: web)
            apps = apps.filter { browsers.contains($0) }
        }
        let cur = NSWorkspace.shared.urlForApplication(toOpen: type)
        if let cur, !apps.contains(cur) { apps.insert(cur, at: 0) }
        for u in apps {
            var name = FileManager.default.displayName(atPath: u.path)
            if name.hasSuffix(".app") { name = String(name.dropLast(4)) }
            p.addItem(withTitle: name)
            p.lastItem?.representedObject = u
            p.lastItem?.toolTip = u.path
            let icon = NSWorkspace.shared.icon(forFile: u.path)
            icon.size = NSSize(width: 16, height: 16)
            p.lastItem?.image = icon
        }
        if let cur, let i = apps.firstIndex(of: cur) { p.selectItem(at: i) }
    }

    // macOS сама спрашивает подтверждение («Использовать …» / «Не изменять») и до ответа не вызывает completionHandler;
    // отказ приходит как ошибка — тогда возвращаем в списке прежнюю программу и говорим об этом.
    @objc func openChanged(_ p: NSPopUpButton) {
        if recording != nil { finish(nil) }
        let ext = p.identifier?.rawValue ?? ""
        guard let app = p.selectedItem?.representedObject as? URL, let type = UTType(filenameExtension: ext) else { return }
        fmtNote.stringValue = ""
        NSWorkspace.shared.setDefaultApplication(at: app, toOpen: type) { [weak self, weak p] err in
            DispatchQueue.main.async {
                guard let err, let self else { return }
                log.error("set default app for .\(ext, privacy: .public) failed: \(why(err), privacy: .public)")
                self.fmtNote.stringValue = L("openFail")
                if let p { self.fillApps(p, ext: ext) }
            }
        }
    }

    @objc func toggleShown(_ b: NSButton) {
        let ext = b.identifier?.rawValue ?? ""
        var hidden = hiddenFormats
        if b.state == .on {
            hidden.removeAll { $0 == ext }
        } else {
            // скрыть всё нельзя
            if !fmtRows.contains(where: { $0.format.ext != ext && !hidden.contains($0.format.ext) }) {
                b.state = .on
                NSSound.beep()
                fmtNote.stringValue = L("fmtLast")
                return
            }
            if !hidden.contains(ext) { hidden.append(ext) }
        }
        fmtNote.stringValue = ""
        hiddenFormats = hidden
    }

    // Перетаскивание строк: порядок сразу пишется в defaults
    func tableView(_ tableView: NSTableView, pasteboardWriterForRow row: Int) -> NSPasteboardWriting? {
        let item = NSPasteboardItem()
        item.setString(String(row), forType: fmtDragType)
        return item
    }

    func tableView(_ tableView: NSTableView, validateDrop info: NSDraggingInfo, proposedRow row: Int,
                   proposedDropOperation op: NSTableView.DropOperation) -> NSDragOperation {
        if op == .on { tableView.setDropRow(row, dropOperation: .above) }
        return .move
    }

    func tableView(_ tableView: NSTableView, acceptDrop info: NSDraggingInfo, row: Int,
                   dropOperation: NSTableView.DropOperation) -> Bool {
        guard let s = info.draggingPasteboard.string(forType: fmtDragType), let from = Int(s), from < fmtRows.count else { return false }
        if recording != nil { finish(nil) }
        let rows = movingRow(fmtRows, from: from, to: row)
        fmtRows = rows
        formatOrder = rows.map { $0.format.ext }
        tableView.reloadData()
        return true
    }

    func refreshFormatKeys() {
        let keys = formatKeys
        for (ext, b) in fmtButtons { b.title = shortcutTitle(keys[ext]) }
    }

    @objc func clearFormatKey(_ sender: NSButton) {
        if recording != nil { finish(nil) }
        formatKeys[sender.identifier?.rawValue ?? ""] = nil
        _ = app.registerFormatKeys()
        refreshFormatKeys()
    }
}
