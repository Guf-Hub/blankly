// Порядок и скрытие форматов. Отдельный файл без глобальных let: его компилируют приложение,
// расширение Finder (оно видит только свой файл и не может подключить Core.swift) и тесты.
import Foundation

enum FormatPrefs {
    // Ключи в defaults «app.blankly»: оба — массивы расширений, "" — «Новая папка»
    static let orderKey = "formatOrder"
    static let hiddenKey = "hiddenFormats"
    // Включённые пользователем форматы из FormatList.hiddenByDefault
    static let shownKey = "shownFormats"

    // Что скрыто на деле: сохранённое скрытое + скрытые по умолчанию, которые не включали.
    // Формат, скрытый по умолчанию в новой версии, у всех появляется выключенным.
    static func hidden(stored: [String], shown: [String]) -> [String] {
        stored + FormatList.hiddenByDefault.filter { !stored.contains($0) && !shown.contains($0) }
    }

    // Порядок и скрытые из настроек Blankly; d — defaults «app.blankly» (у расширения Finder — через suiteName)
    static func stored(in d: UserDefaults?) -> (order: [String], hidden: [String]) {
        (d?.stringArray(forKey: orderKey) ?? [],
         hidden(stored: d?.stringArray(forKey: hiddenKey) ?? [], shown: d?.stringArray(forKey: shownKey) ?? []))
    }

    typealias Item = (ext: String, title: String, group: Int)

    // Пункты меню форматов — одни для меню Blankly и меню Finder: папка ("", группа 0) и форматы с номером группы
    // (группы дают разделители), без тех, что нечем открыть (available). ordered — все в порядке из настроек, shown — без скрытых.
    static func menuItems(groups: [[(ext: String, title: String)]], folder: String, order: [String], hidden: [String],
                          available: (String) -> Bool) -> (ordered: [Item], shown: [Item]) {
        var items: [Item] = [("", folder, 0)]
        for (i, g) in groups.enumerated() { items += g.map { ($0.ext, $0.title, i + 1) } }
        items = items.filter { available($0.ext) }
        let r = apply(items.map(\.ext), order: order, hidden: hidden)
        func pick(_ exts: [String]) -> [Item] { exts.compactMap { e in items.first { $0.ext == e } } }
        return (pick(r.ordered), pick(r.shown))
    }

    // exts — доступные форматы в порядке по умолчанию.
    // ordered — все они в сохранённом порядке; новый формат, которого там нет (появился в новой версии),
    // встаёт сразу за своим соседом по умолчанию (RTF — за «Текстом»), а не в конец;
    // shown — без скрытых. Скрыть всё нельзя: если скрыто всё, показываем все.
    static func apply(_ exts: [String], order: [String], hidden: [String]) -> (ordered: [String], shown: [String]) {
        var ordered: [String] = []
        for e in order where exts.contains(e) && !ordered.contains(e) { ordered.append(e) }
        for (i, e) in exts.enumerated() where !ordered.contains(e) {
            // ближайший предыдущий по умолчанию, который уже стоит в списке
            if let prev = exts[..<i].last(where: { ordered.contains($0) }), let at = ordered.firstIndex(of: prev) {
                ordered.insert(e, at: at + 1)
            } else {
                ordered.append(e)
            }
        }
        let shown = ordered.filter { !hidden.contains($0) }
        return (ordered, shown.isEmpty ? ordered : shown)
    }
}
