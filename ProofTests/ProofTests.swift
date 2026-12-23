import XCTest
import PencilKit
@testable import Proof

@MainActor
final class ProofTests: XCTestCase {
    private func directory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try FileManager.default.removeItem(at: directory) }
        return directory
    }

    func testReorderAndReload() throws {
        let folder = try directory()
        let library = Library(folder: folder)
        library.rename("Design fixes")
        let first = Shot(id: UUID(), title: "Login / start", note: "Move the link.")
        let second = Shot(id: UUID(), title: "Login / start", note: "Raise contrast.")
        library.append(first)
        library.append(second)
        library.move(by: -1)
        library.save()
        let saved = Library(folder: folder).review
        XCTAssertEqual(saved.shots.map(\.id), [second.id, first.id])
        XCTAssertTrue(saved.markdown.contains("01-Login-start.jpg\n\nRaise contrast."))
        XCTAssertTrue(saved.markdown.contains("02-Login-start.jpg\n\nMove the link."))
        XCTAssertTrue(saved.markdown.hasPrefix("# Design fixes"))
    }

    func testUnreadableManifestIsPreserved() throws {
        let folder = try directory()
        let url = folder.appending(path: "reviews.json")
        let badData = Data("invalid".utf8)
        try badData.write(to: url)
        let library = Library(folder: folder)
        XCTAssertTrue(library.unavailable)
        library.save()
        XCTAssertEqual(try Data(contentsOf: url), badData)
    }

    func testSwitchReviewAndDelete() throws {
        let folder = try directory()
        let library = Library(folder: folder)
        let first = Shot(id: UUID(), title: "Login")
        let other = Shot(id: UUID(), title: "Settings")
        try Data().write(to: first.imageURL(in: folder))
        library.append(first)
        let original = library.review.id
        library.open()
        library.append(other)
        library.open(original)
        XCTAssertEqual(library.selected, first.id)
        library.remove(wholeReview: true)
        XCTAssertFalse(FileManager.default.fileExists(atPath: first.imageURL(in: folder).path))
        XCTAssertEqual(Library(folder: folder).selected, other.id)
    }

    func testRenderInkAndSheet() throws {
        let folder = try directory()
        var shot = Shot(id: UUID(), title: "Layout", note: String(repeating: "line ", count: 100))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let rect = CGRect(x: 0, y: 0, width: 300, height: 600)
        let original = UIGraphicsImageRenderer(size: rect.size, format: format).pngData { ctx in
            UIColor.white.setFill()
            ctx.fill(rect)
        }
        try ImageStore.save(original, to: shot.imageURL(in: folder))
        let plain = try ReviewRenderer.marked(shot, folder: folder)
        let points = [50, 150, 250].map {
            PKStrokePoint(location: CGPoint(x: $0, y: 300), timeOffset: Double($0) / 500,
                          size: CGSize(width: 15, height: 15), opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2)
        }
        let stroke = PKStroke(ink: PKInk(.pen, color: .red), path: PKStrokePath(controlPoints: points, creationDate: Date()))
        shot.drawing = PKDrawing(strokes: [stroke]).dataRepresentation()
        let marked = try ReviewRenderer.marked(shot, folder: folder)
        XCTAssertNotEqual(marked, plain)
        XCTAssertEqual(UIImage(data: marked)?.size, rect.size)
        let data = try ReviewRenderer.sheet(Array(repeating: shot, count: 12), start: 0, total: 12,
                                            title: "App review", folder: folder)
        XCTAssertNotNil(UIImage(data: data))
        XCTAssertLessThan(data.count, 10 * 1024 * 1024)
    }

    func testMissingImageFailsExport() throws {
        let folder = try directory()
        XCTAssertThrowsError(try ReviewRenderer.marked(Shot(id: UUID(), title: "Gone"), folder: folder))
    }
}
