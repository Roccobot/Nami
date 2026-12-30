//
//  ExternalPlayer.swift
//  Nami
//
//  A video whose extension Nami plays but whose frames macOS can't decode, such as AV1 on a Mac
//  without its decoder, opens from the grid in the video player of the Mac, as an MKV does. While
//  browsing in the large view it only shows the notice with 'Open with External Player': an app that
//  came to the front at every step would be in the way.
//

import Cocoa
import UniformTypeIdentifiers

enum ExternalPlayer {

    /// Hands a video over to an app. The checks replace it.
    static var hand: (URL, URL) -> Void = { video, app in
        NSWorkspace.shared.open([video], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
    }

    /// Opens a video elsewhere when macOS doesn't play it. False when Nami keeps it: macOS plays it,
    /// or no other app does, and then Nami shows its notice.
    static func takes(_ video: URL) -> Bool {
        getCommonTimeRange(url: video) == nil && open(video)
    }

    @discardableResult
    static func open(_ video: URL) -> Bool {
        guard let app = app(for: video) else { return false }
        hand(video, app)
        return true
    }

    /// The app that opens the video by default. When that is Nami, or QuickTime Player, which plays
    /// what macOS plays and nothing else, the one that opens MKV files, which macOS doesn't play.
    static func app(for video: URL) -> URL? {
        let matroska = UTType(filenameExtension: "mkv").flatMap { NSWorkspace.shared.urlForApplication(toOpen: $0) }
        return [NSWorkspace.shared.urlForApplication(toOpen: video), matroska].compactMap { $0 }.first(where: canHelp)
    }

    private static func canHelp(_ app: URL) -> Bool {
        guard let identifier = Bundle(url: app)?.bundleIdentifier?.lowercased() else { return false }
        return identifier != "com.apple.quicktimeplayerx" && !identifier.hasPrefix("com.roccobot.nami")
    }
}
