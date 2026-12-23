// Simulator-only artwork for App Store screenshots. Keep outside the shipping target.
import PencilKit
import UIKit

@MainActor
func makeStoreLibrary() throws -> Library {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let library = Library(folder: folder)
    guard !library.unavailable else { throw CocoaError(.fileWriteUnknown) }
    library.rename("Trail guide review")
    let art = TrailGuide()
    let screens: [(String, String, CGRect, () -> Void)] = [
        ("Trail map", "Make the trailhead pin larger and label it “Start”.",
         CGRect(x: 71, y: 391, width: 84, height: 69), art.map),
        ("Trail details", "Show the elevation gain in feet next to the distance.",
         CGRect(x: 144, y: 465, width: 125, height: 79), art.detail),
        ("Saved trails", "Add a sort option next to the trail count.",
         CGRect(x: 13, y: 125, width: 143, height: 52), art.saved)
    ]
    for (index, screen) in screens.enumerated() {
        let shot = Shot(id: UUID(), title: screen.0, note: screen.1, drawing: art.loop(screen.2))
        let data = art.render(screen.3)
        try data.write(to: shot.imageURL(in: folder), options: .atomic)
        library.append(shot, select: index == 0)
    }
    if library.error != nil { throw CocoaError(.fileWriteUnknown) }
    return library
}

@MainActor
private struct TrailGuide {
    let scale: CGFloat = 3
    let frame = CGRect(x: 0, y: 0, width: 420, height: 774)
    let paper = UIColor(red: 0.984, green: 0.976, blue: 0.95, alpha: 1)
    let ink = UIColor(red: 0.064, green: 0.18, blue: 0.16, alpha: 1)
    let subtle = UIColor(red: 0.32, green: 0.39, blue: 0.35, alpha: 1)
    let teal = UIColor(red: 0.01, green: 0.34, blue: 0.31, alpha: 1)

    func render(_ draw: () -> Void) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = true
        return UIGraphicsImageRenderer(bounds: frame, format: format).pngData { _ in
            paper.setFill()
            UIRectFill(frame)
            draw()
        }
    }

    // The drawing is real editable ink, separate from the screen PNG.
    func loop(_ rect: CGRect) -> Data {
        var points: [PKStrokePoint] = []
        for i in 0...104 {
            let t = CGFloat(i) / 104
            let a = -1.0 - t * 7.12
            let rx = rect.width * 0.5 * (1 + 0.034 * sin(a * 3.0) - 0.047 * t)
            let ry = rect.height * 0.5 * (1 + 0.042 * cos(a * 4.0) + 0.10 * t)
            let x = rect.midX + cos(a) * rx + t * 2
            let y = rect.midY + sin(a) * ry - cos(a) * 3.5 + t * 5.5
            let width = scale * (4.6 + sin(a - 1) * 0.86)
            let point = PKStrokePoint(location: CGPoint(x: x * scale, y: y * scale), timeOffset: Double(t) * 0.73,
                                      size: CGSize(width: width, height: width), opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2)
            points.append(point)
        }
        let path = PKStrokePath(controlPoints: points, creationDate: Date(timeIntervalSince1970: 0))
        let color = UIColor(red: 1, green: 0.23, blue: 0.066, alpha: 1)
        return PKDrawing(strokes: [PKStroke(ink: PKInk(.monoline, color: color), path: path)]).dataRepresentation()
    }

    func label(_ text: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat,
               _ weight: UIFont.Weight = .medium, _ color: UIColor? = nil, mono: Bool = false) {
        let font = mono ? UIFont.monospacedSystemFont(ofSize: size, weight: weight) : UIFont.systemFont(ofSize: size, weight: weight)
        (text as NSString).draw(at: CGPoint(x: x, y: y), withAttributes: [
            .font: font, .foregroundColor: color ?? ink, .kern: mono ? 0.75 : (size > 25 ? -1.0 : -0.2)
        ])
    }

    func symbol(_ name: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat = 21, _ color: UIColor? = nil) {
        let style = UIImage.SymbolConfiguration(pointSize: size, weight: .medium)
        guard let image = UIImage(systemName: name, withConfiguration: style)?.withTintColor(color ?? ink, renderingMode: .alwaysOriginal) else { return }
        image.draw(at: CGPoint(x: x - image.size.width / 2, y: y - image.size.height / 2))
    }

    func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: UIColor) {
        color.setFill()
        UIBezierPath(ovalIn: CGRect(x: x-r, y: y-r, width: 2*r, height: 2*r)).fill()
    }

    func rule(_ y: CGFloat) {
        ink.withAlphaComponent(0.18).setFill()
        UIRectFill(CGRect(x: 25, y: y, width: 370, height: 1))
    }

    func path(_ points: [(CGFloat, CGFloat)]) -> UIBezierPath {
        let p = UIBezierPath()
        for (i, pair) in points.enumerated() {
            let at = CGPoint(x: pair.0, y: pair.1)
            if i == 0 { p.move(to: at) } else { p.addLine(to: at) }
        }
        p.lineJoinStyle = .round
        p.lineCapStyle = .round
        return p
    }

    func bar(_ active: Int) {
        rule(681)
        for (i, item) in [("map", "Explore"), ("bookmark", "Saved"), ("book.closed", "Journal")].enumerated() {
            let x = CGFloat(72 + i * 138)
            let color = active == i ? teal : subtle.withAlphaComponent(0.8)
            symbol(item.0 + (i == active ? ".fill" : ""), x, 711, 21, color)
            let offset: CGFloat = [23, 18, 23][i]
            label(item.1, x - offset, 728, 13, active == i ? .bold : .medium, color)
        }
        ink.setFill()
        UIBezierPath(roundedRect: CGRect(x: 140, y: 762, width: 140, height: 5), cornerRadius: 3).fill()
    }

    func map() {
        let ctx = UIGraphicsGetCurrentContext()!
        ctx.saveGState()
        let region = CGRect(x: 0, y: 0, width: 420, height: 493)
        ctx.clip(to: region)
        UIColor(red: 0.859, green: 0.892, blue: 0.77, alpha: 1).setFill()
        UIRectFill(region)
        // Distorted contour rings in three irregularly spaced basins.
        for (cx, cy, radius) in [(44.0, 113.0, 214.0), (380.0, 439.0, 275.0), (319.0, 31.0, 130.0), (44.0, 420.0, 133.0)] {
            let n = Int(radius / 7)
            for k in (1...n).reversed() {
                let p = UIBezierPath()
                for i in 0...145 {
                    let a = Double(i) * 2 * Double.pi / 145
                    let b = a + Double(k) * 0.013
                    let r = Double(k) * 7 * (1 + 0.117 * sin(3*b) + 0.079 * cos(5*b) + 0.024 * sin(11*b))
                    let pt = CGPoint(x: cx + r * cos(a) * 0.92 + sin(a) * r * 0.18, y: cy + r * sin(a))
                    if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                }
                if k == n || k == n / 2 {
                    teal.withAlphaComponent(0.076).setFill()
                    p.fill()
                }
                p.lineWidth = k.isMultiple(of: 5) ? 1.1 : 0.64
                ink.withAlphaComponent(k.isMultiple(of: 5) ? 0.31 : 0.19).setStroke()
                p.stroke()
            }
        }
        let lake = path([(121,340),(137,325),(142,301),(165,271),(178,259),(192,238),(210,222),(228,216),
                         (243,193),(263,180),(281,182),(284,195),(271,210),(273,227),(256,242),(242,258),
                         (234,277),(200,293),(180,313),(159,319),(145,345),(129,351)])
        lake.close()
        UIColor(red: 0.38, green: 0.68, blue: 0.71, alpha: 1).setFill()
        lake.fill()
        teal.withAlphaComponent(0.55).setStroke()
        lake.lineWidth = 1.1
        lake.stroke()
        let route = path([(113,426),(104,408),(109,388),(88,362),(92,347),(76,319),(85,303),(87,280),
                          (112,252),(123,226),(145,219),(161,196),(189,180),(192,158),(230,163),(251,139),
                          (284,129),(313,143),(303,160),(325,183),(310,219),(323,232),(301,252),(303,274),
                          (276,287),(245,330),(213,333),(193,364),(167,366),(162,389),(143,405),(113,426)])
        paper.setStroke()
        route.lineWidth = 9
        route.stroke()
        teal.setStroke()
        route.lineWidth = 5
        route.stroke()
        dot(113, 426, 13, .white)
        dot(113, 426, 9, teal)
        dot(113, 426, 3, .white)
        ctx.saveGState()
        ctx.translateBy(x: 165, y: 298)
        ctx.rotate(by: -0.80)
        label("Loon Lake", 0, -11, 15, .semibold, ink)
        ctx.restoreGState()
        symbol("mountain.2.fill", 44, 112, 16)
        label("2,180 ft", 16, 127, 12, .medium, ink, mono: true)
        dot(45, 47, 24, paper)
        symbol("chevron.left", 44, 47, 18)
        dot(374, 47, 24, paper)
        symbol("square.3.layers.3d", 374, 47, 21)
        ctx.restoreGState()
        label("CEDAR RANGE   /   04", 25, 518, 13, .semibold, teal, mono: true)
        label("Loon Lake Loop", 24, 543, 35, .bold)
        symbol("bookmark.fill", 377, 564, 24, teal)
        label("4.8 mi     ·     2 hr 10 min     ·     Moderate", 26, 607, 17, .medium, subtle)
        bar(0)
    }

    func landscape(_ rect: CGRect, _ variant: Int) {
        let ctx = UIGraphicsGetCurrentContext()!
        ctx.saveGState()
        ctx.clip(to: rect)
        ctx.translateBy(x: rect.minX, y: rect.minY)
        ctx.scaleBy(x: rect.width / 420, y: rect.height / 286)
        if variant % 2 == 1 { ctx.translateBy(x: 420, y: 0); ctx.scaleBy(x: -1, y: 1) }
        let gold = variant % 3 == 1
        (gold ? UIColor(red: 1, green: 0.82, blue: 0.62, alpha: 1) : UIColor(red: 0.84, green: 0.88, blue: 0.81, alpha: 1)).setFill()
        UIRectFill(CGRect(x: 0, y: 0, width: 420, height: 286))
        dot(302, 76, 42, gold ? paper : UIColor(red: 0.97, green: 0.56, blue: 0.30, alpha: 1))
        let ridges: [[(CGFloat,CGFloat)]] = [
            [(0,95),(27,107),(71,86),(114,119),(168,67),(201,93),(247,108),(275,97),(306,119),(370,76),(420,111)],
            [(0,138),(35,119),(54,134),(128,84),(157,108),(181,123),(206,139),(249,128),(290,151),(362,112),(420,102)],
            [(0,114),(61,127),(115,162),(143,177),(190,180),(227,168),(261,154),(320,140),(353,151),(420,122)]
        ]
        for (i, ridge) in ridges.enumerated() {
            let p = path(ridge + [(420,210),(0,210)])
            ink.withAlphaComponent([0.23, 0.42, 0.67][i]).setFill()
            p.fill()
            if i == 1 {
                paper.withAlphaComponent(0.7).setFill()
                path([(95,106),(128,84),(156,107),(137,97),(139,105),(122,96),(110,106),(114,100)]).fill()
            }
        }
        UIColor(red: 0.47, green: 0.70, blue: 0.66, alpha: 1).setFill()
        UIRectFill(CGRect(x: 0, y: 188, width: 420, height: 98))
        for k in 0..<38 {
            paper.withAlphaComponent(0.47).setFill()
            UIRectFill(CGRect(x: (k*61)%400, y: 193+(k*13)%82, width: 12+(k*27)%55, height: 1))
        }
        ink.setFill()
        path([(0,165),(61,198),(111,213),(144,216),(68,225),(0,244)]).fill()
        path([(420,182),(363,218),(290,243),(180,261),(0,253),(0,286),(420,286)]).fill()
        for i in 0..<42 {
            let x = CGFloat((i * 113) % 430)
            if x > 115 && x < 268 { continue }
            let y = x < 115 ? 190 + x * 0.24 : 250 - (x - 270) * 0.22
            let h = (max(0, abs(x - 210) - 93) * 0.71 + CGFloat(9 + i % 8))
            for j in 0..<4 {
                let top = y - h + CGFloat(j) * h * 0.19
                let w = h * (0.07 + CGFloat(j) * 0.03)
                path([(x,top),(x-w,top+h*0.45),(x+w,top+h*0.45)]).fill()
            }
        }
        ctx.restoreGState()
    }

    func detail() {
        symbol("chevron.left", 33, 38, 18)
        label("TRAIL GUIDE", 159, 30, 14, .semibold, teal, mono: true)
        symbol("bookmark.fill", 383, 38, 19)
        landscape(CGRect(x: 0, y: 73, width: 420, height: 282), 0)
        label("Loon Lake Loop", 24, 375, 37, .bold)
        label("Cedar Range   ·   Moderate", 25, 425, 18, .regular, subtle)
        rule(462)
        for (i, stat) in [("Distance", "4.8 mi"), ("Ascent", "270 m"), ("Time", "2 hr 10")].enumerated() {
            let x = CGFloat(25 + i * 130)
            label(stat.0, x, 479, 14, .medium, subtle)
            label(stat.1, x, 502, 24, .bold)
        }
        rule(553)
        teal.setFill()
        UIBezierPath(roundedRect: CGRect(x: 25, y: 590, width: 370, height: 58), cornerRadius: 11).fill()
        symbol("map", 153, 619, 20, paper)
        label("View map", 174, 607, 19, .semibold, paper)
        bar(0)
    }

    func saved() {
        label("TRAIL GUIDE", 26, 37, 14, .semibold, teal, mono: true)
        label("Saved trails", 23, 71, 44, .bold)
        label("4 trails", 26, 140, 18, .medium, subtle)
        symbol("magnifyingglass", 374, 95, 23)
        let trails = [("Loon Lake Loop","4.8 mi","Moderate"), ("Golden Pass","7.2 mi","Hard"),
                      ("Spruce Run","3.4 mi","Easy"), ("West Ridge","5.9 mi","Moderate")]
        for (i, trail) in trails.enumerated() {
            let y = CGFloat(190 + i * 118)
            rule(y)
            landscape(CGRect(x: 25, y: y + 18, width: 106, height: 82), i)
            label(trail.0, 148, y + 32, 22, .bold)
            label(trail.1 + "   ·   " + trail.2, 149, y + 64, 15, .regular, subtle)
            symbol("chevron.right", 386, y + 59, 14, subtle)
        }
        bar(1)
    }
}
