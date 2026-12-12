import Foundation
import AppKit
import Carbon.HIToolbox

// Имя из поля ввода, свои шаблоны, копия шаблона поверх занятого имени, модификаторы сочетаний, буфер обмена.
func testReviewFixes() {
    // имя из поля ввода
    eq(cleanBase("Заметки .txt", ext: "txt", fallback: "F"), "Заметки", "пробел перед расширением")
    eq(cleanBase("  Отчёт.TXT ", ext: "txt", fallback: "F"), "Отчёт", "регистр расширения")
    eq(cleanBase("a/b:c", ext: "md", fallback: "F"), "a-b-c", "слэш и двоеточие")
    eq(cleanBase("..скрытый", ext: "md", fallback: "F"), "скрытый", "точки в начале")
    eq(cleanBase(".txt", ext: "txt", fallback: "F"), "F", "только расширение")
    eq(cleanBase("  ", ext: "", fallback: "Папка"), "Папка", "пусто")
    eq(cleanBase("Проект .md", ext: "", fallback: "F"), "Проект .md", "папка: расширение не отрезаем")

    // строка для AppleScript
    eq(appleScriptQuoted(#"a"b\c"#), #"a\"b\\c"#, "кавычка и обратный слэш")

    // модификаторы: главному нужна ⌃ или ⌥ (⌘C нельзя), формату — ⌃⌥
    let cmd = UInt32(cmdKey), ctrl = UInt32(controlKey), opt = UInt32(optionKey), shift = UInt32(shiftKey)
    eq(missingModifier(cmd, owner: "main"), "needMod", "⌘ — нельзя")
    eq(missingModifier(cmd | shift, owner: "main"), "needMod", "⌘⇧ — нельзя")
    eq(missingModifier(ctrl | opt, owner: "main"), nil, "⌃⌥ — можно")
    eq(missingModifier(cmd | opt, owner: "main"), nil, "⌘⌥ — можно")
    eq(missingModifier(ctrl, owner: "main"), nil, "⌃ — можно")
    eq(missingModifier(ctrl, owner: "txt"), "needCtrlOpt", "формату ⌃ мало")
    eq(missingModifier(ctrl | opt | shift, owner: "txt"), nil, "формату ⌃⌥⇧ — можно")

    withTempDir { dir in
        let fm = FileManager.default
        // свои шаблоны: папка, файл с расширением, ссылки на них — да; без расширения, битая ссылка — нет
        // (dot-шаблоны вроде .скрытый.txt — в DotTemplatesTests.swift)
        let tdir = dir.appendingPathComponent("Templates"), far = dir.appendingPathComponent("far")
        try! fm.createDirectory(at: tdir.appendingPathComponent("Папка"), withIntermediateDirectories: true)
        try! fm.createDirectory(at: far.appendingPathComponent("Проект"), withIntermediateDirectories: true)
        try! Data("x".utf8).write(to: far.appendingPathComponent("Письмо.md"))
        try! Data("x".utf8).write(to: tdir.appendingPathComponent("Отчёт.txt"))
        try! Data("x".utf8).write(to: tdir.appendingPathComponent("БезРасширения"))
        try! Data("x".utf8).write(to: tdir.appendingPathComponent(".скрытый.txt"))
        try! fm.createSymbolicLink(at: tdir.appendingPathComponent("ссылка-папка"), withDestinationURL: far.appendingPathComponent("Проект"))
        try! fm.createSymbolicLink(at: tdir.appendingPathComponent("ссылка.md"), withDestinationURL: far.appendingPathComponent("Письмо.md"))
        try! fm.createSymbolicLink(at: tdir.appendingPathComponent("битая.md"), withDestinationURL: far.appendingPathComponent("нет.md"))
        eq(templateItems(in: tdir).map(\.lastPathComponent).filter { !$0.hasPrefix(".") }, ["Отчёт.txt", "Папка", "Письмо.md", "Проект"], "список шаблонов")

        // имя успели занять между выбором и копией: копия не начинается, чужое цело
        let tpl = dir.appendingPathComponent("tpl")
        try! fm.createDirectory(at: tpl, withIntermediateDirectories: false)
        try! Data("{name}".utf8).write(to: tpl.appendingPathComponent("a.txt"))
        let busy = dir.appendingPathComponent("Занято")
        try! fm.createDirectory(at: busy, withIntermediateDirectories: false)
        try! Data("чужое".utf8).write(to: busy.appendingPathComponent("мой.txt"))
        check((try? copyTemplate(from: tpl, to: busy, name: "X")) == nil, "копия в занятое имя должна упасть")
        eq((try? String(contentsOf: busy.appendingPathComponent("мой.txt"), encoding: .utf8)) ?? "", "чужое", "чужая папка цела")
        let busyFile = dir.appendingPathComponent("занят.txt")
        try! Data("чужое".utf8).write(to: busyFile)
        check((try? copyTemplate(from: tpl.appendingPathComponent("a.txt"), to: busyFile, name: "X")) == nil, "файл в занятое имя")
        eq((try? String(contentsOf: busyFile, encoding: .utf8)) ?? "", "чужое", "чужой файл цел")

        // сбой посреди копии (два файла дают одно имя) — недоделанная копия убрана
        try! Data("1".utf8).write(to: tpl.appendingPathComponent("{name}.md"))
        try! Data("2".utf8).write(to: tpl.appendingPathComponent("X.md"))
        let out = dir.appendingPathComponent("Out")
        check((try? copyTemplate(from: tpl, to: out, name: "X")) == nil, "столкновение имён внутри шаблона")
        check(!fm.fileExists(atPath: out.path), "недоделанная копия убрана")
    }

    // буфер: файл из Finder (ссылка на файл + имя текстом) — вставлять нечего; просто текст — есть
    let pb = NSPasteboard(name: NSPasteboard.Name("blankly-test-\(UUID().uuidString)"))
    defer { pb.releaseGlobally() }
    pb.clearContents()
    pb.writeObjects([URL(fileURLWithPath: "/tmp/a.txt") as NSURL])
    pb.addTypes([.string], owner: nil)
    pb.setString("a.txt", forType: .string)
    check(Clipboard.holdsFiles(pb), "файл в буфере распознан")
    check(!Clipboard.hasContent(pb), "файл из Finder — не текст для вставки")
    pb.clearContents()
    pb.setString("текст", forType: .string)
    check(Clipboard.hasContent(pb), "текст в буфере")
    pb.clearContents()
    pb.setString("  \n", forType: .string)
    check(!Clipboard.hasContent(pb), "пробелы — пусто")
}
