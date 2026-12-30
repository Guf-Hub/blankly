// Расширение Finder: кнопка на панели окна и «Новый файл ▸» в правом клике по пустому месту.
// Само ничего не создаёт (расширение живёт в песочнице) — передаёт Blankly папку и формат,
// а Blankly спрашивает имя и создаёт файл.
import Cocoa
import FinderSync

@objc(FinderSync)
final class FinderSync: FIFinderSync {
    // Настройки Blankly, только чтение (разрешает entitlement в build.sh)
    static let prefs = UserDefaults(suiteName: "app.blankly")

    // Язык — из настроек Blankly; не выбран — язык системы, как в приложении
    static var lang: String {
        resolveLang(saved: prefs?.string(forKey: "lang"), preferred: Locale.preferredLanguages)
    }

    // Строки расширения — Resources/Strings/finder/<язык>.lproj/Localizable.strings, проверяет Tests/StringsTests.swift
    static var stringsBundle = Bundle.main // тесты подставляют папку Resources/Strings/finder
    static func t(_ k: String) -> String { localized(k, lang, in: stringsBundle) }

    // (расширение, название); "folder" — новая папка. Тот же список, что в главном меню Blankly.
    static var formats: [[(ext: String, title: String)]] { FormatList.groups(text: t("text")) }
    static let allExts = formats.flatMap { $0.map { $0.0 } }

    override init() {
        super.init()
        FIFinderSyncController.default().directoryURLs = [URL(fileURLWithPath: "/")]
    }

    // Кнопка на панели окна Finder (добавляется через «Вид → Настроить панель инструментов»)
    override var toolbarItemName: String { "Blankly" }
    override var toolbarItemToolTip: String { Self.t("tip") }
    override var toolbarItemImage: NSImage {
        let img = NSImage(systemSymbolName: "doc.badge.plus", accessibilityDescription: "Blankly") ?? NSImage()
        img.isTemplate = true // на панели Finder сам красит под тему
        return img
    }

    override func menu(for menuKind: FIMenuKind) -> NSMenu? {
        switch menuKind {
        case .toolbarItemMenu:
            return formatsMenu() // сразу список форматов
        case .contextualMenuForContainer:
            let menu = NSMenu()
            let item = NSMenuItem(title: Self.t("newFile"), action: nil, keyEquivalent: "")
            item.image = themed("doc.badge.plus")
            item.submenu = formatsMenu()
            menu.addItem(item)
            return menu
        default:
            return nil
        }
    }

    // Папка и форматы в порядке из настроек Blankly (formatOrder / hiddenFormats), скрытые и без программы — убраны.
    // Группы дают разделители, как в главном меню.
    func formatsMenu() -> NSMenu {
        let menu = NSMenu()
        let prefs = FormatPrefs.stored(in: Self.prefs)
        let items = FormatPrefs.menuItems(groups: Self.formats, folder: Self.t("newFolder"), order: prefs.order, hidden: prefs.hidden,
                                          available: { $0.isEmpty || FormatList.app(for: $0) != nil }).shown
        var last: Int?
        for it in items {
            if let g = last, g != it.group { menu.addItem(.separator()) }
            last = it.group
            menu.addItem(entry(it.title, tag: it.ext.isEmpty ? 0 : (Self.allExts.firstIndex(of: it.ext) ?? 0) + 1,
                               symbol: it.ext.isEmpty ? "folder" : nil))
        }
        if Clipboard.hasContent(.general) {
            menu.addItem(.separator())
            menu.addItem(entry(Self.t("clipboard"), tag: -2, symbol: "doc.on.clipboard"))
        }
        menu.addItem(.separator())
        menu.addItem(entry(Self.t("more"), tag: -1, symbol: nil))
        return menu
    }

    func entry(_ title: String, tag: Int, symbol: String?) -> NSMenuItem {
        let it = NSMenuItem(title: title, action: #selector(pick(_:)), keyEquivalent: "")
        it.tag = tag
        if let symbol { it.image = themed(symbol) }
        return it
    }

    // Finder не перекрашивает значки в меню расширений под тему — красим сами.
    func themed(_ symbol: String) -> NSImage? {
        let dark = UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark"
        let color: NSColor = dark ? NSColor(white: 1, alpha: 0.85) : NSColor(white: 0, alpha: 0.85)
        let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
            .applying(NSImage.SymbolConfiguration(paletteColors: [color]))
        return NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(config)
    }

    // tag: 0 — папка, 1… — формат, -1 — полное меню Blankly (со своими шаблонами)
    @objc func pick(_ sender: NSMenuItem) {
        guard let dir = FIFinderSyncController.default().targetedURL() else { return }
        var ext: String?
        if sender.tag == -2 { ext = "clipboard" }
        if sender.tag == 0 { ext = "folder" }
        if sender.tag > 0, sender.tag <= Self.allExts.count { ext = Self.allExts[sender.tag - 1] }
        if let url = Self.link(dir: dir, ext: ext, token: Self.prefs?.string(forKey: LinkToken.key)) { NSWorkspace.shared.open(url) }
    }

    // blankly://new?path=…[&ext=…][&key=…] — разбирает Blankly (parseLink в Core.swift, LinkToken)
    static func link(dir: URL, ext: String?, token: String? = nil) -> URL? {
        var c = URLComponents()
        c.scheme = "blankly"
        c.host = "new"
        c.queryItems = [URLQueryItem(name: "path", value: dir.path)] + (ext.map { [URLQueryItem(name: "ext", value: $0)] } ?? [])
            + (token.map { [URLQueryItem(name: LinkToken.param, value: $0)] } ?? [])
        return c.url
    }
}
