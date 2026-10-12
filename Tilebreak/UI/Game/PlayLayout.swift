import CoreGraphics

/// How a screen divides its canvas. The phone layouts are tall single
/// columns; on a wide, landscape canvas (an iPhone Duo unfolded, an iPad
/// held sideways, a phone on its side) a single column leaves the board
/// small in a sea of empty field. Wide canvases get two columns instead:
/// the HUD and tools down one side, the board scaled up to the full height.
///
/// Decided from the size the screen is actually given rather than the size
/// class, because the Duo's inner panel, a Mac window and an iPad in Split
/// View all report `.regular` while being very different shapes.
enum PlayLayout {
    /// Landscape enough, and big enough, for two columns.
    static func isWide(_ size: CGSize) -> Bool {
        size.width >= size.height * 1.25 && size.height >= 400 && size.width >= 600
    }

    /// Width of the HUD / tools column in the wide gameplay layout.
    static let sideColumnWidth: CGFloat = 188
    /// Gap between the side column and the board, and the board's outer margin.
    static let gutter: CGFloat = 12
}
