import SwiftUI
import UIKit

/// What run.sh asked for.
enum Options {
    private static let environment = ProcessInfo.processInfo.environment
    static let out = URL(fileURLWithPath: environment["RENDER_OUT"] ?? "pictures")
    static let game = environment["RENDER_GAME"] ?? "game" // names the files
    static let language = environment["RENDER_LANG"] ?? "en"
    static let width = CGFloat(Double(environment["RENDER_WIDTH"] ?? "") ?? 375)
    static let height = CGFloat(Double(environment["RENDER_HEIGHT"] ?? "") ?? 790)
    static let isLargest = environment["RENDER_TEXT"] == "largest"
    /// Where an iPhone Duo's crease runs across the table when the phone stands half folded.
    static let fold = pose == .folded ? CGRect(x: 0, y: 325.5, width: width, height: 37) : nil
    /// How an iPhone Duo stands, for the pictures of one.
    static let pose: TablePose = ["narrow": .narrow, "sideways": .sideways, "open": .open, "folded": .folded][environment["RENDER_POSE"] ?? ""] ?? .upright
    /// What the system keeps for bars at the side of a shut one, where a table's icons go.
    static let side: CGFloat = pose == .narrow || pose == .sideways ? 90 : 0
    static let isDark = environment["RENDER_DARK"] == "1"
    static let seed = UInt64(environment["RENDER_SEED"] ?? "") ?? 1
    /// Only pictures whose name contains one of these.
    static let only = (environment["RENDER_ONLY"] ?? "").split(separator: ",").map { $0.lowercased() }

    static var textSize: DynamicTypeSize { isLargest ? .accessibility5 : .large }
    static var run: String { "\(language)-\(Int(width))-\(isLargest ? "largest" : "default")\(isDark ? "-dark" : "")\(pose == .upright ? "" : "-\(pose)")" }
    static func wants(_ name: String) -> Bool { only.isEmpty || only.contains { name.lowercased().contains($0) } }
}

/// Where the views stand to have their picture taken: no window and no simulator, an `ImageRenderer` that is kept
/// alive while the main run loop turns, so that what a view does on appearing (measuring itself, fading in, playing
/// the steps that are waiting) happens as it does on a phone.
@MainActor enum Stage {
    struct Shot { let label: String; let image: UIImage; let isTable: Bool }
    private(set) static var shots: [(order: Int, shot: Shot)] = []

    /// The page under every screen is the felt (`PageFelt`), which the views leave clear.
    private static let felt: UIImage? = UIImage(named: "feltTile")?.cgImage.map { UIImage(cgImage: $0, scale: 1 / 0.4, orientation: .up) }

    static func pump(_ seconds: Double) {
        let end = Date(timeIntervalSinceNow: seconds)
        repeat { RunLoop.main.run(mode: .default, before: min(end, Date(timeIntervalSinceNow: 0.01))) } while Date() < end
    }

    private static let folder = Options.out.appendingPathComponent("\(Options.game)/\(Options.run)")

    /// The last run's pictures go, so that none is left under a name that is no longer drawn.
    static func clear() {
        guard Options.only.isEmpty, let old = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else { return }
        for picture in old where picture.pathExtension == "png" { try? FileManager.default.removeItem(at: picture) }
    }

    static func take<V: View>(_ order: Int, _ label: String, _ view: V, width: CGFloat, height: CGFloat?, isTable: Bool, after seconds: Double) {
        try? label.write(toFile: NSHomeDirectory() + "/drawing", atomically: true, encoding: .utf8) // for run.sh, if a view brings the program down
        let page = view
            .safeAreaPadding(.trailing, isTable ? Options.side : 0)
            .frame(width: width + (isTable ? Options.side : 0), height: height)
            .background { felt.map { Image(uiImage: $0).resizable(resizingMode: .tile) } }
            .environment(\.dynamicTypeSize, Options.textSize)
            .environment(\.locale, Locale.current)
            .environment(\.tablePose, Options.pose)
            .environment(\.layoutDirection, .ofAppLanguage)
            .environment(\.colorScheme, Options.isDark ? .dark : .light)
            .contentTransition(.identity) // see noContentTransition in StandIns.swift
        let renderer = ImageRenderer(content: AnyView(page))
        renderer.scale = 2
        let start = Date()
        repeat {
            renderer.render { _, _ in } // lays the views out again, which is when they see what changed; draws nothing
            pump(0.03)
        } while -start.timeIntervalSinceNow < seconds
        let late = -start.timeIntervalSinceNow - seconds
        let image = renderer.uiImage
        if late > 0.25 { print(String(format: "note: the Mac was busy, and \"\(label)\" was taken %.1f s late", late)) }
        // Taken down properly: a table that is only dropped would go on playing its steps behind the next picture.
        renderer.content = AnyView(Color.clear)
        renderer.render { _, _ in }
        pump(0.03)
        guard let image, let png = image.pngData() else { fail("no image for \"\(label)\"") }
        let name = String(format: "%02d ", order) + label.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: ",") + ".png"
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try png.write(to: folder.appendingPathComponent(name))
        } catch { fail("can't write \(name): \(error.localizedDescription)") }
        shots.append((order, Shot(label: label, image: image, isTable: isTable)))
    }

    /// Every picture on one page: the tables, then the bubbles and the rules, each under its name.
    static func contactSheet() -> URL? {
        guard !shots.isEmpty else { return nil }
        let scale: CGFloat = 0.8, gap: CGFloat = 14, labelHeight: CGFloat = 40, pageWidth = max(2520, 8 * (Options.width * scale + gap) + gap)
        let heading = "\(Options.game)   \(Options.language)   \(Int(Options.width)) x \(Int(Options.height))   \(Options.isLargest ? "largest text" : "default text")\(Options.isDark ? "   dark" : "")"
        var places: [(shot: Shot, frame: CGRect)] = []
        var x = gap, y: CGFloat = 60, rowHeight: CGFloat = 0
        let sorted = shots.sorted { $0.order < $1.order }.map(\.shot)
        for group in [sorted.filter(\.isTable), sorted.filter { !$0.isTable }] {
            for shot in group {
                let size = CGSize(width: shot.image.size.width * scale, height: shot.image.size.height * scale)
                if x + size.width > pageWidth { x = gap; y += rowHeight + labelHeight + gap; rowHeight = 0 }
                places.append((shot, CGRect(x: x, y: y + labelHeight, width: size.width, height: size.height)))
                x += size.width + gap
                rowHeight = max(rowHeight, size.height)
            }
            if !group.isEmpty { x = gap; y += rowHeight + labelHeight + gap; rowHeight = 0 }
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard // not whatever the Mac's screen has: the sheets are compared with each other
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byWordWrapping
        let sheet = UIGraphicsImageRenderer(size: CGSize(width: pageWidth, height: y), format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: pageWidth, height: y))
            heading.draw(at: CGPoint(x: gap, y: 14), withAttributes: [.font: UIFont.boldSystemFont(ofSize: 26), .foregroundColor: UIColor.black])
            for (shot, frame) in places {
                shot.label.draw(with: CGRect(x: frame.minX, y: frame.minY - labelHeight + 2, width: frame.width, height: labelHeight - 2), options: .usesLineFragmentOrigin,
                                attributes: [.font: UIFont.systemFont(ofSize: 15, weight: .semibold), .foregroundColor: UIColor.black, .paragraphStyle: style], context: nil)
                shot.image.draw(in: frame)
            }
        }
        let url = Options.out.appendingPathComponent("\(Options.game)-\(Options.run)\(Options.only.isEmpty ? "" : "-part").png")
        do { try sheet.pngData()!.write(to: url) } catch { fail("can't write \(url.path): \(error.localizedDescription)") }
        return url
    }
}

func fail(_ what: String) -> Never {
    print("FAILED: \(what)")
    exit(1)
}
