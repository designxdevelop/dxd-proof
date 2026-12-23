import PencilKit
import SwiftUI

/// Each image owns one canvas. The parent keys this view by the image ID.
struct MarkupCanvas: View {
    let image: UIImage
    @Binding var drawing: Data
    @State private var controls = CanvasControls()
    @State private var tool = MarkupTool.pen
    @State private var ink = Ink.red

    var body: some View {
        VStack(spacing: 0) {
            DrawingSurface(image: image, drawing: $drawing, controls: controls, tool: tool, ink: ink)
                .padding(10)
                .background(Color(uiColor: .secondarySystemBackground))
            HStack(spacing: 0) {
                ForEach(MarkupTool.allCases, id: \.self) { choice in
                    Button {
                        tool = choice
                    } label: {
                        Image(systemName: choice.symbol)
                            .frame(width: 36, height: 36)
                            .foregroundStyle(choice == tool ? Color(uiColor: .systemBackground) : .primary)
                            .background(choice == tool ? Color.primary : .clear, in: RoundedRectangle(cornerRadius: 10))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel(choice.rawValue)
                    .accessibilityAddTraits(choice == tool ? .isSelected : [])
                }
                Menu {
                    Picker("Ink color", selection: $ink) {
                        ForEach(Ink.allCases, id: \.self) { color in
                            Label(color.rawValue, systemImage: "circle.fill")
                                .tint(Color(uiColor: color.value))
                                .tag(color)
                        }
                    }
                    .labelStyle(.titleAndIcon)
                } label: {
                    Circle()
                        .fill(Color(uiColor: ink.value))
                        .frame(width: 22, height: 22)
                        .overlay(Circle().stroke(Color.secondary, lineWidth: 1))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Ink color")
                .accessibilityValue(ink.rawValue)
                .onChange(of: ink) { if tool == .eraser { tool = .pen } }

                Spacer(minLength: 0)
                Button("Undo", systemImage: "arrow.uturn.backward") { controls.history.undo() }
                    .disabled(!controls.canUndo)
                Button("Redo", systemImage: "arrow.uturn.forward") { controls.history.redo() }
                    .disabled(!controls.canRedo)
                Button("Fit image", systemImage: "arrow.down.right.and.arrow.up.left") {
                    controls.surface?.fitImage(animated: true)
                }
            }
            .labelStyle(.iconOnly)
            .buttonStyle(CanvasButtonStyle())
            .font(.system(size: 18, weight: .medium))
            .frame(maxWidth: 394)
            .padding(.vertical, 4)
        }
        .background(Color(uiColor: .systemBackground))
    }
}

private struct CanvasButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
            .foregroundStyle(.primary)
            .opacity(!enabled ? 0.25 : configuration.isPressed ? 0.5 : 1)
    }
}

private enum MarkupTool: String, CaseIterable {
    case pen = "Pen", marker = "Highlighter", eraser = "Eraser"

    var symbol: String {
        switch self {
        case .pen: "pencil.tip"
        case .marker: "highlighter"
        case .eraser: "eraser"
        }
    }

    func makeTool(ink: Ink, imageSize: CGSize) -> any PKTool {
        let unit = max(imageSize.width, imageSize.height) / 650
        switch self {
        case .pen: return PKInkingTool(.monoline, color: ink.value, width: max(1, unit * 2.5))
        case .marker: return PKInkingTool(.marker, color: ink.value, width: max(2, unit * 16))
        case .eraser: return PKEraserTool(.vector)
        }
    }
}

private enum Ink: String, CaseIterable {
    case red = "Vermilion", gold = "Yellow", blue = "Blue", black = "Black", white = "White"

    var value: UIColor {
        switch self {
        case .red: UIColor(red: 0.98, green: 0.23, blue: 0.11, alpha: 1)
        case .gold: UIColor(red: 1, green: 0.83, blue: 0, alpha: 1)
        case .blue: UIColor(red: 0, green: 0.36, blue: 0.95, alpha: 1)
        case .black: .black
        case .white: .white
        }
    }
}

@MainActor @Observable
private final class CanvasControls {
    weak var surface: ImageCanvas?
    let history = UndoManager()
    var canUndo = false
    var canRedo = false

    func updateHistory() {
        canUndo = history.canUndo
        canRedo = history.canRedo
    }
}

private struct DrawingSurface: UIViewRepresentable {
    let image: UIImage
    @Binding var drawing: Data
    let controls: CanvasControls
    let tool: MarkupTool
    let ink: Ink

    func makeUIView(context: Context) -> ImageCanvas {
        ImageCanvas(image: image, drawing: $drawing, controls: controls)
    }

    func updateUIView(_ view: ImageCanvas, context: Context) {
        view.drawing = $drawing
        view.select(tool, ink: ink)
    }
}

private final class ImageCanvas: UIView, PKCanvasViewDelegate {
    let controls: CanvasControls
    var drawing: Binding<Data>
    private let photo: UIImageView
    private let viewport = UIView()
    private let imageSize: CGSize
    private let canvas = PKCanvasView()
    private var currentTool: MarkupTool?
    private var currentInk: Ink?
    private var lastSize: CGSize = .zero

    // Keep PencilKit's actions separate from any text-field edits on this screen.
    override var undoManager: UndoManager? { controls.history }

    init(image: UIImage, drawing: Binding<Data>, controls: CanvasControls) {
        imageSize = image.size
        photo = UIImageView(image: image)
        self.drawing = drawing
        self.controls = controls
        super.init(frame: .zero)
        controls.surface = self
        viewport.clipsToBounds = true
        addSubview(viewport)
        viewport.addSubview(photo)
        addSubview(canvas)
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.overrideUserInterfaceStyle = .light
        canvas.drawingPolicy = .anyInput
        canvas.panGestureRecognizer.minimumNumberOfTouches = 2
        canvas.contentInsetAdjustmentBehavior = .never
        canvas.showsVerticalScrollIndicator = false
        canvas.showsHorizontalScrollIndicator = false
        canvas.bounces = false
        canvas.bouncesZoom = false
        canvas.contentSize = imageSize
        if !drawing.wrappedValue.isEmpty, let existing = try? PKDrawing(data: drawing.wrappedValue) {
            canvas.drawing = existing
        }
        canvas.delegate = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func select(_ tool: MarkupTool, ink: Ink) {
        guard currentTool != tool || currentInk != ink else { return }
        currentTool = tool
        currentInk = ink
        canvas.tool = tool.makeTool(ink: ink, imageSize: imageSize)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.size != lastSize, bounds.width > 0, bounds.height > 0,
              imageSize.width > 0, imageSize.height > 0 else { return }
        lastSize = bounds.size
        let fit = min(bounds.width / imageSize.width, bounds.height / imageSize.height)
        let size = CGSize(width: imageSize.width * fit, height: imageSize.height * fit)
        canvas.frame = CGRect(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2,
                              width: size.width, height: size.height)
        viewport.frame = canvas.frame
        canvas.maximumZoomScale = max(1, fit * 8)
        canvas.minimumZoomScale = fit
        fitImage(animated: false)
    }

    func fitImage(animated: Bool) {
        canvas.setZoomScale(canvas.minimumZoomScale, animated: animated)
        alignPhoto()
    }

    // Only PencilKit scrolls. The photo follows its viewport so strokes always
    // stay in original image coordinates, including after rotation or zoom.
    private func alignPhoto() {
        photo.frame = CGRect(x: -canvas.contentOffset.x,
                             y: -canvas.contentOffset.y,
                             width: imageSize.width * canvas.zoomScale,
                             height: imageSize.height * canvas.zoomScale)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) { alignPhoto() }
    func scrollViewDidZoom(_ scrollView: UIScrollView) { alignPhoto() }

    func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
        let result = canvasView.drawing
        let data = result.strokes.isEmpty ? Data() : result.dataRepresentation()
        if drawing.wrappedValue != data { drawing.wrappedValue = data }
        Task { @MainActor [controls] in controls.updateHistory() }
    }
}
