//
//  ActionsSettingsViewController.swift
//  FlowVision
//

import Settings
import Cocoa

final class ActionsSettingsViewController: NSViewController, SettingsPane {
    let paneIdentifier = Settings.PaneIdentifier.actions
    // Nami: its name, its icon and its rows are of SettingsLayout.swift
    let paneTitle = NSLocalizedString("Features", comment: "Settings: title of the pane on keys, trackpad, mice and what else Nami does")
    let toolbarItemIcon = NSImage(systemSymbolName: "switch.2", accessibilityDescription: "")!

    override var nibName: NSNib.Name? { "ActionsSettingsViewController" }
    
    @IBOutlet weak var radioEnterKeyRename: NSButton!
    @IBOutlet weak var radioEnterKeyOpen: NSButton!
    @IBOutlet weak var radioEscKeyGoBack: NSButton!
    @IBOutlet weak var radioEscKeyCloseWindow: NSButton!

    override func viewDidLoad() {
        super.viewDidLoad()

        radioEnterKeyOpen.state = globalVar.isEnterKeyToOpen ? .on : .off
        radioEnterKeyRename.state = globalVar.isEnterKeyToOpen ? .off : .on
        addNameManglerOption()
        addTrackpadOption()

        radioEscKeyGoBack.state = globalVar.isEscKeyToGoBack ? .on : .off
        radioEscKeyCloseWindow.state = globalVar.isEscKeyToGoBack ? .off : .on

        // Nami: buttons as wide as their titles (WindowOptions.swift)
        fitToTitles(radioEnterKeyRename, radioEnterKeyOpen)
        fitToTitles(radioEscKeyGoBack, radioEscKeyCloseWindow)

        // MARK: RTL support
        if let container = radioEnterKeyRename.superview {
            convertToLeadingLayoutForRTL(container)
        }
        if let container = radioEscKeyGoBack.superview {
            convertToLeadingLayoutForRTL(container)
        }
    }

    @IBAction func enterKeyFuncToggled(_ sender: NSButton) {
        let tag = sender.tag
        if tag == 0 {
            globalVar.isEnterKeyToOpen = false
        } else if tag == 1 {
            globalVar.isEnterKeyToOpen = true
        }
        UserDefaults.standard.set(globalVar.isEnterKeyToOpen, forKey: "isEnterKeyToOpen")
    }
    
    @IBAction func escKeyFuncToggled(_ sender: NSButton) {
        let tag = sender.tag
        if tag == 0 {
            globalVar.isEscKeyToGoBack = true
        } else if tag == 1 {
            globalVar.isEscKeyToGoBack = false
        }
        UserDefaults.standard.set(globalVar.isEscKeyToGoBack, forKey: "isEscKeyToGoBack")
    }
}
