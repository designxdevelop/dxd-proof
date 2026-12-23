import SwiftUI
import UniformTypeIdentifiers

struct ExportView: View {
    let review: Review
    let folder: URL
    @Environment(\.dismiss) private var dismiss
    @State private var page = 0
    @State private var detailed = false
    @State private var jpeg: Data?
    @State private var notice: String?
    @State private var error: String?
    @State private var busy = false
    @State private var share: Package?
    private var count: Int { review.shots.count }
    private var perPage: Int { detailed || count > 12 ? 4 : count }
    private var pages: Int { (count + perPage - 1) / perPage }
    private var start: Int { page * perPage }
    private var end: Int { min(count, start + perPage) }
    private var pageKey: String { "\(page)-\(perPage)" }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if count > 4 && count <= 12 {
                    Picker("Layout", selection: Binding(get: { detailed }, set: { value in
                        page = 0
                        detailed = value
                        jpeg = nil
                    })) {
                        Text("One image").tag(false)
                        Text("Larger details").tag(true)
                    }.pickerStyle(.segmented)
                }
                if pages > 1 {
                    HStack {
                        Button("Previous", systemImage: "chevron.left") { change(-1) }.disabled(page == 0)
                        Spacer()
                        Text("Images \(start + 1)–\(end) of \(count)").font(.subheadline.monospacedDigit())
                        Spacer()
                        Button("Next", systemImage: "chevron.right") { change(1) }.disabled(page + 1 >= pages)
                    }.labelStyle(.iconOnly).buttonBorderShape(.circle).buttonStyle(.bordered)
                }
                Group {
                    if let jpeg, let image = UIImage(data: jpeg) {
                        Image(uiImage: image).resizable().scaledToFit()
                            .accessibilityLabel("Review with \(end - start) annotated images")
                    } else if let error {
                        Text(error).foregroundStyle(.secondary)
                    } else { ProgressView() }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
                .task(id: pageKey) {
                    await Task.yield()
                    guard !Task.isCancelled else { return }
                    notice = nil
                    error = nil
                    do {
                        jpeg = try ReviewRenderer.sheet(Array(review.shots[start..<end]), start: start,
                                                        total: count, title: review.displayTitle, folder: folder)
                    } catch { self.error = error.localizedDescription }
                }
                Text(notice ?? (pages > 1
                    ? "Paste each page into your coding agent’s chat before copying the next."
                    : "Paste the image into your coding agent’s chat. On a nearby Mac, use Universal Clipboard and ⌘V."))
                    .font(.subheadline).foregroundStyle(notice == nil ? Color.secondary : Color.orangeInk)
                    .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                Button {
                    guard let jpeg else { return }
                    copy([UTType.jpeg.identifier: jpeg])
                    notice = pages > 1 ? "Page \(page + 1) copied. Paste it before copying another." : "Review copied. Paste it into your coding agent’s chat."
                } label: {
                    Label(pages > 1 ? "Copy page \(page + 1) of \(pages)" : "Copy review", systemImage: "doc.on.doc")
                        .font(.headline).frame(maxWidth: .infinity, minHeight: 50)
                        .background(.white, in: .rect(cornerRadius: 10)).foregroundStyle(.black)
                }.disabled(jpeg == nil).opacity(jpeg == nil ? 0.5 : 1)
                HStack {
                    Button("Copy notes") {
                        copy([UTType.utf8PlainText.identifier: review.markdown])
                        notice = "All notes copied as Markdown."
                    }
                    Spacer()
                    Button { prepareFiles() } label: {
                        Label(busy ? "Preparing…" : "Share files", systemImage: "square.and.arrow.up")
                    }
                }.font(.subheadline.bold()).frame(minHeight: 44)
            }
            .padding(.horizontal, 20).padding(.bottom, 8)
            .navigationTitle("Export review").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .disabled(busy).interactiveDismissDisabled(busy)
            .sheet(item: $share) { package in ShareFiles(package: package) }
        }
    }

    private func change(_ offset: Int) {
        jpeg = nil
        page += offset
    }

    private func copy(_ item: [String: Any]) {
        UIPasteboard.general.setItems([item], options: [.localOnly: false, .expirationDate: Date().addingTimeInterval(600)])
    }

    private func prepareFiles() {
        busy = true
        Task {
            let temp = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
            defer { busy = false }
            do {
                try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
                let notes = temp.appending(path: "Review.md")
                try review.markdown.write(to: notes, atomically: true, encoding: .utf8)
                var files = [notes]
                for (i, shot) in review.shots.enumerated() {
                    await Task.yield()
                    let url = temp.appending(path: review.basename(i) + ".jpg")
                    try autoreleasepool {
                        try ReviewRenderer.marked(shot, folder: folder).write(to: url, options: .atomic)
                    }
                    files.append(url)
                }
                share = Package(id: temp, files: files)
            } catch {
                try? FileManager.default.removeItem(at: temp)
                notice = error.localizedDescription
            }
        }
    }
}

private struct Package: Identifiable {
    let id: URL
    let files: [URL]
}

private struct ShareFiles: UIViewControllerRepresentable {
    let package: Package

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: package.files, applicationActivities: nil)
        let directory = package.id
        controller.completionWithItemsHandler = { _, _, _, _ in
            try? FileManager.default.removeItem(at: directory)
        }
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
