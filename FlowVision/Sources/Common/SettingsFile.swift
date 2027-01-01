//
//  SettingsFile.swift
//  Nami
//
//  The settings of Nami in one file, to carry them to another Mac: JSON, with the extension
//  .nami. This file knows which preferences are settings, writes and reads the file and checks
//  it; panels, alerts and the buttons of the settings are in SettingsTransfer.swift. It needs
//  only Foundation, so Tests/run_settings_file_checks.py compiles it alone.
//
//  The file:
//
//      { "format": "nami-settings", "version": 1, "app": "Nami 1.6.0 (25)",
//        "settings": { "loopBrowsing": true, "homeFolder": "file://~/Pictures/", ... },
//        "converter": { ... } }
//
//  - `settings` has one entry for each setting of `kinds` and `families` that has a value. A
//    path inside the home folder is written with `~` in place of the folder, and gets the home
//    folder of the Mac that imports it. A layout profile, which the preferences keep as JSON in
//    a data value, is written as plain JSON.
//  - `converter` belongs to the conversion window: this file carries it and does not read it.
//  - Importing makes the settings those of the file: each entry is set, and a setting the file
//    does not have goes back to its default. Nothing outside `kinds` and `families` is ever
//    written, whatever the file holds: the preferences of an app also drive macOS and Sparkle.
//
//  A new preference: add it to `kinds` when it is a setting, to `notSettings` when it is not.
//  Tests/run_settings_file_checks.py stops when the sources use a key that is in neither.
//

import Foundation

enum SettingsFile {
    static let fileExtension = "nami"
    /// The type declared in Info.plist (UTExportedTypeDeclarations).
    static let typeIdentifier = "com.roccobot.nami.settings"
    static let format = "nami-settings"
    /// Of the file's layout. A file with a higher number comes from a newer Nami and is refused.
    static let version = 1

    /// What a setting holds, in the preferences and in the file.
    enum Kind {
        case bool
        case number
        case string
        /// A list of strings
        case strings
        /// A list of dictionaries of strings and numbers
        case records
        /// JSON kept as data in the preferences, written as JSON in the file
        case encoded
    }

    /// Every setting kept in the preferences, by its key.
    static let kinds: [String: Kind] = [
        // General
        "openLastFolder": .bool, "homeFolder": .string, "terminateAfterLastWindowClosed": .bool,
        "titleBarHiding": .string, "autoHideToolbar": .bool, "autoHideCursorWhenFullscreen": .bool, "collectionViewItemShowTooltip": .bool,
        "scrollSensitivity": .number, "appearance": .string, "portableMode": .bool,
        "createTabsOnTheFly": .bool, "openMultipleFilesAs": .string, "newWindowSize": .string,
        "highlightActivePane": .bool, "showPaneCloseButtons": .bool, "userName": .string,
        // View and browsing
        "randomFolderThumb": .bool, "thumbnailOfFolderUseStacking": .bool, "thumbnailExcludeList": .strings,
        "loopBrowsing": .bool, "blackBgInFullScreen": .bool, "blackBgAlways": .bool,
        "blackBgInFullScreenForVideo": .bool, "blackBgAlwaysForVideo": .bool,
        "solidBgLevel": .number, "solidBgLevelForVideo": .number,
        "usePinyinSearch": .bool, "usePinyinInitialSearch": .bool, "keepFilterStateWhenSwitchFolder": .bool,
        "dirTreeAutoExpand": .bool, "clickEdgeToSwitchImage": .bool,
        "twoFingersChangeImage": .bool, "wheelChangesImage": .bool, "magicMouseChangesImage": .bool, "magicMouseAxis": .string,
        "zoomPausesAtFit": .bool, "zoomPausesAtActualSize": .bool, "sharpPixelsOnZoom": .bool,
        "showsImageStatusBar": .bool, "showsNavigator": .bool, "actualSizeInLogicalPixels": .bool,
        "ScandaglioExtended": .bool,
        // What a window shows and how, as chosen in its menus
        "isLargeImageFitWindow": .bool, "isShowHiddenFile": .bool, "isShowImageFile": .bool,
        "isShowRawFile": .bool, "isShowVideoFile": .bool, "isShowAllTypeFile": .bool,
        "isGenHdThumb": .bool, "isPreferInternalThumb": .bool, "isRawUseEmbeddedThumb": .bool,
        "isRecursiveContainFolder": .bool, "isEnableHDR": .bool, "isRotationLocked": .bool,
        "isZoomLocked": .bool, "isMirrorLocked": .bool,
        // Video
        "useInternalPlayer": .bool, "videoPlayRememberPosition": .bool, "videoPlaySequentialPlay": .bool,
        "videoVolume": .number, "videoPlaybackRate": .number, "autoPlayVisibleVideo": .bool, "autoPlaySelectedVideo": .bool,
        // Actions
        "isEnterKeyToOpen": .bool, "isEscKeyToGoBack": .bool, "useNameManglerToRename": .bool, "renameAppPath": .string,
        // Tags and favorites
        "customLabels": .records, "largeImageViewShowTagsAndRating": .bool, "enhancedIndexEnabled": .bool,
        // Edit/Annotate: the looks the person has saved, and their own color
        "Annotate.styles": .encoded, "Annotate.ownColor": .string,
        "globalVar.myFavoritesArray": .strings,
        // Advanced
        "keepsThumbnails": .bool, "keptThumbnailsSize": .number, "keptThumbnailsDays": .number,
        "memUseLimit": .number, "thumbThreadNum": .number, "folderSearchDepth": .number,
        "thumbThreadNum_External": .number, "folderSearchDepth_External": .number, "doNotUseFFmpeg": .bool,
    ]

    /// Numbers that Nami reads as single precision. The file has them as short as they are
    /// exact (0.8), and the preferences get the single precision value back: a 0.8 in double
    /// precision would not be read.
    static let singlePrecision: Set<String> = ["videoVolume", "videoPlaybackRate"]

    /// Settings with a name of their own after a prefix: the layout profiles, the one in use
    /// (CustomStyle_v2_current) and the saved ones. And the direction of the mice, one for each
    /// use (MouseOptions, in MouseScroll.swift).
    static let families: [String: Kind] = ["CustomStyle_v2_": .encoded, "magicMouseReversed.": .bool, "wheelReversed.": .bool]

    /// Preferences that Nami writes and that are not settings: they say what this Mac was doing,
    /// and mean nothing on another one. Never exported and never imported.
    static let notSettings: [String: String] = [
        "lastFolder": "the folder open last",
        "relaunchTabs": "the tabs to open again after a restart",
        "relaunchShownTab": "the tab on show before a restart",
        "NamiConvert.lastRecipe": "the last conversion; the converter has its own part of the file",
        "windowFrame": "where the window used last is",
        "settingsWindowWidth": "the width of the settings window",
        "hasNormalExit": "whether the last launch ended well",
        "isFirstTimeUse": "whether Nami has ever run on this Mac",
        "AppleLanguages": "the language of Nami, chosen in the settings of macOS",
        "videoVolumeBeforeMute": "the volume to go back to when the sound comes back",
        "currentTag": "read at launch and never written",
        "dirTreeExpandedItems": "the folders open in the sidebar",
        "goToRecentPaths": "the last paths gone to with Go to Folder...",
        "Annotate.folder": "where the last copy of Edit/Annotate was saved",
        "Annotate.format": "its format",
        "Annotate.webpLossless": "how it was compressed",
        "Annotate.webpQuality": "the quality of the last compressed one",
    ]

    /// The same, for names that begin in a certain way.
    static let notSettingsPrefixes: [String: String] = [
        "videoPosition_": "where a video of this Mac was left",
        "NamiConvert.": "the conversion window; its part of the file is `converter`",
    ]

    static func kind(of key: String) -> Kind? {
        if let kind = kinds[key] { return kind }
        return families.first { key.hasPrefix($0.key) && key.count > $0.key.count }?.value
    }

    // MARK: The name of the file

    /// The name proposed for the file: the name of the person, or Nami without one, and the day,
    /// as in Ada_20261231.nami. A character that a file name can't have, on this Mac or on a disk
    /// shared with others, becomes a hyphen; a full stop in front, which would hide the file, goes.
    static func proposedName(for person: String, on day: Date = Date(), timeZone: TimeZone = .current) -> String {
        let refused = CharacterSet(charactersIn: "/\\:*?\"<>|").union(.newlines)
        var name = String(String.UnicodeScalarView(person.unicodeScalars.map {
            refused.contains($0) || $0.properties.generalCategory == .control ? "-" : $0
        }))
        name = String(name.drop { $0 == "." || $0.isWhitespace }).trimmingCharacters(in: .whitespaces)
        // The file system takes 255 bytes, date and extension included
        while name.utf8.count > 200 { name.removeLast() }
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.calendar = Calendar(identifier: .gregorian)
        format.timeZone = timeZone
        format.dateFormat = "yyyyMMdd"
        return "\(name.isEmpty ? "Nami" : name)_\(format.string(from: day)).\(fileExtension)"
    }

    // MARK: Paths

    /// The home folder as a file URL has it, without the last slash: file:///Users/name
    private static func address(of home: String) -> String {
        var address = URL(fileURLWithPath: home, isDirectory: true).absoluteString
        while address.hasSuffix("/") { address.removeLast() }
        return address
    }

    private static func replacing(_ text: String, prefix: String, with other: String) -> String? {
        if text == prefix { return other }
        return text.hasPrefix(prefix + "/") ? other + text.dropFirst(prefix.count) : nil
    }

    /// `text` with `~` in place of the home folder, when it is a path or a file URL inside it.
    static func portable(_ text: String, home: String) -> String {
        replacing(text, prefix: home, with: "~") ?? replacing(text, prefix: address(of: home), with: "file://~") ?? text
    }

    /// The opposite of `portable`, with the home folder of this Mac.
    static func local(_ text: String, home: String) -> String {
        replacing(text, prefix: "~", with: home) ?? replacing(text, prefix: "file://~", with: address(of: home)) ?? text
    }

    /// `value` with `change` applied to every string in it, at any depth.
    private static func mapStrings(_ value: Any, _ change: (String) -> String) -> Any {
        if let text = value as? String { return change(text) }
        if let list = value as? [Any] { return list.map { mapStrings($0, change) } }
        if let dictionary = value as? [String: Any] { return dictionary.mapValues { mapStrings($0, change) } }
        return value
    }

    // MARK: Values

    private static func isBool(_ value: Any) -> Bool {
        (value as? NSNumber).map { CFGetTypeID($0) == CFBooleanGetTypeID() } ?? false
    }

    private static func isNumber(_ value: Any) -> Bool {
        value is NSNumber && !isBool(value)
    }

    /// A value of the preferences as the file has it, or nil when it is not of its kind.
    static func written(_ value: Any, as kind: Kind, home: String) -> Any? {
        let result: Any?
        switch kind {
        case .bool: result = isBool(value) ? value : nil
        case .number: result = isNumber(value) ? value : nil
        case .string: result = value as? String
        case .strings: result = value as? [String]
        case .records: result = (value as? [[String: Any]]).flatMap { JSONSerialization.isValidJSONObject($0) ? $0 : nil }
        case .encoded: result = (value as? Data).flatMap { try? JSONSerialization.jsonObject(with: $0) }.flatMap { $0 as? [String: Any] }
        }
        return result.map { mapStrings($0, { portable($0, home: home) }) }
    }

    /// A value of the file as the preferences keep it, or nil when it is not of its kind.
    static func stored(_ value: Any, as kind: Kind, home: String) -> Any? {
        let value = mapStrings(value, { local($0, home: home) })
        switch kind {
        case .bool: return isBool(value) ? value : nil
        case .number: return isNumber(value) ? value : nil
        case .string: return value as? String
        case .strings: return value as? [String]
        case .records:
            guard let records = value as? [[String: Any]] else { return nil }
            return records.allSatisfy { $0.values.allSatisfy { $0 is String || $0 is NSNumber } } ? records : nil
        case .encoded:
            guard let object = value as? [String: Any] else { return nil }
            return try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
        }
    }

    // MARK: Writing

    /// The settings among `preferences`, as the file has them. A value of another kind than its
    /// setting's is left out, as Nami ignores it.
    static func settings(in preferences: [String: Any], home: String) -> [String: Any] {
        var settings: [String: Any] = [:]
        for (key, value) in preferences {
            guard let kind = kind(of: key), let value = written(value, as: kind, home: home) else { continue }
            if singlePrecision.contains(key), let number = value as? NSNumber {
                settings[key] = Double("\(number.floatValue)") ?? number.doubleValue
            } else {
                settings[key] = value
            }
        }
        return settings
    }

    /// The file. `settings` come from `settings(in:home:)`; `converter` is the part of the
    /// conversion window, left out when it is nil or cannot be written as JSON.
    static func data(settings: [String: Any], converter: [String: Any]?, app: String) throws -> Data {
        var file: [String: Any] = ["format": format, "version": version, "app": app, "settings": settings]
        if let converter = converter, JSONSerialization.isValidJSONObject(converter) {
            file["converter"] = converter
        }
        return try JSONSerialization.data(withJSONObject: file, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    }

    // MARK: Reading

    enum Failure: Error, Equatable {
        /// Not JSON, or not a file of settings of Nami
        case notSettings
        /// Made by a Nami that writes a newer layout
        case newer(version: Int)
        /// A setting has a value of another kind
        case wrongValue(key: String)
    }

    struct Contents {
        /// The settings as the preferences keep them, with the paths of this Mac.
        var settings: [String: Any]
        /// The part of the conversion window, as it is in the file.
        var converter: [String: Any]?
        /// Entries of the file that are not settings of this Nami: left where they are.
        var ignored: [String]
    }

    /// Reads and checks a file. Nothing is written anywhere.
    static func contents(of data: Data, home: String) throws -> Contents {
        guard let file = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              file["format"] as? String == format,
              let number = file["version"], isNumber(number), let version = number as? Int, version >= 1,
              let entries = file["settings"] as? [String: Any]
        else { throw Failure.notSettings }
        guard version <= Self.version else { throw Failure.newer(version: version) }

        var contents = Contents(settings: [:], converter: file["converter"] as? [String: Any], ignored: [])
        for (key, value) in entries {
            guard let kind = kind(of: key) else {
                contents.ignored.append(key)
                continue
            }
            guard let value = stored(value, as: kind, home: home) else { throw Failure.wrongValue(key: key) }
            if singlePrecision.contains(key), let number = value as? NSNumber {
                contents.settings[key] = NSNumber(value: number.floatValue)
            } else {
                contents.settings[key] = value
            }
        }
        contents.ignored.sort()
        return contents
    }

    /// Whether two values of the preferences are the same setting. Two data values that hold the
    /// same JSON are, however it is written.
    static func same(_ first: Any?, _ second: Any?) -> Bool {
        guard let first = first, let second = second else { return first == nil && second == nil }
        if let a = first as? Data, let b = second as? Data,
           let one = try? JSONSerialization.jsonObject(with: a), let other = try? JSONSerialization.jsonObject(with: b) {
            return (one as AnyObject).isEqual(other)
        }
        // Two numbers that are the same in single precision: one may have gone through a file
        if let a = first as? NSNumber, let b = second as? NSNumber, !isBool(a), !isBool(b), a.floatValue == b.floatValue,
           abs(a.doubleValue - b.doubleValue) < 1e-6 {
            return true
        }
        return (first as AnyObject).isEqual(second)
    }

    /// Makes the settings in `preferences` those of a file: sets each one, and removes the
    /// settings the file does not have, which go back to their defaults. What is not a setting
    /// stays as it is. `inUse` has the value at work of settings that have none in the
    /// preferences: one that already works as the file says is left alone. Returns the keys that
    /// changed, in order.
    @discardableResult
    static func apply(_ settings: [String: Any], current preferences: [String: Any], inUse: [String: Any] = [:],
                      set: (String, Any) -> Void, remove: (String) -> Void) -> [String] {
        var changed: [String] = []
        for key in preferences.keys where kind(of: key) != nil && settings[key] == nil {
            remove(key)
            changed.append(key)
        }
        for (key, value) in settings where kind(of: key) != nil {
            if let stored = preferences[key] {
                if same(stored, value) { continue }
            } else if let used = inUse[key], same(used, value) {
                continue
            }
            set(key, value)
            changed.append(key)
        }
        return changed.sorted()
    }
}
