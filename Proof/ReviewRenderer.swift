import ImageIO
import PencilKit
import UIKit

@MainActor
enum ReviewRenderer {
    private static let paper = UIColor(white: 0.075, alpha: 1)
    private static let white = UIColor(white: 0.97, alpha: 1)
    private static let orange = UIColor(red: 1, green: 0.44, blue: 0.19, alpha: 1)

    private enum RenderError: LocalizedError {
        case unreadable(String), tooLarge

        var errorDescription: String? {
            switch self {
            case .unreadable(let name): "Couldn’t open “\(name)”. Try importing it again."
            case .tooLarge: "This image exceeds the 10 MB export limit. Try a smaller image."
            }
        }
    }

    /// Keep only the source and its geometry until it's time to paint each image.
    private struct Source {
        let shot: Shot
        let file: CGImageSource
        let size: CGSize

        init(_ shot: Shot, folder: URL) throws {
            guard let file = CGImageSourceCreateWithURL(shot.imageURL(in: folder) as CFURL, nil),
                  let info = CGImageSourceCopyPropertiesAtIndex(file, 0, nil) as? [CFString: Any],
                  let width = info[kCGImagePropertyPixelWidth] as? Int, width > 0,
                  let height = info[kCGImagePropertyPixelHeight] as? Int, height > 0 else {
                throw RenderError.unreadable(shot.displayTitle)
            }
            self.shot = shot
            self.file = file
            size = CGSize(width: width, height: height)
        }

        // Bound the layout weight of panoramas and scrolling screenshots, never the image itself.
        var weight: CGFloat { min(2, max(0.4, size.width / size.height)) }

        @MainActor
        func paint(in box: CGRect, scale: CGFloat) throws {
            let fit = min(box.width / size.width, box.height / size.height)
            let rect = CGRect(x: box.midX - size.width * fit / 2, y: box.midY - size.height * fit / 2,
                              width: size.width * fit, height: size.height * fit)
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: Int(ceil(max(size.width, size.height) * min(1, fit * scale)))
            ]
            guard let image = CGImageSourceCreateThumbnailAtIndex(file, 0, options as CFDictionary) else {
                throw RenderError.unreadable(shot.displayTitle)
            }
            UIColor.white.setFill()
            UIRectFill(rect)
            UIImage(cgImage: image).draw(in: rect)
            if !shot.drawing.isEmpty {
                let ink = try PKDrawing(data: shot.drawing)
                ink.image(from: CGRect(origin: .zero, size: size), scale: fit * scale).draw(in: rect)
            }
        }
    }

    private struct Label {
        let text: NSAttributedString
        let rect: CGRect
        static let options: NSStringDrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]

        init(_ string: String, _ font: UIFont, _ color: UIColor, x: CGFloat, y: CGFloat, width: CGFloat) {
            text = NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: color])
            let bounds = text.boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude),
                                           options: Self.options, context: nil)
            rect = CGRect(x: x, y: y, width: width, height: ceil(bounds.height) + 2)
        }
    }

    static func sheet(_ entries: [Shot], start: Int, total: Int, title: String, folder: URL) throws -> Data {
        guard !entries.isEmpty else { throw CocoaError(.fileReadUnknown) }
        let sources = try entries.map { try Source($0, folder: folder) }
        let mean = sources.map(\.weight).reduce(0, +) / CGFloat(sources.count)
        // Phone captures read side by side. Wider images share two rows.
        let columns: Int
        if sources.count > 4 {
            columns = mean < 0.75 ? min(4, (sources.count + 1) / 2) : 3
        } else {
            columns = mean < 0.75 ? sources.count : (sources.count + 1) / 2
        }
        let gap: CGFloat = 24
        let margin: CGFloat = 32
        let contentWidth = max(680, CGFloat(columns) * 600 * sqrt(mean))
        let width = contentWidth + 2 * margin
        let heading = Label(title, .systemFont(ofSize: 34, weight: .bold), white,
                            x: margin, y: margin, width: contentWidth)
        var labels = [heading]
        var images: [(Source, CGRect)] = []
        var y = heading.rect.maxY + 30
        let digits = max(2, String(total).count)
        let mono = UIFont.monospacedSystemFont(ofSize: 19, weight: .semibold)
        let indexWidth = CGFloat(digits) * 12 + 14

        for first in stride(from: 0, to: sources.count, by: columns) {
            let row = sources[first..<min(first + columns, sources.count)]
            let rowWeight = row.map(\.weight).reduce(0, +)
            let available = contentWidth - CGFloat(row.count - 1) * gap
            // A lone portrait after two landscapes shouldn't dominate the whole sheet.
            let height = floor(min(1200, available / rowWeight))
            let bottom = y + height
            var next = bottom
            var x = margin + floor((available - height * rowWeight) / 2)
            for (index, source) in row.enumerated() {
                let w = floor(height * source.weight)
                images.append((source, CGRect(x: x, y: y, width: w, height: height)))
                let number = String(format: "%0*d", digits, start + first + index + 1)
                labels.append(Label(number, mono, orange, x: x, y: bottom + 18, width: indexWidth))
                let name = Label(source.shot.displayTitle, .systemFont(ofSize: 23, weight: .bold), white,
                                 x: x + indexWidth, y: bottom + 15, width: w - indexWidth)
                labels.append(name)
                let note = Label(source.shot.note, .systemFont(ofSize: 21), UIColor(white: 0.84, alpha: 1),
                                 x: x, y: name.rect.maxY + 6, width: w)
                labels.append(note)
                next = max(next, note.rect.maxY)
                x += w + gap
            }
            y = next + margin
        }

        let scale = min(3, 4800 / max(width, y), sqrt(10_000_000 / (width * y)))
        return try render(size: CGSize(width: width, height: y), scale: scale) {
            for (source, box) in images {
                try autoreleasepool { try source.paint(in: box, scale: scale) }
            }
            for label in labels {
                label.text.draw(with: label.rect, options: Label.options, context: nil)
            }
        }
    }

    static func marked(_ shot: Shot, folder: URL) throws -> Data {
        let source = try Source(shot, folder: folder)
        return try render(size: source.size, scale: 1) {
            try source.paint(in: CGRect(origin: .zero, size: source.size), scale: 1)
        }
    }

    private static func render(size: CGSize, scale: CGFloat, paint: () throws -> Void) throws -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = true
        format.preferredRange = .standard
        var failure: Error?
        let result = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
                paper.setFill()
                context.fill(CGRect(origin: .zero, size: size))
                context.cgContext.interpolationQuality = .high
                do { try paint() } catch { failure = error }
            }
        }
        if let failure { throw failure }
        for quality: CGFloat in [0.95, 0.85, 0.7, 0.5, 0.35] {
            if let data = result.jpegData(compressionQuality: quality), data.count < 10 * 1024 * 1024 {
                return data
            }
        }
        throw RenderError.tooLarge
    }
}
