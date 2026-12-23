import Foundation
import ImageIO
import UniformTypeIdentifiers
import Observation

struct Shot: Codable, Identifiable, Sendable {
    let id: UUID
    var title: String
    var note = ""
    var drawing = Data()
    var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Screenshot" : trimmed
    }
    func imageURL(in folder: URL) -> URL { folder.appending(path: id.uuidString + ".png") }
}

struct Review: Codable, Identifiable, Sendable {
    var id = UUID()
    var title: String
    var shots: [Shot] = []
    var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Untitled review" : trimmed
    }
    func basename(_ index: Int) -> String {
        let words = shots[index].displayTitle.split { !$0.isLetter && !$0.isNumber }
        let slug = String(words.joined(separator: "-").prefix(50))
        return String(format: "%02d-", index + 1) + (slug.isEmpty ? "Screenshot" : slug)
    }
    var markdown: String {
        let sections = shots.enumerated().map { index, shot in
            let heading = "## \(index + 1). \(shot.displayTitle)"
            let note = shot.note.trimmingCharacters(in: .whitespacesAndNewlines)
            let reference = "Image: \(basename(index)).jpg"
            return [heading, reference, note].filter { !$0.isEmpty }.joined(separator: "\n\n")
        }
        return (["# \(displayTitle)"] + sections).joined(separator: "\n\n")
    }
}

enum ImageStore {
    static func decode(_ url: URL, maxPixels: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return thumbnail(source, maxPixels)
    }

    private static func thumbnail(_ source: CGImageSource, _ size: Int) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: size,
            kCGImageSourceShouldCacheImmediately: true
        ] as CFDictionary)
    }

    // Bake orientation once. The canvas and renderer then share a single pixel space.
    static func save(_ data: Data, to url: URL) throws {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = thumbnail(source, 4096) else { throw CocoaError(.fileReadCorruptFile) }
        let bytes = NSMutableData()
        guard let writer = CGImageDestinationCreateWithData(bytes, UTType.png.identifier as CFString, 1, nil)
        else { throw CocoaError(.fileWriteUnknown) }
        CGImageDestinationAddImage(writer, image, nil)
        guard CGImageDestinationFinalize(writer) else { throw CocoaError(.fileWriteUnknown) }
        try (bytes as Data).write(to: url, options: .atomic)
    }
}

@MainActor @Observable
final class Library {
    let folder: URL
    private(set) var reviews: [Review] = []
    var selected: UUID?
    var error: String?
    private(set) var unavailable = false
    private var pending: Task<Void, Never>?
    private var manifest: URL { folder.appending(path: "reviews.json") }
    var review: Review { reviews.first ?? Review(title: "New review") }
    var index: Int { review.shots.firstIndex { $0.id == selected } ?? 0 }

    init(folder: URL = URL.applicationSupportDirectory.appending(path: "Proof")) {
        self.folder = folder
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: manifest.path) {
                reviews = try JSONDecoder().decode([Review].self, from: Data(contentsOf: manifest))
            }
            if reviews.isEmpty { reviews = [Review(title: "New review")] }
            selected = review.shots.first?.id
        } catch {
            unavailable = true
            self.error = "Couldn’t open your reviews. Your files were left in place. \(error.localizedDescription)"
        }
    }

    func save() {
        pending?.cancel()
        guard !unavailable else { return }
        do {
            try JSONEncoder().encode(reviews).write(to: manifest, options: .atomic)
        } catch { self.error = "Couldn’t save changes. \(error.localizedDescription)" }
    }

    private func scheduleSave() {
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            if !Task.isCancelled { self?.save() }
        }
    }

    func rename(_ title: String) {
        reviews[0].title = String(title.prefix(70))
        scheduleSave()
    }

    func edit(_ id: UUID, change: (inout Shot) -> Void) {
        guard let i = review.shots.firstIndex(where: { $0.id == id }) else { return }
        change(&reviews[0].shots[i])
        scheduleSave()
    }

    func append(_ shot: Shot, select: Bool = true) {
        reviews[0].shots.append(shot)
        if select { selected = shot.id }
        save()
    }

    func move(by offset: Int) {
        let i = index
        guard review.shots.indices.contains(i + offset) else { return }
        reviews[0].shots.swapAt(i, i + offset)
        save()
    }

    func open(_ id: UUID? = nil) {
        if let id, let i = reviews.firstIndex(where: { $0.id == id }) {
            guard i != 0 else { return }
            let other = reviews.remove(at: i)
            if review.shots.isEmpty { reviews.removeFirst() }
            reviews.insert(other, at: 0)
        } else if !review.shots.isEmpty {
            reviews.insert(Review(title: "Review \(reviews.count + 1)"), at: 0)
        }
        selected = review.shots.first?.id
        save()
    }

    func remove(wholeReview: Bool) {
        guard !review.shots.isEmpty else { return }
        let before = reviews
        let previous = index
        let removed = wholeReview ? review.shots : [review.shots[previous]]
        if wholeReview {
            reviews.removeFirst()
            if reviews.isEmpty { reviews.append(Review(title: "New review")) }
        } else {
            reviews[0].shots.remove(at: previous)
        }
        do {
            try JSONEncoder().encode(reviews).write(to: manifest, options: .atomic)
        } catch {
            reviews = before
            self.error = "Couldn’t save the deletion. \(error.localizedDescription)"
            return
        }
        do {
            let next = wholeReview ? 0 : min(previous, review.shots.count - 1)
            selected = review.shots.isEmpty ? nil : review.shots[next].id
            for shot in removed { try FileManager.default.removeItem(at: shot.imageURL(in: folder)) }
        } catch {
            self.error = "Couldn’t finish deleting. \(error.localizedDescription)"
        }
    }
}
