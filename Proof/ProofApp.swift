import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

@main
struct ProofApp: App {
    @State private var library = Library()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            Workspace(library: library)
                .preferredColorScheme(.dark)
                .tint(.orangeInk)
        }
        .onChange(of: phase) { if phase != .active { library.save() } }
    }
}

extension Color {
    static let orangeInk = Color(red: 1, green: 0.36, blue: 0.17)
    static let paper = Color(white: 0.075)
}

struct ProofMark: View {
    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            var p = Path()
            p.move(to: .zero)
            p.addLine(to: CGPoint(x: w * 0.5, y: 0))
            p.addCurve(to: CGPoint(x: w * 0.5, y: h),
                       control1: CGPoint(x: w * 0.77, y: h * 0.3),
                       control2: CGPoint(x: w * 0.77, y: h * 0.7))
            p.addLine(to: CGPoint(x: 0, y: h))
            p.addQuadCurve(to: .zero, control: CGPoint(x: w * 0.62, y: h * 0.5))
            context.fill(p, with: .color(.orangeInk))
        }
        .aspectRatio(0.62, contentMode: .fit)
    }
}

struct Workspace: View {
    @Bindable var library: Library
    @State private var picking = false
    @State private var files = false
    @State private var photos: [PhotosPickerItem] = []
    @State private var progress: String?
    @State private var export: Review?
    @State private var deleting = false
    @State private var whole = false
    @FocusState private var field: Field?
    enum Field { case review, title, note }
    var stack: Review { library.review }
    var shots: [Shot] { stack.shots }

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width >= 700
            VStack(spacing: 0) {
                header
                Divider()
                if library.unavailable {
                    ContentUnavailableView("Reviews unavailable", systemImage: "folder.badge.questionmark")
                } else if shots.isEmpty {
                    welcome
                } else {
                    editor(wide: wide)
                }
            }
            .background(Color.paper.ignoresSafeArea())
        }
        .disabled(progress != nil || library.unavailable)
        .overlay {
            if let progress {
                ZStack {
                    Color.black.opacity(0.64).ignoresSafeArea()
                    ProgressView(progress).padding(24).background(.regularMaterial, in: .rect(cornerRadius: 16))
                }
            }
        }
        .photosPicker(isPresented: $picking, selection: $photos, selectionBehavior: .ordered, matching: .images)
        .onChange(of: photos) {
            let items = photos
            guard !items.isEmpty else { return }
            photos = []
            importImages(items.count) { i in
                guard let data = try await items[i].loadTransferable(type: Data.self) else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                return (data, nil)
            }
        }
        .fileImporter(isPresented: $files, allowedContentTypes: [.image], allowsMultipleSelection: true) { result in
            switch result {
            case .success(let urls):
                importImages(urls.count) { i in
                    let url = urls[i]
                    return try await Task.detached {
                        let scoped = url.startAccessingSecurityScopedResource()
                        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                        return (try Data(contentsOf: url), url.deletingPathExtension().lastPathComponent)
                    }.value
                }
            case .failure(let error): library.error = error.localizedDescription
            }
        }
        .sheet(item: $export) { snapshot in
            ExportView(review: snapshot, folder: library.folder)
        }
        .alert("Proof", isPresented: Binding(get: { library.error != nil }, set: { if !$0 { library.error = nil } })) {
            Button("OK") { library.error = nil }
        } message: { Text(library.error ?? "") }
        .alert(whole ? "Delete this review?" : "Remove this image?", isPresented: $deleting) {
            Button("Cancel", role: .cancel) {}
            Button(whole ? "Delete review" : "Remove", role: .destructive) {
                library.remove(wholeReview: whole)
            }
        } message: { Text("This also removes the associated notes and markup from Proof.") }
    }

    func importImages(_ count: Int, load: @escaping @MainActor (Int) async throws -> (Data, String?)) {
        guard count > 0, progress == nil else { return }
        progress = "Preparing images…"
        Task {
            var failures = [String]()
            var selectNext = true
            for i in 0..<count {
                progress = "Adding \(i + 1) of \(count)"
                do {
                    let (bytes, title) = try await load(i)
                    let name = title ?? String(format: "Screenshot %02d", shots.count + 1)
                    let shot = Shot(id: UUID(), title: String(name.prefix(70)))
                    let url = shot.imageURL(in: library.folder)
                    try await Task.detached { try ImageStore.save(bytes, to: url) }.value
                    library.append(shot, select: selectNext)
                    selectNext = false
                } catch { failures.append(error.localizedDescription) }
            }
            progress = nil
            if let reason = failures.first {
                library.error = "Couldn’t add \(failures.count) of \(count) images. \(reason)"
            }
        }
    }

    var header: some View {
        HStack(spacing: 10) {
            Menu {
                Button("New review", systemImage: "square.and.pencil") { field = nil; library.open() }.disabled(shots.isEmpty)
                Section("On this device") {
                    ForEach(library.reviews) { review in
                        Button {
                            field = nil
                            library.open(review.id)
                        } label: {
                            Label("\(review.displayTitle) · \(review.shots.count)",
                                  systemImage: stack.id == review.id ? "checkmark" : "square.stack")
                        }
                    }
                }
                Section {
                    Link(destination: URL(string: "https://designxdevelop.com/proof/")!) {
                        Label("Help and support", systemImage: "questionmark.circle")
                    }
                    Link(destination: URL(string: "https://designxdevelop.com/proof/privacy/")!) {
                        Label("Privacy policy", systemImage: "hand.raised")
                    }
                }
                if !shots.isEmpty {
                    Button("Delete review", systemImage: "trash", role: .destructive) {
                        whole = true
                        deleting = true
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    HStack(spacing: -3) {
                        ProofMark()
                        ProofMark().scaleEffect(x: -1)
                    }.frame(height: 19)
                    Text("Proof").font(.title3.bold()).tracking(-0.7)
                    Image(systemName: "chevron.down").font(.caption2.bold()).foregroundStyle(.secondary)
                }.frame(minHeight: 44)
            }.foregroundStyle(.white).accessibilityLabel("Reviews")
            Spacer()
            if field != nil {
                Button("Done") { field = nil }.fontWeight(.semibold).frame(minHeight: 44)
            } else if !shots.isEmpty {
                Menu {
                    Button("Choose photos", systemImage: "photo") { picking = true }
                    Button("Browse files", systemImage: "folder") { files = true }
                } label: {
                    Image(systemName: "plus").frame(width: 44, height: 44)
                }.foregroundStyle(.white).accessibilityLabel("Add images")
                Button { library.save(); export = stack } label: {
                    Label("Export", systemImage: "square.and.arrow.up")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(.black)
                        .padding(.horizontal, 15).frame(height: 38)
                        .background(.white, in: .rect(cornerRadius: 9))
                }.frame(minHeight: 44)
            } else {
                Text("DXD    /    REVIEW").font(.caption.monospaced()).foregroundStyle(.secondary)
            }
        }.padding(.horizontal, 18).padding(.vertical, 7)
    }

    var welcome: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ProofIllustration().aspectRatio(1.65, contentMode: .fit).padding(.bottom, 24)
                Text("Start a review").font(.system(size: 44, weight: .bold)).tracking(-1.9)
                    .minimumScaleFactor(0.7).lineLimit(1)
                Text("Mark up screenshots and add notes for your coding agent.")
                    .font(.body).foregroundStyle(.secondary).lineSpacing(3).padding(.top, 9).padding(.bottom, 32)
                Button { picking = true } label: {
                    Label("Choose photos", systemImage: "photo.on.rectangle")
                        .frame(maxWidth: .infinity, minHeight: 54).background(.white, in: .rect(cornerRadius: 10))
                }.foregroundStyle(.black)
                Button { files = true } label: {
                    Label("Browse files", systemImage: "folder").frame(maxWidth: .infinity, minHeight: 54)
                }.foregroundStyle(.white).padding(.top, 6)
            }
            .fontWeight(.semibold)
            .frame(maxWidth: 435).padding(.horizontal, 26).padding(.vertical, 32)
            .frame(maxWidth: .infinity)
        }.defaultScrollAnchor(.center)
    }

    @ViewBuilder func editor(wide: Bool) -> some View {
        let shot = shots[library.index]
        HStack(spacing: 0) {
            if wide {
                VStack(spacing: 0) {
                    reviewTitle
                    strip(vertical: true)
                    Divider()
                    details(shot)
                }.frame(width: 286)
                Divider()
            }
            VStack(spacing: 0) {
                if !wide && (field == nil || field == .review) { reviewTitle }
                ShotCanvas(shot: shot, folder: library.folder, drawing: binding(shot, \.drawing))
                    .id(shot.id)
                if !wide {
                    Divider()
                    details(shot)
                    if field == nil { strip(vertical: false) }
                }
            }
        }
    }

    var reviewTitle: some View {
        HStack {
            TextField("Review name", text: Binding(get: { stack.title }, set: library.rename))
                .font(.headline).focused($field, equals: .review).submitLabel(.done)
            Text(String(format: "%02d / %02d", library.index + 1, shots.count))
                .font(.caption.monospaced()).foregroundStyle(Color.orangeInk)
        }.padding(.horizontal, 18).frame(minHeight: 46)
    }

    func binding<T>(_ shot: Shot, _ key: WritableKeyPath<Shot,T>) -> Binding<T> {
        Binding(get: { shots.first(where: { $0.id == shot.id })?[keyPath: key] ?? shot[keyPath: key] },
                set: { value in library.edit(shot.id) { $0[keyPath: key] = value } })
    }

    func details(_ shot: Shot) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                TextField("Screenshot title", text: Binding(get: { shot.title }, set: { value in
                    library.edit(shot.id) { $0.title = String(value.prefix(70)) }
                })).font(.headline).focused($field, equals: .title)
                Menu {
                    Button("Move earlier", systemImage: "arrow.up") { library.move(by: -1) }.disabled(library.index == 0)
                    Button("Move later", systemImage: "arrow.down") { library.move(by: 1) }.disabled(library.index == shots.count - 1)
                    Button("Remove image", systemImage: "trash", role: .destructive) {
                        whole = false
                        deleting = true
                    }
                } label: {
                    Image(systemName: "ellipsis").frame(width: 44, height: 44)
                }.foregroundStyle(.secondary).accessibilityLabel("Image options")
            }
            TextField("Add a note…", text: Binding(get: { shot.note }, set: { value in
                library.edit(shot.id) { $0.note = String(value.prefix(500)) }
            }), axis: .vertical)
            .lineLimit(1...5).focused($field, equals: .note).font(.body)
            .accessibilityLabel("Image note")
            if field == .note {
                Text("\(shot.note.count) / 500").font(.caption.monospaced()).foregroundStyle(.secondary)
            }
        }.padding(.horizontal, 18).padding(.bottom, 16)
    }

    func strip(vertical: Bool) -> some View {
        ScrollViewReader { reader in
            ScrollView(vertical ? .vertical : .horizontal) {
                let layout = vertical ? AnyLayout(VStackLayout(spacing: 2)) : AnyLayout(HStackLayout(spacing: 6))
                layout {
                    ForEach(Array(shots.enumerated()), id: \.element.id) { index, shot in
                        let active = library.selected == shot.id
                        Button {
                            field = nil
                            library.selected = shot.id
                        } label: {
                            HStack(spacing: 12) {
                                Thumbnail(url: shot.imageURL(in: library.folder))
                                    .frame(width: vertical ? 46 : 48, height: vertical ? 64 : 48)
                                    .overlay(alignment: .bottomLeading) {
                                        if !vertical {
                                            Text("\(index + 1)").font(.caption2.monospaced()).padding(3)
                                                .background(.black.opacity(0.78))
                                        }
                                    }
                                if vertical {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(String(format: "%02d", index + 1)).font(.caption.monospaced()).foregroundStyle(Color.orangeInk)
                                        Text(shot.displayTitle).font(.subheadline.bold()).lineLimit(1)
                                        Text(shot.note.isEmpty ? (shot.drawing.isEmpty ? "No notes" : "Marked up") : shot.note)
                                            .font(.caption).lineLimit(1).foregroundStyle(.secondary)
                                    }
                                    Spacer(minLength: 0)
                                }
                            }
                            .padding(vertical ? 10 : 3)
                            .background(active && vertical ? Color.white.opacity(0.09) : .clear, in: .rect(cornerRadius: 8))
                            .overlay {
                                if active && !vertical { RoundedRectangle(cornerRadius: 6).stroke(Color.orangeInk, lineWidth: 2) }
                            }
                        }.buttonStyle(.plain).id(shot.id)
                            .accessibilityLabel("\(index + 1), \(shot.displayTitle)")
                            .accessibilityAddTraits(active ? .isSelected : [])
                    }
                }.padding(10)
            }.frame(height: vertical ? nil : 74)
            .onChange(of: library.selected, initial: true) {
                if let id = library.selected { reader.scrollTo(id, anchor: .center) }
            }
        }
    }
}

struct Thumbnail: View {
    let url: URL
    @State private var image: UIImage?
    var body: some View {
        Color.black.overlay {
            if let image { Image(uiImage: image).resizable().scaledToFit() }
        }.task(id: url) {
            let input = url
            let cg = await Task.detached { ImageStore.decode(input, maxPixels: 165) }.value
            image = cg.map { UIImage(cgImage: $0) }
        }
    }
}

struct ShotCanvas: View {
    let shot: Shot
    let folder: URL
    @Binding var drawing: Data
    @State private var image: UIImage?
    @State private var failed = false
    var body: some View {
        Group {
            if let image { MarkupCanvas(image: image, drawing: $drawing) }
            else if failed { ContentUnavailableView("Image unavailable", systemImage: "photo") }
            else { ProgressView() }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
        .task {
            let url = shot.imageURL(in: folder)
            let cg = await Task.detached { ImageStore.decode(url, maxPixels: 4096) }.value
            if let cg { image = UIImage(cgImage: cg) } else { failed = true }
        }
    }
}
