// Буфер обмена: есть ли что вставить новым файлом. Общий для Blankly и расширения Finder.
import AppKit

enum Clipboard {
    // Скопированный в Finder файл кладёт в буфер своё имя текстом и значок картинкой — вставлять тут нечего
    static func holdsFiles(_ pb: NSPasteboard) -> Bool {
        pb.canReadObject(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
    }

    // Непустой текст или картинка (данные картинки не читаем — только тип)
    static func hasContent(_ pb: NSPasteboard) -> Bool {
        if holdsFiles(pb) { return false }
        if let text = pb.string(forType: .string) { return !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        return pb.availableType(from: [.png, .tiff]) != nil
    }
}
