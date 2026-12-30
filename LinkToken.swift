// Ключ в ссылках blankly:// от расширения Finder. Ссылку может открыть кто угодно (сайт, другая программа),
// а создать файл без вопроса можно только по своей. Ключ создаёт Blankly и хранит в defaults «app.blankly»,
// расширение его читает. Общий для приложения, расширения Finder и тестов.
import Foundation

enum LinkToken {
    static let key = "linkToken" // в defaults
    static let param = "key"     // в ссылке

    static func ensure(in d: UserDefaults) {
        if d.string(forKey: key)?.isEmpty != false { d.set(UUID().uuidString, forKey: key) }
    }

    static func isOurs(_ url: URL, in d: UserDefaults) -> Bool {
        guard let token = d.string(forKey: key), !token.isEmpty else { return false }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return items.first { $0.name == param }?.value == token
    }
}
