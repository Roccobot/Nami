import AppKit

/// What is seen behind the picture of the preview, where the picture lets something through.
/// The app that hosts the module gives its own, so that the preview has the same ground as the
/// rest of the app; without one the module draws plain squares.
public protocol PreviewGround: NSView {
    /// The picture on show and its place, in the coordinates of this view, which has its origin at the
    /// bottom left; nil when nothing is on show. The ground reads the picture by itself and hides
    /// when nothing shows through. Called on the main thread, also while the picture moves.
    func show(_ image: CGImage?, in frame: CGRect)
}

public enum ConverterLooks {
    /// Makes the ground of a preview. Set by the app before the window opens.
    public static var makeGround: (() -> PreviewGround)?
}
