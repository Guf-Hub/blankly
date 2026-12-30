import Foundation

let allLangs = supportedLangs.map { $0.code }

// Таблица языка прямо из файла: L() подставил бы английский вместо пропущенного перевода
func stringsTable(_ dir: String, _ code: String) -> [String: String] {
    NSDictionary(contentsOfFile: "\(dir)/\(code).lproj/Localizable.strings") as? [String: String] ?? [:]
}

// dir — Resources/Strings: app — строки Blankly, finder — расширения Finder
func testStrings(dir: String) {
    check(allLangs.count == 7, "ожидали 7 языков, а их \(allLangs.count)")
    for part in ["app", "finder"] { testTables("\(dir)/\(part)") }
    // L() и t(): нет языка или ключа — английский, потом сам ключ
    check(L("create", "xx") == "Create", "неизвестный язык должен давать английский")
    check(L("no_such_key", "de") == "no_such_key", "неизвестный ключ — сам ключ")
    check(L("create", "ru") == "Создать", "язык берётся выбранный, а не системный")
    check(FinderSync.t("newFile") != "newFile", "расширение находит свои строки")
    // формат-группы: у каждого формата есть название на каждом языке
    for code in allLangs {
        for f in formatGroups(lang: code).joined() { check(!f.title.isEmpty && !f.ext.isEmpty, "формат \(f.ext) / \(code)") }
    }
}

// Папки языков — ровно из supportedLangs; ключи и число %@ везде как в английском, пустых строк нет
private func testTables(_ dir: String) {
    let part = (dir as NSString).lastPathComponent
    let folders = ((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []).filter { $0.hasSuffix(".lproj") }
    check(Set(folders) == Set(allLangs.map { "\($0).lproj" }), "\(part): папки языков и supportedLangs расходятся")
    let en = stringsTable(dir, "en"), keys = Set(en.keys)
    check(!keys.isEmpty, "\(part): нет английских строк")
    func holes(_ s: String?) -> Int { (s ?? "").components(separatedBy: "%@").count - 1 }
    for code in allLangs {
        let table = stringsTable(dir, code)
        check(Set(table.keys) == keys, "\(part), \(code): ключи не совпадают с en — нет \(keys.subtracting(table.keys).sorted()), лишние \(Set(table.keys).subtracting(keys).sorted())")
        for (key, text) in table {
            check(!text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "\(part), \(code): «\(key)» пусто")
            // иначе String(format:) даст мусор
            check(holes(text) == holes(en[key]), "\(part), \(code): в «\(key)» другое число %@")
        }
    }
}

func testLanguageChoice() {
    // сохранённый язык из 1.3.1 работает как раньше, остальное — язык системы
    check(resolveLang(saved: "ru", preferred: ["en-US"]) == "ru", "сохранённый ru")
    check(resolveLang(saved: "en", preferred: ["ru-RU"]) == "en", "сохранённый en")
    check(resolveLang(saved: "ja", preferred: ["ru-RU"]) == "ja", "сохранённый ja")
    check(resolveLang(saved: "klingon", preferred: ["de-DE"]) == "de", "неизвестный сохранённый → система")
    check(resolveLang(saved: nil, preferred: ["ru-RU", "en-US"]) == "ru", "русский мак")
    check(resolveLang(saved: nil, preferred: ["fr-CA"]) == "fr", "fr-CA → fr")
    check(resolveLang(saved: nil, preferred: ["es-419"]) == "es", "es-419 → es")
    check(resolveLang(saved: nil, preferred: ["pt-BR", "de-AT"]) == "de", "первый поддерживаемый из списка")
    check(resolveLang(saved: nil, preferred: ["zh-Hans-CN"]) == "zh-Hans", "zh-Hans-CN")
    check(resolveLang(saved: nil, preferred: ["zh-CN"]) == "zh-Hans", "zh-CN")
    check(resolveLang(saved: nil, preferred: ["zh-Hant-TW"]) == "en", "zh-Hant → en")
    check(resolveLang(saved: nil, preferred: ["zh-TW"]) == "en", "zh-TW → en")
    check(resolveLang(saved: nil, preferred: ["zh-HK", "ja-JP"]) == "ja", "традиционный китайский пропускаем")
    check(resolveLang(saved: nil, preferred: ["ja-JP"]) == "ja", "ja-JP")
    check(resolveLang(saved: nil, preferred: ["it-IT"]) == "en", "неподдерживаемый → en")
    check(resolveLang(saved: nil, preferred: []) == "en", "пусто → en")
}
