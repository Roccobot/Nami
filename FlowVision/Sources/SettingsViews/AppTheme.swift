//
//  AppTheme.swift
//  Nami
//
//  The theme of Nami: the one of macOS, light or dark. The General pane of the settings, the View
//  menu and its key change it, and the settings follow. The choice is saved as FlowVision saves it.
//

import Cocoa

enum AppTheme: String, CaseIterable {
    case system = "", light = "aqua", dark = "darkAqua"

    static let changed = Notification.Name("NamiThemeChanged")
    private static let key = "appearance"

    static var current: AppTheme {
        get { UserDefaults.standard.string(forKey: key).flatMap(AppTheme.init) ?? .system }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: key)
            NSApp.appearance = newValue == .system ? nil : NSAppearance(named: newValue == .light ? .aqua : .darkAqua)
            NotificationCenter.default.post(name: changed, object: nil)
        }
    }

    private var title: String {
        switch self {
        case .system: return NSLocalizedString("Match macOS", comment: "General settings, Theme: the theme that macOS has")
        case .light: return NSLocalizedString("Light", comment: "General settings, Theme")
        case .dark: return NSLocalizedString("Dark", comment: "General settings, Theme")
        }
    }

    /// The row of the General pane.
    static func row() -> PaneRow {
        PaneRow(label: SettingsLayout.caption(NSLocalizedString("Theme:", comment: "General settings: label of the menu 'Match macOS / Light / Dark'")),
                content: OptionMenu(allCases.map(\.title), follows: changed, value: { allCases.firstIndex(of: current)! }, change: { current = allCases[$0] }))
    }
}
