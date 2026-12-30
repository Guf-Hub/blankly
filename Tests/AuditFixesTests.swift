import Foundation

// Перенос папки шаблонов, своя и чужая ссылка blankly://, текст запроса доступа к Finder.
func testAuditFixes() {
    withTempDir { dir in
        // новая папка шаблонов внутри текущей: копия ушла бы сама в себя
        let old = dir.appendingPathComponent("Templates"), inner = old.appendingPathComponent("A/B")
        let near = dir.appendingPathComponent("Templates 2")
        for d in [inner, near] { check((try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)) != nil, "папка") }
        check(isInside(inner, of: old), "подпапка — внутри")
        check(!isInside(near, of: old), "соседняя с похожим именем — не внутри")
        check(!isInside(dir, of: old), "родитель — не внутри")
        check(!isInside(near, of: dir.appendingPathComponent("нет")), "текущей папки ещё нет — переносить можно")
        // та же подпапка через ссылку
        let link = dir.appendingPathComponent("link")
        check((try? FileManager.default.createSymbolicLink(at: link, withDestinationURL: inner)) != nil, "ссылка")
        check(isInside(link, of: old), "подпапка через ссылку — внутри")
    }

    // ключ ссылки: ссылка расширения — своя, без ключа или с чужим — нет
    let suite = "blankly-test-\(UUID().uuidString)"
    guard let ud = UserDefaults(suiteName: suite) else { check(false, "нет defaults"); return }
    defer { ud.removePersistentDomain(forName: suite) }
    let folder = URL(fileURLWithPath: "/tmp", isDirectory: true)
    func trusted(_ token: String?) -> Bool {
        FinderSync.link(dir: folder, ext: "txt", token: token).map { LinkToken.isOurs($0, in: ud) } ?? false
    }
    check(!trusted(nil), "ключа ещё нет, ссылка без ключа — чужая")
    check(!trusted(""), "пустой ключ — чужая")
    LinkToken.ensure(in: ud)
    let token = ud.string(forKey: LinkToken.key)
    check(token?.isEmpty == false, "ключ создан")
    LinkToken.ensure(in: ud)
    eq(ud.string(forKey: LinkToken.key), token, "второй запуск ключ не меняет")
    check(trusted(token), "ссылка расширения — своя")
    check(!trusted(nil), "ссылка без ключа — чужая")
    check(!trusted("угадал"), "ссылка с чужим ключом — чужая")
}

// Запрос доступа к Finder переведён на все языки (dir — Resources/Strings/app)
func testInfoPlistStrings(dir: String) {
    var texts: [String] = []
    for code in allLangs {
        let table = NSDictionary(contentsOfFile: "\(dir)/\(code).lproj/InfoPlist.strings") as? [String: String]
        let text = table?["NSAppleEventsUsageDescription"] ?? ""
        check(!text.isEmpty, "\(code): нет текста запроса доступа к Finder")
        texts.append(text)
    }
    eq(Set(texts).count, allLangs.count, "тексты на разных языках различаются")
}
