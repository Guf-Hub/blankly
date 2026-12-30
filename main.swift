// Blankly — новый файл или папка там, где вы сейчас.
// Фоновое приложение: по сочетанию клавиш (по умолчанию ⌃⌥N) или при запуске из Spotlight/Дока
// показывает у курсора меню форматов, спрашивает имя и создаёт файл в открытой папке Finder
// (в другой программе — на рабочем столе). Форматы, которые на этом маке нечем открыть, скрыты.
import AppKit
import Carbon.HIToolbox
import UniformTypeIdentifiers
import Sparkle
import os

// Ошибки — в системный журнал macOS (наружу ничего не уходит). Посмотреть:
//   log show --predicate 'subsystem == "app.blankly"' --last 1h
// Имён файлов и путей в журнале нет: только формат и код ошибки.
let log = Logger(subsystem: "app.blankly", category: "app")
// Код ошибки без текста: в тексте macOS бывают имена файлов
func why(_ e: Error) -> String { let n = e as NSError; return "\(n.domain) \(n.code)" }

// MARK: - Настройки и язык

let defaults = UserDefaults.standard
var lang: String {
    get { resolveLang(saved: defaults.string(forKey: "lang"), preferred: Locale.preferredLanguages) }
    set { defaults.set(newValue, forKey: "lang") }
}
var checkUpdates: Bool {
    get { defaults.object(forKey: "checkUpdates") as? Bool ?? true }
    set { defaults.set(newValue, forKey: "checkUpdates") }
}
var hotKeyCode: UInt32 {
    get { defaults.object(forKey: "keyCode") as? UInt32 ?? UInt32(kVK_ANSI_N) }
    set { defaults.set(newValue, forKey: "keyCode") }
}
var hotKeyMods: UInt32 {
    get { defaults.object(forKey: "mods") as? UInt32 ?? UInt32(controlKey | optionKey) }
    set { defaults.set(newValue, forKey: "mods") }
}
var openAfterCreate: Bool {
    get { defaults.object(forKey: "openAfterCreate") as? Bool ?? false }
    set { defaults.set(newValue, forKey: "openAfterCreate") }
}
// Без окна имени: файл создаётся с именем по умолчанию, и в Finder сразу включается переименование
var renameInFinder: Bool {
    get { defaults.object(forKey: "renameInFinder") as? Bool ?? false }
    set { defaults.set(newValue, forKey: "renameInFinder") }
}
// Быстрые клавиши форматов: расширение ("" — папка) → [код клавиши, модификаторы]
var formatKeys: [String: [Int]] {
    get { defaults.dictionary(forKey: "formatKeys") as? [String: [Int]] ?? [:] }
    set { defaults.set(newValue, forKey: "formatKeys") }
}
// Порядок и скрытые форматы ("" — папка); нет ключей — как раньше (см. FormatPrefs)
var formatOrder: [String] {
    get { FormatPrefs.stored(in: defaults).order }
    set { defaults.set(newValue, forKey: FormatPrefs.orderKey) }
}
// Скрытые на деле (с учётом скрытых по умолчанию); запись помнит и включённые из скрытых по умолчанию
var hiddenFormats: [String] {
    get { FormatPrefs.stored(in: defaults).hidden }
    set {
        defaults.set(newValue, forKey: FormatPrefs.hiddenKey)
        defaults.set(FormatList.hiddenByDefault.filter { !newValue.contains($0) }, forKey: FormatPrefs.shownKey)
    }
}
func menuFormats() -> (all: [(format: Format, group: Int)], shown: [(format: Format, group: Int)]) {
    menuFormats(lang: lang, order: formatOrder, hidden: hiddenFormats, available: { $0.isEmpty || FormatList.app(for: $0) != nil })
}

// Окна Sparkle (и другие системные) — на языке Blankly: выбран в настройках — он, не выбран — как в системе.
// Действует со следующего запуска окна Sparkle; поэтому вызываем и при старте, и при смене языка.
func applyLanguage() {
    if let chosen = defaults.string(forKey: "lang") { defaults.set([chosen], forKey: "AppleLanguages") }
    else { defaults.removeObject(forKey: "AppleLanguages") }
}
func L(_ k: String) -> String { L(k, lang) }
func formatGroups() -> [[Format]] { formatGroups(lang: lang) }

// Свои шаблоны: папки и файлы с расширением из этой папки (и ссылки на них) появляются в меню, новый файл — копия шаблона.
// Файл, который на этом маке нечем открыть, в меню не попадает.
let defaultTemplatesDir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    .appendingPathComponent("Blankly/Templates", isDirectory: true)
// Папку можно перенести (например, в iCloud Drive — тогда шаблоны одни на всех маках); нет ключа — стандартная
var userTemplatesDir: URL {
    get { defaults.string(forKey: "templatesDir").map { URL(fileURLWithPath: $0, isDirectory: true) } ?? defaultTemplatesDir }
    set {
        if newValue.standardizedFileURL == defaultTemplatesDir.standardizedFileURL { defaults.removeObject(forKey: "templatesDir") }
        else { defaults.set(newValue.path, forKey: "templatesDir") }
    }
}

func userTemplates() -> [URL] { templateItems(in: userTemplatesDir) }

// MARK: - Файлы

let desktopURL = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask)[0]

func isDesktop(_ dir: URL) -> Bool { dir.standardizedFileURL == desktopURL.standardizedFileURL }

// Папка, открытая в Finder (или рабочий стол, если понять нельзя).
func currentFinderFolder() -> URL {
    let src = """
    tell application "Finder"
        try
            set l to insertion location
            if class of l is folder or class of l is disk then return POSIX path of (l as alias)
        end try
    end tell
    return ""
    """
    var err: NSDictionary?
    let path = NSAppleScript(source: src)?.executeAndReturnError(&err).stringValue ?? ""
    // чаще всего нет разрешения «Автоматизация → Finder»: тогда файл создаётся на рабочем столе
    if let err { log.error("Finder folder failed: AppleScript \(err[NSAppleScript.errorNumber] as? Int ?? 0, privacy: .public)") }
    return path.isEmpty ? desktopURL : URL(fileURLWithPath: path, isDirectory: true)
}

// template — свой шаблон пользователя (файл или папка; {date}, {time}, {name} подставляются)
func create(ext: String, base: String, in dir: URL, template: URL? = nil) -> URL? {
    let url = freeURL(in: dir, base: base, ext: ext)
    do {
        try makeNewItem(ext: ext, base: base, at: url, template: template)
    } catch {
        // недоделанное copyTemplate и writeNewFile убрали сами
        log.error("create .\(ext, privacy: .public) (template: \(template != nil, privacy: .public)) failed: \(why(error), privacy: .public)")
        return nil
    }
    return url
}

private func makeNewItem(ext: String, base: String, at url: URL, template: URL?) throws {
    if let template { return try copyTemplate(from: template, to: url, name: base) }
    if ext.isEmpty { return try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false) }
    if let tpl = Bundle.main.url(forResource: "empty", withExtension: ext, subdirectory: "templates") {
        return try FileManager.default.copyItem(at: tpl, to: url)
    }
    try writeNewFile(Data(starterText(ext, lang: lang).utf8), to: url, executable: FormatList.executable.contains(ext))
}


// MARK: - Сочетание клавиш

func shortcutConflict(code: UInt32, mods: UInt32, owner: String) -> String? {
    shortcutConflict(code: code, mods: mods, owner: owner, menu: (hotKeyCode, hotKeyMods), formatKeys: formatKeys,
                     symbolic: UserDefaults(suiteName: "com.apple.symbolichotkeys")?.dictionary(forKey: "AppleSymbolicHotKeys"), lang: lang)
}

// MARK: - Приложение

// Поле имени: при фокусе выделяет только имя без расширения, как Finder.
// Выделять в момент фокуса, а не через async: иначе, когда окно получает фокус позже, AppKit выделяет всё.
final class NameField: NSTextField {
    var selection = NSRange(location: 0, length: 0)
    override func becomeFirstResponder() -> Bool {
        let ok = super.becomeFirstResponder()
        if ok { currentEditor()?.selectedRange = selection }
        return ok
    }
}

// Окно настроек: Esc закрывает, как ⌘W
final class SettingsNSWindow: NSWindow {
    override func cancelOperation(_ sender: Any?) { performClose(sender) }
}

// Главное меню. Строки меню у фоновой программы не видно (только пока открыты настройки и Blankly в Доке),
// но без него не работают ⌘Q, ⌘W и ⌘C/⌘V/⌘A в полях ввода.
func buildMainMenu() {
    let main = NSMenu()
    let appMenu = NSMenu()
    appMenu.addItem(withTitle: L("quit"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    appMenu.addItem(.separator())
    appMenu.addItem(withTitle: L("closeWin"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
    let appMenuItem = NSMenuItem()
    appMenuItem.submenu = appMenu
    main.addItem(appMenuItem)
    let edit = NSMenu(title: L("edit"))
    edit.addItem(withTitle: L("undo"), action: Selector(("undo:")), keyEquivalent: "z")
    edit.addItem(.separator())
    edit.addItem(withTitle: L("cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
    edit.addItem(withTitle: L("copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
    edit.addItem(withTitle: L("paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
    edit.addItem(withTitle: L("selectAll"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
    let editItem = NSMenuItem()
    editItem.submenu = edit
    main.addItem(editItem)
    NSApp.mainMenu = main
}

final class App: NSObject, NSApplicationDelegate, SPUStandardUserDriverDelegate {
    var targetDir = desktopURL
    var working = false // идёт создание: меню или окно имени открыто (exclusively)
    var renameNow = false // это создание — без окна имени, с переименованием в Finder (canRename)
    var clickPoint = NSPoint.zero // где был курсор при вызове меню — туда ставим файл на рабочем столе
    var hotKeyRef: EventHotKeyRef?
    var formatRefs: [EventHotKeyRef] = []
    var formatIDs: [UInt32: String] = [:] // id сочетания → расширение
    var settings: SettingsWindow?
    var launchedByLink = false
    // Обновления — Sparkle: раз в день читает appcast.xml из последнего релиза на GitHub,
    // проверяет подпись ключом из Info.plist (SUPublicEDKey) и ставит новую версию сам.
    lazy var updater = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: nil, userDriverDelegate: self)
    var updateVersion: String? // нашлась новая версия — показываем пункт вверху меню
    var updateWindowOpen = false // показаны окна обновления — на это время Blankly виден в Доке

    func applicationDidFinishLaunching(_ n: Notification) {
        // Событие запуска есть только здесь: в applicationWillFinishLaunching оно ещё nil.
        // Меню — только при обычном запуске (Spotlight, Док, Finder): у автозапуска в событии метка
        // keyAELaunchedAsLogInItem, а при запуске по ссылке событие здесь уже nil.
        let ev = NSAppleEventManager.shared().currentAppleEvent
        let launchedByUser = ev?.eventID == AEEventID(kAEOpenApplication)
            && ev?.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue != OSType(keyAELaunchedAsLogInItem)
        LinkToken.ensure(in: defaults)
        installHotKeyHandler()
        let hotKeyOK = registerHotKey(code: hotKeyCode, mods: hotKeyMods)
        // клавиши форматов и обновления — даже если главное сочетание занято
        _ = registerFormatKeys()
        updater.updater.automaticallyChecksForUpdates = checkUpdates
        updater.startUpdater()
        if !hotKeyOK {
            openSettings(); settings?.note.stringValue = L("busy")
        } else if launchedByUser && !launchedByLink && !CommandLine.arguments.contains("--background") {
            exclusively { showMenu() }
        }
    }

    // Фоновое приложение: найденное обновление не выскакивает окном, а ждёт в меню
    var supportsGentleScheduledUpdateReminders: Bool { true }
    func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool { false }
    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        if !handleShowingUpdate { updateVersion = update.displayVersionString }
    }
    func standardUserDriverWillFinishUpdateSession() {
        updateVersion = nil
        updateWindowOpen = false
        if settings?.hasOpenWindows != true { NSApp.setActivationPolicy(.accessory) }
    }

    @objc func openUpdate() {
        // Окна обновления показывает Sparkle. У фоновой программы их не вернуть, если уйти в другую программу,
        // поэтому до конца обновления Blankly виден в Доке — как при открытых настройках.
        // Sparkle не запустился (ошибка настройки) — окна не будет, и убрать значок из Дока было бы некому.
        guard updater.updater.canCheckForUpdates else { updater.checkForUpdates(nil); return }
        updateWindowOpen = true
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        updater.checkForUpdates(nil)
    }

    func applicationShouldHandleReopen(_ s: NSApplication, hasVisibleWindows f: Bool) -> Bool {
        // открыты настройки — щелчок по значку в Доке возвращает их, а не показывает меню
        if let s = settings, s.hasOpenWindows {
            NSApp.activate(ignoringOtherApps: true)
            (s.fmtWindow?.isVisible == true ? s.fmtWindow : s.window)?.makeKeyAndOrderFront(nil)
        } else if updateWindowOpen {
            // идёт обновление — щелчок по значку в Доке возвращает его окно, меню не нужно
            NSApp.activate(ignoringOtherApps: true)
        } else {
            exclusively { showMenu() }
        }
        return false
    }

    // Ссылка от расширения Finder (разбор — parseLink): без ext — полное меню Blankly, с ext — сразу спрашиваем имя.
    func application(_ application: NSApplication, open urls: [URL]) {
        launchedByLink = true // приходит раньше applicationDidFinishLaunching: меню при запуске не нужно
        exclusively { urls.forEach(openLink) }
    }

    func openLink(_ url: URL) {
        let known = formatGroups().joined().map(\.ext)
        let ours = LinkToken.isOurs(url, in: defaults) // чужая ссылка: имя спрашиваем всегда, молча не создаём
        switch parseLink(url, knownExts: known, isDir: { var d: ObjCBool = false
            return FileManager.default.fileExists(atPath: $0, isDirectory: &d) && d.boolValue }) {
        case .menu(let dir): showMenu(in: dir)
        // буфер читаем здесь: у расширения Finder в песочнице доступа к нему может не быть
        case .clipboard(let dir): aim(at: dir, canRename: ours); pasteFromClipboard()
        case .create(let dir, let ext): aim(at: dir, canRename: ours); pick(ext: ext)
        case nil: return
        }
    }

    // Создавать в dir: файл на рабочем столе встанет под курсор
    func aim(at dir: URL, canRename: Bool = true) {
        targetDir = dir
        renameNow = canRename && renameAllowed()
        clickPoint = NSEvent.mouseLocation
        NSApp.activate(ignoringOtherApps: true)
    }

    // Сразу окно имени для формата ("" — папка), без меню
    func pick(ext: String) {
        let item = NSMenuItem()
        item.representedObject = ext
        pick(item)
    }

    func hereDir() -> URL {
        let inFinder = NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder"
        return inFinder ? currentFinderFolder() : desktopURL
    }

    // Быстрая клавиша формата: без меню — сразу окно имени
    func quickCreate(_ ext: String) {
        aim(at: hereDir())
        pick(ext: ext)
    }

    func showMenu(in dir: URL? = nil) {
        // Где пользователь, там и создаём: в Finder — открытая папка (или стол, если кликнул по столу),
        // в любой другой программе или из Дока — рабочий стол.
        targetDir = dir ?? hereDir()
        renameNow = renameAllowed()

        let menu = NSMenu()
        if let v = updateVersion {
            let up = NSMenuItem(title: String(format: L("updateAvail"), v), action: #selector(openUpdate), keyEquivalent: "")
            up.target = self
            up.image = NSImage(systemSymbolName: "arrow.down.circle.fill", accessibilityDescription: nil)
            menu.addItem(up)
            menu.addItem(.separator())
        }
        let header = NSMenuItem(title: String(format: L("createIn"), name(of: targetDir)), action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(.separator())
        var lastGroup: Int?
        for (f, group) in menuFormats().shown {
            if let g = lastGroup, g != group { menu.addItem(.separator()) }
            lastGroup = group
            let icon = f.ext.isEmpty ? NSWorkspace.shared.icon(for: .folder)
                : UTType(filenameExtension: f.ext).map { NSWorkspace.shared.icon(for: $0) }
            let it = item(f.title, ext: f.ext, icon: icon)
            showShortcut(of: f.ext, on: it)
            menu.addItem(it)
        }
        addTemplateItems(to: menu)
        addTailItems(to: menu)
        NSApp.activate(ignoringOtherApps: true)
        clickPoint = NSEvent.mouseLocation
        if !menu.popUp(positioning: nil, at: menuPoint(for: menu.size), in: nil) { giveFocusBack() }
    }

    // Из буфера, настройки, обновления, выход
    func addTailItems(to menu: NSMenu) {
        if Clipboard.hasContent(.general) {
            menu.addItem(.separator())
            let c = item(L("fromClip"), ext: "", icon: NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: nil))
            c.representedObject = "clipboard"
            menu.addItem(c)
        }
        menu.addItem(.separator())
        let s = NSMenuItem(title: L("settings"), action: #selector(openSettings), keyEquivalent: "")
        s.target = self
        menu.addItem(s)
        let u = NSMenuItem(title: L("checkNow"), action: #selector(openUpdate), keyEquivalent: "")
        u.target = self
        menu.addItem(u)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: L("quit"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")) // ⌘Q — как в главном меню
    }

    // Точка у курсора, где меню целиком на экране (расчёт — menuOrigin)
    func menuPoint(for size: NSSize) -> NSPoint {
        let at = clickPoint
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(at, $0.frame, false) }) ?? NSScreen.main else { return at }
        // Dock, который прячется сам, в visibleFrame не учтён — оставляем ему место, чтобы меню не легло на него
        var reserve: CGFloat = 0
        let dock = UserDefaults(suiteName: "com.apple.dock")
        if dock?.bool(forKey: "autohide") == true, (dock?.string(forKey: "orientation") ?? "bottom") == "bottom" {
            let tile = dock?.double(forKey: "tilesize") ?? 0
            reserve = (tile > 0 ? tile : 48) + 24
        }
        return menuOrigin(at: at, menu: size, screen: screen.frame, visible: screen.visibleFrame, dockReserve: reserve)
    }

    func item(_ title: String, ext: String, icon: NSImage?) -> NSMenuItem {
        let it = NSMenuItem(title: title, action: #selector(pick(_:)), keyEquivalent: "")
        it.target = self
        it.representedObject = ext
        if let icon = icon?.copy() as? NSImage { icon.size = NSSize(width: 16, height: 16); it.image = icon }
        return it
    }

    // Сочетание формата справа от пункта (только буквы и цифры: их macOS умеет показать в меню)
    func showShortcut(of ext: String, on it: NSMenuItem) {
        guard let k = formatKeys[ext], k.count == 2, let key = keyNames[k[0]], key.count == 1,
              key.unicodeScalars.allSatisfy({ CharacterSet.alphanumerics.contains($0) }) else { return }
        it.keyEquivalent = key.lowercased()
        it.keyEquivalentModifierMask = eventFlags(carbon: UInt32(k[1]))
    }

    func name(of dir: URL) -> String { isDesktop(dir) ? L("desktop") : dir.lastPathComponent }

    @objc func pick(_ sender: NSMenuItem) {
        // representedObject: расширение (встроенный формат, "" — папка) или URL своего шаблона
        if sender.representedObject as? String == "clipboard" { pasteFromClipboard(); return }
        let template = sender.representedObject as? URL
        if let template, isDotTemplate(template) { createFromDotTemplate(template); return }
        guard let ext = template.map({ isFolder($0) ? "" : $0.pathExtension }) ?? sender.representedObject as? String else { return }
        var fallback = ext.isEmpty ? L("folder") : L("base")
        if let template { // имя шаблона с датой и временем — подсказка в окне имени
            let hint = fillVars(template.deletingPathExtension().lastPathComponent, name: "").trimmingCharacters(in: .whitespaces)
            if !hint.isEmpty { fallback = isFolder(template) ? fillVars(template.lastPathComponent, name: "").trimmingCharacters(in: .whitespaces) : hint }
        }
        guard let base = askName(ext: ext, fallback: fallback) else { giveFocusBack(); return }
        if let url = create(ext: ext, base: base, in: targetDir, template: template) {
            reveal(url)
        } else {
            showFailure(base)
        }
    }

    func showFailure(_ base: String) {
        NSSound.beep()
        let a = NSAlert()
        a.messageText = String(format: L("failTitle"), base)
        a.informativeText = L("failText")
        a.runModal()
        giveFocusBack()
    }

    // Созданное выделяем; если включено «открывать сразу» — файл ещё и открывается в программе по умолчанию
    // (нечем открыть — просто остаётся выделенным; папка всегда только выделяется)
    func reveal(_ url: URL, rename: Bool = true) {
        let selected = select(url)
        // переименование важнее открытия: открытый файл увёл бы фокус из Finder.
        // Не выделилось — Enter не жмём: переименовался бы файл, выделенный раньше.
        if renameNow, rename { if selected { startRename() } else { giveFocusBack() }; return }
        if openAfterCreate, !isFolder(url), NSWorkspace.shared.urlForApplication(toOpen: url) != nil {
            NSWorkspace.shared.open(url)
            return
        }
        // файл на рабочем столе ставим под курсор, Finder при этом вперёд не выходит
        if !selected || (isDesktop(url.deletingLastPathComponent()) && !renameNow) { giveFocusBack() }
    }

    // Что лежит в буфере: текст → .txt/.json/.html, картинка → .png
    func clipboardContent() -> (ext: String, data: Data)? {
        let pb = NSPasteboard.general
        guard Clipboard.hasContent(pb) else { return nil }
        if let text = pb.string(forType: .string) {
            let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return t.isEmpty ? nil : (clipboardExt(text: text), Data(text.utf8))
        }
        if let png = pb.data(forType: .png) { return ("png", png) }
        if let tiff = pb.data(forType: .tiff), let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
            return ("png", png)
        }
        return nil
    }

    func pasteFromClipboard() {
        guard let clip = clipboardContent() else { NSSound.beep(); giveFocusBack(); return }
        guard let base = askName(ext: clip.ext, fallback: L("clipName")) else { giveFocusBack(); return }
        let url = freeURL(in: targetDir, base: base, ext: clip.ext)
        do {
            try writeNewFile(clip.data, to: url)
            reveal(url)
        } catch {
            log.error("paste .\(clip.ext, privacy: .public) failed: \(why(error), privacy: .public)")
            showFailure(base)
        }
    }

    // Окно с именем: поле заполнено и выделено (без расширения), Enter — создать, Esc — отмена.
    func askName(ext: String, fallback: String) -> String? {
        if renameNow { return fallback } // имя зададут в Finder (startRename)
        let icon = ext.isEmpty ? NSWorkspace.shared.icon(for: .folder)
            : UTType(filenameExtension: ext).map { NSWorkspace.shared.icon(for: $0) }
        guard let typed = runNameAlert(folder: ext.isEmpty, icon: icon, text: ext.isEmpty ? fallback : "\(fallback).\(ext)",
                                       select: NSRange(location: 0, length: (fallback as NSString).length)) else { return nil }
        return cleanBase(typed, ext: ext, fallback: fallback)
    }

    // Включить переименование выделенного в Finder: нажать за пользователя Enter.
    // Нужен «Универсальный доступ»; без него сюда не доходим (renameAllowed).
    func startRename() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            guard NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder" else {
                log.notice("rename in Finder skipped: Finder is not frontmost"); return
            }
            for down in [true, false] {
                CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_Return), keyDown: down)?.post(tap: .cghidEventTap)
            }
        }
    }

    // Новый файл на рабочем столе — под курсор, а не в первое свободное место у правого края.
    // Если значки на столе упорядочены автоматически, Finder сам решит, куда ставить. false — AppleScript не сработал.
    func placeOnDesktop(_ url: URL) -> Bool {
        guard let main = NSScreen.screens.first else { return false }
        let x = Int(clickPoint.x), y = Int(main.frame.maxY - clickPoint.y) // у Finder отсчёт от верхнего края
        let name = appleScriptQuoted(url.lastPathComponent)
        let src = """
        tell application "Finder"
            repeat 10 times
                if exists item "\(name)" of desktop then exit repeat
                delay 0.1
            end repeat
            set desktop position of item "\(name)" of desktop to {\(x), \(y)}
            \(renameNow ? "activate\n        select item \"\(name)\" of desktop" : "")
        end tell
        """
        var err: NSDictionary?
        NSAppleScript(source: src)?.executeAndReturnError(&err)
        if let err { log.error("place on desktop failed: AppleScript \(err[NSAppleScript.errorNumber] as? Int ?? 0, privacy: .public)") }
        return err == nil
    }

    // Выделить созданное в уже открытом окне Finder. На рабочем столе не трогаем:
    // Finder на «select» открыл бы окно стола. false — AppleScript не сработал (нет разрешения «Автоматизация»).
    func select(_ url: URL) -> Bool {
        if isDesktop(url.deletingLastPathComponent()) { return placeOnDesktop(url) }
        let p = appleScriptQuoted(url.path)
        let src = """
        set f to (POSIX file "\(p)") as alias
        tell application "Finder"
            activate
            select f
        end tell
        """
        var err: NSDictionary?
        NSAppleScript(source: src)?.executeAndReturnError(&err)
        if let err { log.error("select in Finder failed: AppleScript \(err[NSAppleScript.errorNumber] as? Int ?? 0, privacy: .public)") }
        return err == nil
    }

    @objc func openSettings() {
        if settings == nil { settings = SettingsWindow(app: self) }
        settings!.show()
    }

    func installHotKeyHandler() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, ctx in
            let app = Unmanaged<App>.fromOpaque(ctx!).takeUnretainedValue()
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
            app.shortcutFired(hk.id)
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
    }

    // true — сочетание зарегистрировано
    func registerHotKey(code: UInt32, mods: UInt32) -> Bool {
        if let r = hotKeyRef { UnregisterEventHotKey(r); hotKeyRef = nil }
        let status = register(code: code, mods: mods, id: 1, ref: &hotKeyRef)
        if status != noErr { log.error("main shortcut \(code, privacy: .public)/\(mods, privacy: .public) not registered: \(status, privacy: .public)") }
        return status == noErr
    }

    func unregisterFormatKeys() {
        formatRefs.forEach { UnregisterEventHotKey($0) }
        formatRefs = []; formatIDs = [:]
    }

    // Регистрирует все клавиши форматов; возвращает те, что заняты другой программой
    func registerFormatKeys() -> [String] {
        unregisterFormatKeys()
        var failed: [String] = []
        for (i, ext) in formatKeys.keys.sorted().enumerated() {
            guard let k = formatKeys[ext], k.count == 2 else { continue }
            let id = UInt32(100 + i)
            var ref: EventHotKeyRef?
            if register(code: UInt32(k[0]), mods: UInt32(k[1]), id: id, ref: &ref) == noErr, let ref {
                formatRefs.append(ref); formatIDs[id] = ext
            } else {
                log.error("shortcut for .\(ext, privacy: .public) not registered")
                failed.append(ext)
            }
        }
        return failed
    }
}

// MARK: - Одно создание за раз, фокус, регистрация сочетаний

extension App {
    // Меню и окно имени держат главный поток до закрытия, поэтому второе не открываем: уже открытое окно выводим вперёд
    // (оно могло остаться на другом рабочем столе). Так же для ссылок и щелчка по значку.
    func exclusively(_ body: () -> Void) {
        if busy() { return }
        working = true
        defer { working = false }
        body()
    }

    func busy() -> Bool {
        guard let w = NSApp.modalWindow else { return working }
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
        return true
    }

    // В журнал — какое сочетание сработало: по записи видно, дошло ли нажатие до Blankly.
    // Не DispatchQueue.main.async: пока его блок держит меню или окно, главная очередь стоит — нажатия копились
    // и срабатывали все разом после закрытия. Занятость проверяем сразу, а не когда дойдёт очередь.
    func shortcutFired(_ id: UInt32) {
        let ext = formatIDs[id]
        let title = ext.map { ".\($0)" } ?? "main"
        if busy() { log.notice("shortcut ignored, menu or dialog is open: \(title, privacy: .public)"); return }
        log.notice("shortcut fired: \(title, privacy: .public)")
        RunLoop.main.perform(inModes: [.default]) { [self] in
            exclusively { if let ext { quickCreate(ext) } else { showMenu() } }
        }
    }

    // Меню закрыли или окно имени отменили: своих окон нет, но впереди остались бы мы — ввод ушёл бы в никуда,
    // а следующее сочетание не увидело бы впереди Finder и создало файл на рабочем столе. hide отдаёт фокус прежней программе.
    func giveFocusBack() {
        guard settings?.hasOpenWindows != true, !updateWindowOpen else { return }
        NSApp.hide(nil)
    }

    // «Переименовать в Finder» включено и работает. Разрешения нет (macOS сбросила его после обновления) — спросим имя окном:
    // иначе файл молча получил бы имя по умолчанию.
    func renameAllowed() -> Bool {
        guard renameInFinder else { return false }
        if AXIsProcessTrusted() { return true }
        log.notice("rename in Finder skipped: no Accessibility permission")
        return false
    }

    // Обычная регистрация проходит, даже если другая программа взяла сочетание монопольно, — но нажатия до нас не дойдут.
    // Поэтому сначала пробуем взять его монопольно сами. Обычную чужую регистрацию macOS не показывает: сработают обе программы.
    func register(code: UInt32, mods: UInt32, id: UInt32, ref: inout EventHotKeyRef?) -> OSStatus {
        let hk = EventHotKeyID(signature: OSType(0x424C4E4B), id: id) // 'BLNK'
        var probe: EventHotKeyRef?
        let status = RegisterEventHotKey(code, mods, hk, GetApplicationEventTarget(), OptionBits(kEventHotKeyExclusive), &probe)
        if let probe { UnregisterEventHotKey(probe) }
        return status == noErr ? RegisterEventHotKey(code, mods, hk, GetApplicationEventTarget(), 0, &ref) : status
    }
}

extension App {
    // Свои шаблоны — те, что есть чем открыть (папки — всегда). Программу спрашиваем по самому файлу:
    // по одному расширению macOS не находит программу для пакетов (.rtfd), их тип — не «файл с данными».
    // Dot-шаблоны (.env, .gitignore) — всегда: это конфиги, их открывают редактором, а не по типу файла
    func addTemplateItems(to menu: NSMenu) {
        let mine = userTemplates().filter {
            isFolder($0) || isDotTemplate($0) || NSWorkspace.shared.urlForApplication(toOpen: $0) != nil
        }
        if !mine.isEmpty {
            menu.addItem(.separator())
            let h = NSMenuItem(title: L("myTemplates"), action: nil, keyEquivalent: "")
            h.isEnabled = false
            menu.addItem(h)
            for t in mine {
                let whole = isFolder(t) || isDotTemplate(t) // имя целиком: «.env», а не «.env (.)»
                let it = item(whole ? t.lastPathComponent : t.deletingPathExtension().lastPathComponent + " (.\(t.pathExtension))",
                              ext: t.pathExtension, icon: NSWorkspace.shared.icon(forFile: t.path))
                it.representedObject = t
                menu.addItem(it)
            }
        }
    }

    // Окно имени: текст в поле, выделено select; Enter — создать, Esc — отмена (nil)
    func runNameAlert(folder: Bool, icon: NSImage?, text: String, select: NSRange) -> String? {
        let a = NSAlert()
        a.messageText = folder ? L("askFolder") : L("askFile")
        // полный путь (~/…), а не только имя: папку могла прислать ссылка blankly://, и имя одно ничего не говорит
        a.informativeText = String(format: L("askWhere"), isDesktop(targetDir) ? L("desktop")
                                   : (targetDir.path as NSString).abbreviatingWithTildeInPath)
        a.icon = icon
        a.addButton(withTitle: L("create"))
        a.addButton(withTitle: L("cancel"))
        let field = NameField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        field.stringValue = text
        field.selection = select
        a.accessoryView = field
        a.window.initialFirstResponder = field
        NSApp.activate(ignoringOtherApps: true)
        return a.runModal() == .alertFirstButtonReturn ? field.stringValue : nil
    }

    // Dot-шаблон: в окне имя шаблона целиком (.env), выделено то, что после точки, — Enter оставит как есть,
    // можно дописать .env.local; точку в начале не срезаем. Переименование в Finder не включаем:
    // скрытый файл Finder может не показать, и Enter ушёл бы в чужое выделение
    func createFromDotTemplate(_ template: URL) {
        let name = fillVars(template.lastPathComponent, name: ""), folder = isFolder(template) // {date} и {time} — как у всех
        let select = NSRange(location: 1, length: max(0, (splitDotName(name, folder: folder).base as NSString).length - 1))
        guard let typed = renameNow ? name
                : runNameAlert(folder: folder, icon: NSWorkspace.shared.icon(forFile: template.path), text: name, select: select)
        else { giveFocusBack(); return }
        let (base, ext) = splitDotName(cleanDotName(typed, fallback: name), folder: folder)
        if let url = create(ext: ext, base: base, in: targetDir, template: template) {
            reveal(url, rename: false)
        } else {
            showFailure(base)
        }
    }
}

// MARK: - Запуск

applyLanguage()
let nsApp = NSApplication.shared
let delegate = App()
nsApp.delegate = delegate
nsApp.setActivationPolicy(.accessory)
buildMainMenu()
nsApp.run()
