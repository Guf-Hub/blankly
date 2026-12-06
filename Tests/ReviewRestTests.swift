import Foundation
import AppKit
import Carbon.HIToolbox

// Пакеты-шаблоны, запись нового файла, большие шаблоны, ссылка от расширения Finder,
// позиция меню, перестановка строк, модификаторы, пункты меню Finder = пункты меню Blankly.
func testReviewRest() {
    withTempDir { dir in
        let fm = FileManager.default
        // пакет .rtfd — не папка: у шаблона остаётся расширение
        let pkg = dir.appendingPathComponent("Письмо.rtfd"), plain = dir.appendingPathComponent("Проект")
        try! fm.createDirectory(at: pkg, withIntermediateDirectories: false)
        try! Data("{\\rtf1}".utf8).write(to: pkg.appendingPathComponent("TXT.rtf"))
        try! fm.createDirectory(at: plain, withIntermediateDirectories: false)
        check(!isFolder(pkg), "пакет .rtfd — не папка")
        check(isFolder(plain), "обычная папка")
        check(!isFolder(dir.appendingPathComponent("нет")), "несуществующее — не папка")

        // новый файл: пишется; занятое имя — ошибка, чужой файл цел
        let f = dir.appendingPathComponent("a.sh")
        check((try? writeNewFile(Data("#!".utf8), to: f, executable: true)) != nil, "новый файл записан")
        let perms = (try? fm.attributesOfItem(atPath: f.path)[.posixPermissions] as? Int) ?? 0
        eq(perms & 0o777, 0o755, "скрипт с правом на запуск")
        try! Data("чужое".utf8).write(to: dir.appendingPathComponent("b.txt"))
        check((try? writeNewFile(Data("x".utf8), to: dir.appendingPathComponent("b.txt"))) == nil, "занятое имя — ошибка")
        eq((try? String(contentsOf: dir.appendingPathComponent("b.txt"), encoding: .utf8)) ?? "", "чужое", "чужой файл цел")
        // запись не удалась (нет папки) — ничего не осталось
        let lost = dir.appendingPathComponent("нет/c.txt")
        check((try? writeNewFile(Data("x".utf8), to: lost)) == nil, "запись в несуществующую папку — ошибка")
        check(!fm.fileExists(atPath: lost.path), "недописанного нет")

        // большой файл шаблона копируется как есть: переменные не подставляются
        let big = dir.appendingPathComponent("big.txt")
        try! Data(("{date}" + String(repeating: "x", count: maxFillSize)).utf8).write(to: big)
        let bigOut = dir.appendingPathComponent("big-out.txt")
        try! copyTemplate(from: big, to: bigOut, name: "X")
        check((try! Data(contentsOf: bigOut)).prefix(6) == Data("{date}".utf8), "большой файл не тронут")
    }

    // RTF: скобки в шаблоне записаны как \{date\}, русское имя — кодами \uN; TextEdit читает результат как текст
    let now = Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 5, hour: 14, minute: 30))!
    let rtfTpl = "{\\rtf1\\ansi\\ansicpg1251\\uc0 \\u1055 \\u1080 \\u1089 \\u1100 \\u1084 \\u1086  \\{name\\} \\{date\\} \\{time\\}}"
    let rtfOut = fillData(Data(rtfTpl.utf8), name: "Отчёт {1} \\ 😀", now: now, rtf: true)
    let shown = (try? NSAttributedString(data: rtfOut, options: [.documentType: NSAttributedString.DocumentType.rtf],
                                         documentAttributes: nil))?.string ?? "не читается"
    eq(shown, "Письмо Отчёт {1} \\ 😀 2026-11-05 14-30", "RTF после подстановки")
    eq(fillVars("{date} \\{date\\}", name: "", now: now), "2026-11-05 \\{date\\}", "не RTF — как раньше")

    withTempDir { dir in
        // шаблон-пакет .rtfd: внутри TXT.rtf, переменные подставляются
        let pkg = dir.appendingPathComponent("Письмо.rtfd")
        try! FileManager.default.createDirectory(at: pkg, withIntermediateDirectories: false)
        try! Data(rtfTpl.utf8).write(to: pkg.appendingPathComponent("TXT.rtf"))
        let out = dir.appendingPathComponent("Итог.rtfd")
        try! copyTemplate(from: pkg, to: out, name: "Иван", now: now)
        let text = (try? NSAttributedString(url: out, options: [:], documentAttributes: nil))?.string ?? "не читается"
        eq(text, "Письмо Иван 2026-11-05 14-30", "rtfd после подстановки")
    }

    // ссылка: собрали в расширении Finder — разобрали в Blankly
    let d = URL(fileURLWithPath: "/tmp/Папка с пробелом & знаками", isDirectory: true)
    let known = FormatList.groups(text: "Text").joined().map(\.ext)
    func parse(_ ext: String?, isDir: Bool = true) -> LinkAction? {
        parseLink(FinderSync.link(dir: d, ext: ext)!, knownExts: known, isDir: { _ in isDir })
    }
    eq(parse(nil), .menu(d), "без ext — меню")
    eq(parse("clipboard"), .clipboard(d), "буфер")
    eq(parse("folder"), .create(d, ext: ""), "папка")
    eq(parse("docx"), .create(d, ext: "docx"), "формат")
    eq(parse("exe"), nil, "неизвестный формат")
    eq(parse("txt", isDir: false), nil, "нет такой папки")
    eq(parseLink(URL(string: "blankly://other?path=/tmp")!, knownExts: known, isDir: { _ in true }), nil, "чужая ссылка")
    eq(parseLink(URL(string: "blankly://new")!, knownExts: known, isDir: { _ in true }), nil, "без пути")

    // позиция меню: у правого и нижнего края сдвигается, над спрятанным Доком оставляет место
    let screen = NSRect(x: 0, y: 0, width: 1000, height: 800), vis = NSRect(x: 0, y: 0, width: 1000, height: 775)
    let size = NSSize(width: 200, height: 300)
    eq(menuOrigin(at: NSPoint(x: 100, y: 500), menu: size, screen: screen, visible: vis, dockReserve: 0), NSPoint(x: 100, y: 500), "в середине")
    eq(menuOrigin(at: NSPoint(x: 950, y: 100), menu: size, screen: screen, visible: vis, dockReserve: 0), NSPoint(x: 800, y: 300), "правый нижний угол")
    eq(menuOrigin(at: NSPoint(x: 100, y: 100), menu: size, screen: screen, visible: vis, dockReserve: 72), NSPoint(x: 100, y: 372), "над Доком")
    eq(menuOrigin(at: NSPoint(x: 100, y: 790), menu: size, screen: screen, visible: vis, dockReserve: 0), NSPoint(x: 100, y: 775), "под строкой меню")

    // перестановка строк
    eq(movingRow(["a", "b", "c", "d"], from: 0, to: 2), ["b", "a", "c", "d"], "вниз")
    eq(movingRow(["a", "b", "c", "d"], from: 3, to: 0), ["d", "a", "b", "c"], "наверх")
    eq(movingRow(["a", "b", "c", "d"], from: 1, to: 4), ["a", "c", "d", "b"], "в конец")
    eq(movingRow(["a", "b", "c"], from: 1, to: 1), ["a", "b", "c"], "на место")

    // модификаторы: Carbon ↔ NSEvent туда и обратно, значки в порядке macOS
    let all = UInt32(controlKey | optionKey | shiftKey | cmdKey)
    eq(carbonMods(eventFlags(carbon: all)), all, "туда-обратно")
    eq(eventFlags(carbon: UInt32(controlKey | optionKey)), [.control, .option], "⌃⌥ → флаги")
    eq(shortcutText(code: UInt32(kVK_ANSI_N), mods: all), "⌃⌥⇧⌘N", "значки")
    eq(shortcutTitle([kVK_ANSI_W, controlKey | optionKey]), "⌃⌥W", "кнопка сочетания")
    eq(shortcutTitle(nil), "—", "нет сочетания")
    eq(shortcutTitle([1]), "—", "битая запись")

    // заготовки
    check(starterText("html", lang: "ru").contains("<html lang=\"ru\">"), "html с языком")
    check(starterText("rtf", lang: "en").hasPrefix("{\\rtf1"), "rtf с заголовком")
    eq(starterText("sh", lang: "en"), "#!/bin/bash\n\n", "sh")
    eq(starterText("txt", lang: "en"), "", "txt пустой")

    // меню Finder и меню Blankly — один список с одним порядком и скрытием
    let order = ["md", "txt"], hidden = ["docx"]
    let blankly = menuFormats(lang: "en", order: order, hidden: hidden, available: { $0 != "xlsx" }).shown.map(\.format.ext)
    let finder = FormatPrefs.menuItems(groups: FinderSync.formats, folder: "x", order: order, hidden: hidden,
                                       available: { $0 != "xlsx" }).shown.map(\.ext)
    eq(finder, blankly, "меню Finder = меню Blankly")
    // md — первым по настройке; json встаёт за своим соседом по умолчанию (md), rtf — за txt
    check(!blankly.contains("docx") && !blankly.contains("xlsx") && blankly.first == "md", "скрытые и порядок")
    check(blankly.firstIndex(of: "txt")! + 1 == blankly.firstIndex(of: "rtf")!, "rtf за txt")

    // настройки: порядок и скрытые читаются одинаково
    let suite = "blankly-test-\(UUID().uuidString)"
    let ud = UserDefaults(suiteName: suite)!
    defer { ud.removePersistentDomain(forName: suite) }
    ud.set(["md"], forKey: FormatPrefs.orderKey)
    ud.set(["docx"], forKey: FormatPrefs.hiddenKey)
    ud.set(["sh"], forKey: FormatPrefs.shownKey)
    let st = FormatPrefs.stored(in: ud)
    eq(st.order, ["md"], "порядок")
    check(st.hidden.contains("docx") && !st.hidden.contains("sh") && st.hidden.contains("rb"), "скрытые с учётом скрытых по умолчанию")
    eq(FormatPrefs.stored(in: nil).order, [], "нет настроек")
}
