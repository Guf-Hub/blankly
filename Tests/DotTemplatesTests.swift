import Foundation

// Dot-шаблоны (.env, .gitignore, .vscode): видны в списке, служебное macOS — нет, имя нового файла — имя шаблона.
func testDotTemplates() {
    withTempDir { dir in
        do { try checkDotTemplates(in: dir) } catch { check(false, "dot-шаблоны: \(error)") }
    }
}

private func checkDotTemplates(in dir: URL) throws {
    let fm = FileManager.default
    let tdir = dir.appendingPathComponent("Templates")
    try fm.createDirectory(at: tdir.appendingPathComponent(".vscode"), withIntermediateDirectories: true)
    try fm.createDirectory(at: tdir.appendingPathComponent(".git"), withIntermediateDirectories: false) // шаблоны под git
    // служебное: Finder, AppleDouble, недокачанный из iCloud Drive, скрытый флагом Finder — не шаблоны
    for name in [".env", ".env.example", ".скрытый.txt", "Отчёт.txt",
                 ".DS_Store", ".localized", "._Отчёт.txt", ".Письмо.md.icloud", "флаг.txt"] {
        try Data("x".utf8).write(to: tdir.appendingPathComponent(name))
    }
    var flagged = tdir.appendingPathComponent("флаг.txt"), hidden = URLResourceValues()
    hidden.isHidden = true
    try flagged.setResourceValues(hidden)
    // порядок латиницы и кириллицы зависит от языка системы — сверяем без порядка
    eq(Set(templateItems(in: tdir).map(\.lastPathComponent)),
       [".env", ".env.example", ".vscode", ".скрытый.txt", "Отчёт.txt"], "список с dot-шаблонами")
    // тот же отбор при переносе папки шаблонов («Изменить…»): .env едет, .DS_Store и скрытое флагом — нет
    eq(Set(templateCandidates(in: tdir).map(\.lastPathComponent)),
       [".env", ".env.example", ".vscode", ".скрытый.txt", "Отчёт.txt"], "переезд папки")
    check(isDotTemplate(tdir.appendingPathComponent(".env")), ".env — dot-шаблон")
    check(!isDotTemplate(tdir.appendingPathComponent("Отчёт.txt")), "Отчёт.txt — обычный")

    // имя из окна: точка в начале остаётся (в отличие от cleanBase), пусто — имя шаблона
    eq(cleanDotName("  .env.local ", fallback: ".env"), ".env.local", "своё имя с точкой")
    eq(cleanDotName("", fallback: ".env"), ".env", "пусто — имя шаблона")
    eq(cleanDotName("..", fallback: ".env"), ".env", "только точки — имя шаблона")
    eq(cleanDotName(".a/b:c", fallback: ".env"), ".a-b-c", "слэш и двоеточие")
    eq(cleanDotName("env", fallback: ".env"), "env", "точку убрали — так и создаём")
    for (name, folder, base, ext) in [(".env.local", false, ".env", "local"), (".gitignore", false, ".gitignore", ""),
                                      (".vscode.d", true, ".vscode.d", "")] {
        let r = splitDotName(name, folder: folder)
        eq(r.base, base, "имя: \(name)")
        eq(r.ext, ext, "расширение: \(name)")
    }

    // имя нового файла — имя шаблона целиком; занятое нумеруется
    for (tpl, first, second) in [(".env", ".env", ".env 1"), (".env.example", ".env.example", ".env 1.example"),
                                 (".vscode", ".vscode", ".vscode 1")] {
        let (base, ext) = splitDotName(tpl, folder: tpl == ".vscode")
        let out = dir.appendingPathComponent("out" + tpl)
        try fm.createDirectory(at: out, withIntermediateDirectories: false)
        eq(freeURL(in: out, base: base, ext: ext).lastPathComponent, first, "имя из \(tpl)")
        try fm.createDirectory(at: out.appendingPathComponent(first), withIntermediateDirectories: false)
        eq(freeURL(in: out, base: base, ext: ext).lastPathComponent, second, "занято: \(tpl)")
    }
}
