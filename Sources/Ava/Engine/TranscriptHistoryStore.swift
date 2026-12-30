import Foundation

// MARK: - Persistent Transcript History

public struct TranscriptItem: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public let createdAt: Date
    public var text: String
    public let words: [TimedWord]
    public let languageCode: String
    public let durationSeconds: Double
    public let sourceName: String // "Live Dictation" or filename
    public let speedMultiplier: Double?

    public init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        text: String,
        words: [TimedWord],
        languageCode: String,
        durationSeconds: Double,
        sourceName: String = "Live Dictation",
        speedMultiplier: Double? = nil
    ) {
        self.id = id
        self.createdAt = createdAt
        self.text = text
        self.words = words
        self.languageCode = languageCode
        self.durationSeconds = durationSeconds
        self.sourceName = sourceName
        self.speedMultiplier = speedMultiplier
    }

    public var preview: String {
        let trimmed = text.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "(Empty transcript)" : trimmed
    }

    public var wordCount: Int {
        text.split { $0.isWhitespace || $0.isNewline }.count
    }
}

@MainActor
public final class TranscriptHistoryStore: ObservableObject {
    @Published public private(set) var items: [TranscriptItem] = []
    private let fileURL: URL

    public init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("Ava", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.fileURL = dir.appendingPathComponent("history.json")
        load()
    }

    public func add(_ item: TranscriptItem) {
        items.insert(item, at: 0)
        if items.count > 200 {
            items = Array(items.prefix(200))
        }
        save()
    }

    public func updateText(id: UUID, newText: String) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].text = newText
        save()
    }

    public func delete(id: UUID) {
        items.removeAll { $0.id == id }
        save()
    }

    public func clearAll() {
        items.removeAll()
        save()
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([TranscriptItem].self, from: data) else {
            items = []
            return
        }
        items = decoded
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(items) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
