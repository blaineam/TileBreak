import Foundation

/// Locates a file of the source tree from a test. On the host (and in CI) the
/// file is read straight from the checkout via `#filePath`, so the test checks
/// the real file; where that path does not exist (a Hank/Tart guest that only
/// received the built products) it falls back to the copy bundled into the
/// test target (see project.yml `TilebreakTests`).
enum SourceFile {
    private final class Anchor {}

    /// `relativePath` is relative to the repo root, e.g. `AppStore/gamecenter.json`.
    static func url(_ relativePath: String, file: StaticString = #filePath) -> URL {
        let root = URL(fileURLWithPath: "\(file)").deletingLastPathComponent().deletingLastPathComponent()
        let source = root.appendingPathComponent(relativePath)
        if FileManager.default.fileExists(atPath: source.path) { return source }
        let bundle = Bundle(for: Anchor.self)
        if let base = bundle.resourceURL {
            let copy = base.appendingPathComponent("Sources/\(relativePath)")
            if FileManager.default.fileExists(atPath: copy.path) { return copy }
        }
        let name = (relativePath as NSString).lastPathComponent
        let stem = (name as NSString).deletingPathExtension, ext = (name as NSString).pathExtension
        return bundle.url(forResource: stem, withExtension: ext) ?? source
    }
}
