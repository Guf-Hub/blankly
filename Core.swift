// Blankly — логика без интерфейса: имена, строки, сочетания клавиш. Подключается и к приложению, и к тестам (test.sh).
import AppKit
import Carbon.HIToolbox

// MARK: - Строки

// Строки интерфейса — Resources/Strings/app/<язык>.lproj/Localizable.strings; Tests/StringsTests.swift следит, чтобы ключи
// и подстановки совпадали во всех языках. Переводы машинные, носителями языка не проверены.
var stringsBundle = Bundle.main // тесты подставляют папку Resources/Strings/app

func L(_ k: String, _ lang: String) -> String { localized(k, lang, in: stringsBundle) }

// MARK: - Форматы

// Ширина столбцов окна «Форматы» (SettingsWindow.swift); Tests/LayoutTests.swift проверяет, что самые длинные названия на всех языках влезают.
let fmtShowColumnWidth: CGFloat = 88
let fmtNameColumnWidth: CGFloat = 220
let fmtKeyColumnWidth: CGFloat = 154 // кнопка 124 + крестик 26
let fmtOpenColumnWidth: CGFloat = 230

struct Format { let ext: String; let title: String }
func formatGroups(lang: String) -> [[Format]] {
    FormatList.groups(text: L("text", lang)).map { $0.map { Format(ext: $0.ext, title: $0.title) } }
}

// Пункты меню в нужном порядке: папка ("") и форматы с номером группы (для разделителей).
// available — есть ли чем открыть; hidden/order — из настроек (FormatPrefs).
func menuFormats(lang: String, order: [String], hidden: [String], available: (String) -> Bool)
    -> (all: [(format: Format, group: Int)], shown: [(format: Format, group: Int)]) {
    let r = FormatPrefs.menuItems(groups: FormatList.groups(text: L("text", lang)), folder: L("folder", lang),
                                  order: order, hidden: hidden, available: available)
    func wrap(_ items: [FormatPrefs.Item]) -> [(format: Format, group: Int)] { items.map { (Format(ext: $0.ext, title: $0.title), $0.group) } }
    return (wrap(r.ordered), wrap(r.shown))
}

// Название формата для подсказок: "" — папка
func formatTitle(_ ext: String, lang: String) -> String {
    ext.isEmpty ? L("folder", lang) : formatGroups(lang: lang).joined().first(where: { $0.ext == ext })?.title ?? ext
}

// Встроенные файлы пустые; у html — заготовка HTML5, у rtf — заголовок, у скриптов и разметки — FormatList.starter.
func starterText(_ ext: String, lang: String) -> String {
    // пустой RTF без заголовка TextEdit не откроет как документ с оформлением
    if ext == "rtf" { return "{\\rtf1\\ansi\\ansicpg1252\\cocoartf2\n{\\fonttbl\\f0\\fswiss Helvetica;}\n\\f0\\fs24\n}\n" }
    guard ext == "html" else { return FormatList.starter(ext) ?? "" }
    return """
    <!DOCTYPE html>
    <html lang="\(lang)">
    <head>
        <meta charset="UTF-8">
        <meta name="viewport" content="width=device-width, initial-scale=1.0">
        <title>Document</title>
    </head>
    <body>

    </body>
    </html>

    """
}

// MARK: - Имена

// Обычная папка. Пакет (.rtfd и т. п. — папка, которую Finder показывает файлом) — не папка:
// у него есть расширение и программа, которая его открывает
func isFolder(_ url: URL) -> Bool {
    let r = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
    return r?.isDirectory == true && r?.isPackage != true
}

// Новый файл с данными. Не вышло — недописанное (например, при полном диске) убираем;
// занятое имя не трогаем: там чужой файл.
func writeNewFile(_ data: Data, to url: URL, executable: Bool = false) throws {
    do {
        try data.write(to: url, options: .withoutOverwriting)
        if executable { try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path) }
    } catch let e as CocoaError where e.code == .fileWriteFileExists {
        throw e
    } catch {
        try? FileManager.default.removeItem(at: url)
        throw error
    }
}

// Свободное имя: «Имя.ext», «Имя 1.ext», … (ext пустой — для папки)
func freeURL(in dir: URL, base: String, ext: String) -> URL {
    let suffix = ext.isEmpty ? "" : ".\(ext)"
    var url = dir.appendingPathComponent(base + suffix)
    var n = 1
    while FileManager.default.fileExists(atPath: url.path) {
        url = dir.appendingPathComponent("\(base) \(n)\(suffix)")
        n += 1
    }
    return url
}

// «/» и «:» в имени файла недопустимы (путь) — заменяем дефисом
func noPathChars(_ s: String) -> String {
    s.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
}

// Имя из поля ввода → безопасное имя файла без расширения
func cleanBase(_ typed: String, ext: String, fallback: String) -> String {
    var s = typed.trimmingCharacters(in: .whitespacesAndNewlines)
    if !ext.isEmpty, s.lowercased().hasSuffix("." + ext) {
        // «Заметки .txt» → «Заметки», а не «Заметки »
        s = String(s.dropLast(ext.count + 1)).trimmingCharacters(in: .whitespaces)
    }
    s = noPathChars(s)
    while s.hasPrefix(".") { s.removeFirst() } // не делаем скрытые файлы
    return s.isEmpty ? fallback : s
}

// MARK: - Шаблоны: переменные

// {date} → 2026-11-05, {time} → 14-30, {name} → введённое имя.
// rtf — текст RTF: там скобки записаны как \{date\}, а имя должно быть в кодах RTF (rtfEscaped).
func fillVars(_ s: String, name: String, now: Date = Date(), rtf: Bool = false) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = "yyyy-MM-dd"
    let date = f.string(from: now)
    f.dateFormat = "HH-mm"
    let time = f.string(from: now)
    let (open, close) = rtf ? ("\\{", "\\}") : ("{", "}")
    return s.replacingOccurrences(of: open + "date" + close, with: date)
        .replacingOccurrences(of: open + "time" + close, with: time)
        .replacingOccurrences(of: open + "name" + close, with: rtf ? rtfEscaped(name) : name)
}

// Текст для вставки в RTF: \ { } экранируем, не-ASCII — кодом \uN в своей группе ({\uc0\uN }),
// чтобы настройка \uc0 не задела остальной документ
func rtfEscaped(_ s: String) -> String {
    s.utf16.map { u -> String in
        switch u {
        case 0x5C: return "\\\\"
        case 0x7B: return "\\{"
        case 0x7D: return "\\}"
        case 0..<0x80: return String(UnicodeScalar(UInt8(u)))
        default: return "{\\uc0\\u\(Int16(bitPattern: u)) }"
        }
    }.joined()
}

// Файлы шаблона крупнее этого копируются как есть, без подстановки переменных
let maxFillSize = 1 << 20

// Содержимое файла-шаблона: текст в utf-8 (без нулевых байтов) подставляем, остальное — как есть
func fillData(_ data: Data, name: String, now: Date = Date(), rtf: Bool = false) -> Data {
    guard !data.contains(0), let text = String(data: data, encoding: .utf8) else { return data }
    return Data(fillVars(text, name: name, now: now, rtf: rtf).utf8)
}

// Dot-шаблон (.env, .gitignore, .vscode): имя с точкой в начале и есть суть, новый файл получает его целиком
func isDotTemplate(_ url: URL) -> Bool { url.lastPathComponent.hasPrefix(".") }

// Имя для freeURL: .env → (".env", ""), .env.local → (".env", "local"), папка .vscode → (".vscode", "").
// Занятое имя freeURL нумерует: «.env 1», «.env 1.local»
func splitDotName(_ name: String, folder: Bool) -> (base: String, ext: String) {
    let ext = folder ? "" : (name as NSString).pathExtension
    return (ext.isEmpty ? name : (name as NSString).deletingPathExtension, ext)
}

// Имя из окна для dot-шаблона: точку в начале оставляем (cleanBase её срезает); пусто или одни точки — имя шаблона
func cleanDotName(_ typed: String, fallback: String) -> String {
    let s = noPathChars(typed.trimmingCharacters(in: .whitespacesAndNewlines))
    return s.allSatisfy { $0 == "." } ? fallback : s
}

// Служебное в папке шаблонов: не шаблоны, хоть и начинаются с точки.
// .icloud — файл iCloud Drive, ещё не скачанный на этот мак; .git — папка шаблонов под git
private func isSystemJunk(_ name: String) -> Bool {
    [".DS_Store", ".localized", ".git", ".Trash", ".Trashes"].contains(name) || name.hasPrefix("._") || name.hasSuffix(".icloud")
}

// Скрытое флагом Finder (не dot-имя) в шаблоны не берём, dot-файлы — берём
private func isTemplateCandidate(_ url: URL) -> Bool {
    let name = url.lastPathComponent
    if name.hasPrefix(".") { return !isSystemJunk(name) }
    return (try? url.resourceValues(forKeys: [.isHiddenKey]).isHidden) != true
}

// Всё, что в папке может быть шаблоном (без служебного); общий отбор для списка и переноса папки («Изменить…»)
func templateCandidates(in dir: URL) -> [URL] {
    ((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []).filter(isTemplateCandidate)
}

// dir лежит внутри parent (в том числе по ссылке): сравнивает сама файловая система, а не строки путей
func isInside(_ dir: URL, of parent: URL) -> Bool {
    var r = FileManager.URLRelationship.other
    try? FileManager.default.getRelationship(&r, ofDirectoryAt: parent, toItemAt: dir.resolvingSymlinksInPath())
    return r == .contains
}

// Шаблоны в папке: папки, файлы с расширением и dot-файлы, по имени. Ссылка (symlink) на файл или папку — тоже шаблон:
// в списке она уже раскрыта, поэтому копируется то, на что ссылается.
func templateItems(in dir: URL) -> [URL] {
    templateCandidates(in: dir)
        .map { $0.resolvingSymlinksInPath() }
        .filter {
            let r = try? $0.resourceValues(forKeys: [.isRegularFileKey, .isDirectoryKey])
            return r?.isDirectory == true || (r?.isRegularFile == true && (!$0.pathExtension.isEmpty || isDotTemplate($0)))
        }
        .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
}

// Копия шаблона (файл или папка целиком) в dst; в папке подставляем и имена внутри.
// Не вышло — недоделанную копию убираем. Если dst уже занят (успели создать между выбором имени и копией),
// копия не начинается и чужое не трогаем.
func copyTemplate(from src: URL, to dst: URL, name: String, now: Date = Date()) throws {
    var started = false
    do {
        try copyTemplateItem(from: src, to: dst, name: name, now: now, started: &started)
    } catch {
        if started { try? FileManager.default.removeItem(at: dst) }
        throw error
    }
}

// started — dst создан нами: первая операция (создать папку или скопировать файл) прошла
private func copyTemplateItem(from src: URL, to dst: URL, name: String, now: Date, started: inout Bool) throws {
    let fm = FileManager.default
    // символическую ссылку копируем как ссылку: не заходим в неё (петля) и не пишем через неё в чужой файл
    if (try? src.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == true {
        try fm.copyItem(at: src, to: dst)
        started = true
        return
    }
    var isDir: ObjCBool = false
    fm.fileExists(atPath: src.path, isDirectory: &isDir)
    if isDir.boolValue {
        try copyTemplateFolder(from: src, to: dst, name: name, now: now, started: &started)
    } else {
        try copyTemplateFile(from: src, to: dst, name: name, now: now, started: &started)
    }
}

private func copyTemplateFolder(from src: URL, to dst: URL, name: String, now: Date, started: inout Bool) throws {
    let fm = FileManager.default
    try fm.createDirectory(at: dst, withIntermediateDirectories: false)
    started = true
    let items = try fm.contentsOfDirectory(at: src, includingPropertiesForKeys: nil)
    for item in items where item.lastPathComponent != ".DS_Store" {
        var inner = false // внутри своей папки: убирать будет верхний вызов
        try copyTemplateItem(from: item, to: dst.appendingPathComponent(templateChildName(item, name: name, now: now)),
                             name: name, now: now, started: &inner)
    }
}

// Имя файла внутри папки-шаблона с подставленными переменными; "/" из {name} не даёт уйти в подпапку
private func templateChildName(_ item: URL, name: String, now: Date) -> String {
    fillVars(item.lastPathComponent, name: name, now: now).replacingOccurrences(of: "/", with: "-")
}

private func copyTemplateFile(from src: URL, to dst: URL, name: String, now: Date, started: inout Bool) throws {
    try FileManager.default.copyItem(at: src, to: dst)
    started = true
    // переменные — только в небольших файлах: шаблон с {date} — это текст, а большой файл незачем читать в память
    guard ((try? src.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) <= maxFillSize else { return }
    let data = try Data(contentsOf: dst)
    let filled = fillData(data, name: name, now: now, rtf: dst.pathExtension.lowercased() == "rtf")
    if filled != data { try filled.write(to: dst) } // запись поверх сохраняет права файла
}

// Строка внутри "…" в AppleScript: экранируем \ и "
func appleScriptQuoted(_ s: String) -> String {
    s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
}

// MARK: - Ссылка от расширения Finder

enum LinkAction: Equatable {
    case menu(URL)                   // полное меню Blankly для папки
    case clipboard(URL)              // вставить буфер
    case create(URL, ext: String)    // сразу окно имени; ext "" — папка
}

// blankly://new?path=/папка[&ext=txt|folder|clipboard]. nil — чужая ссылка, нет такой папки или формат неизвестен:
// ссылку может открыть кто угодно, поэтому только известные форматы. isDir — есть ли такая папка.
func parseLink(_ url: URL, knownExts: [String], isDir: (String) -> Bool) -> LinkAction? {
    guard url.scheme == "blankly", url.host == "new" else { return nil }
    let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
    let path = items.first(where: { $0.name == "path" })?.value ?? ""
    guard !path.isEmpty, isDir(path) else { return nil }
    let dir = URL(fileURLWithPath: path, isDirectory: true)
    guard let raw = items.first(where: { $0.name == "ext" })?.value else { return .menu(dir) }
    if raw == "clipboard" { return .clipboard(dir) }
    let ext = raw == "folder" ? "" : raw
    return ext.isEmpty || knownExts.contains(ext) ? .create(dir, ext: ext) : nil
}

// MARK: - Меню и таблицы

// Где открыть меню, чтобы оно целиком было на экране: у нижнего/правого края сдвигаем вверх/влево.
// dockReserve — сколько места снизу экрана оставить Доку, который прячется сам (в visibleFrame он не учтён); 0 — не нужно.
func menuOrigin(at p: NSPoint, menu size: NSSize, screen: NSRect, visible vis: NSRect, dockReserve: CGFloat) -> NSPoint {
    let bottom = dockReserve > 0 ? max(vis.minY, screen.minY + dockReserve) : vis.minY
    return NSPoint(x: max(min(p.x, vis.maxX - size.width), vis.minX),
                   y: min(max(p.y, bottom + size.height), vis.maxY))
}

// Перетаскивание строки таблицы: строка from встаёт над строкой to (to — как у NSTableView, от 0 до count)
func movingRow<T>(_ rows: [T], from: Int, to: Int) -> [T] {
    var r = rows
    let item = r.remove(at: from)
    r.insert(item, at: to > from ? to - 1 : to)
    return r
}

// MARK: - Буфер обмена

// Расширение для текста из буфера: JSON-объект или массив → json, HTML-документ → html, иначе txt
func clipboardExt(text: String) -> String {
    let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
    let head = t.prefix(15).lowercased()
    if head.hasPrefix("<!doctype") || head.hasPrefix("<html") { return "html" }
    if t.hasPrefix("{") || t.hasPrefix("["),
       (try? JSONSerialization.jsonObject(with: Data(t.utf8))) != nil { return "json" }
    return "txt"
}

// MARK: - Сочетания клавиш

// Модификаторы в порядке, в котором macOS их пишет: Carbon (сочетания) ↔ NSEvent (меню) ↔ значок
let modifierTable: [(carbon: UInt32, flag: NSEvent.ModifierFlags, symbol: String)] = [
    (UInt32(controlKey), .control, "⌃"), (UInt32(optionKey), .option, "⌥"),
    (UInt32(shiftKey), .shift, "⇧"), (UInt32(cmdKey), .command, "⌘"),
]

func carbonMods(_ f: NSEvent.ModifierFlags) -> UInt32 {
    modifierTable.reduce(0) { f.contains($1.flag) ? $0 | $1.carbon : $0 }
}

func eventFlags(carbon m: UInt32) -> NSEvent.ModifierFlags {
    NSEvent.ModifierFlags(modifierTable.filter { m & $0.carbon != 0 }.map(\.flag))
}

let keyNames: [Int: String] = {
    var m: [Int: String] = [:]
    let letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789".map(String.init)
    let codes = [kVK_ANSI_A, kVK_ANSI_B, kVK_ANSI_C, kVK_ANSI_D, kVK_ANSI_E, kVK_ANSI_F, kVK_ANSI_G, kVK_ANSI_H,
                 kVK_ANSI_I, kVK_ANSI_J, kVK_ANSI_K, kVK_ANSI_L, kVK_ANSI_M, kVK_ANSI_N, kVK_ANSI_O, kVK_ANSI_P,
                 kVK_ANSI_Q, kVK_ANSI_R, kVK_ANSI_S, kVK_ANSI_T, kVK_ANSI_U, kVK_ANSI_V, kVK_ANSI_W, kVK_ANSI_X,
                 kVK_ANSI_Y, kVK_ANSI_Z, kVK_ANSI_0, kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5,
                 kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9]
    for (k, v) in zip(codes, letters) { m[k] = v }
    let fkeys = [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12]
    for (i, k) in fkeys.enumerated() { m[k] = "F\(i + 1)" }
    m[kVK_Space] = "Space"; m[kVK_Return] = "↩"
    return m
}()

func shortcutText(code: UInt32, mods: UInt32) -> String {
    modifierTable.filter { mods & $0.carbon != 0 }.map(\.symbol).joined() + (keyNames[Int(code)] ?? "#\(code)")
}

// Заголовок кнопки сочетания формата: [код клавиши, модификаторы] или «—», если не задано
func shortcutTitle(_ k: [Int]?) -> String {
    guard let k, k.count == 2 else { return "—" }
    return shortcutText(code: UInt32(k[0]), mods: UInt32(k[1]))
}

// Включённое сочетание macOS из «Клавиатура → Сочетания клавиш» (скриншоты, Spotlight, язык ввода…).
// symbolic — словарь AppleSymbolicHotKeys; в тестах подставляем свой.
func systemShortcutTaken(code: UInt32, mods: UInt32, symbolic all: [String: Any]?) -> Bool {
    guard let all else { return false }
    for case let item as [String: Any] in all.values {
        guard (item["enabled"] as? Bool) == true,
              let p = (item["value"] as? [String: Any])?["parameters"] as? [Int], p.count == 3 else { continue }
        if UInt32(p[1]) == code && carbonMods(NSEvent.ModifierFlags(rawValue: UInt(p[2]))) == mods { return true }
    }
    return false
}

// Какой модификатор обязателен — ключ подсказки (nil — сочетание подходит).
// Главному — ⌃ или ⌥: с одной ⌘ (или ⌘⇧) оно отняло бы у всех программ их команды — ⌘C, ⌘⇧N в Finder.
// Формату — ⌃ и ⌥ вместе (см. shortcutConflict).
func missingModifier(_ mods: UInt32, owner: String) -> String? {
    let ctrlOpt = UInt32(controlKey | optionKey)
    if owner == "main" { return mods & ctrlOpt == 0 ? "needMod" : nil }
    return mods & ctrlOpt != ctrlOpt ? "needCtrlOpt" : nil
}

// Почему сочетание взять нельзя (nil — можно). owner — чьё сочетание меняем: "main" или расширение формата.
// Сочетания из меню других программ macOS узнать не даёт — поэтому для форматов требуем ⌃⌥.
func shortcutConflict(code: UInt32, mods: UInt32, owner: String, menu: (code: UInt32, mods: UInt32),
                      formatKeys: [String: [Int]], symbolic: [String: Any]?, lang: String) -> String? {
    if owner != "main" && code == menu.code && mods == menu.mods { return L("usedMenu", lang) }
    for (ext, k) in formatKeys where ext != owner && k == [Int(code), Int(mods)] {
        return String(format: L("usedFor", lang), formatTitle(ext, lang: lang))
    }
    if systemShortcutTaken(code: code, mods: mods, symbolic: symbolic) { return L("usedSystem", lang) }
    return nil
}
