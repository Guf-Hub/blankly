// Запуск: zsh test.sh. Аргумент 1 — папка Resources/templates.
import Foundation

let templatesDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Resources/templates"
let stringsDir = templatesDir + "/../Strings"
// у тестов своей папки Resources нет: строки берём прямо из исходников
stringsBundle = Bundle(path: stringsDir + "/app") ?? .main
FinderSync.stringsBundle = Bundle(path: stringsDir + "/finder") ?? .main
testNames()
testShortcuts()
testStrings(dir: stringsDir)
testLanguageChoice()
testFormatColumns()
testFormatOrder()
testDefaultHidden()
testCreation()
testTemplateLinksAndFormatList()
testReviewFixes()
testDotTemplates()
testReviewRest()
testAuditFixes()
testInfoPlistStrings(dir: stringsDir + "/app")
testTemplates(dir: templatesDir)

print(failures == 0 ? "OK: \(checks) проверок" : "FAILED: \(failures) из \(checks)")
exit(failures == 0 ? 0 : 1)
