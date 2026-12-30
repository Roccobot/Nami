//
//  GeneralSettingsViewController.swift
//  FlowVision
//

import Cocoa
import Settings
import UniformTypeIdentifiers

final class GeneralSettingsViewController: NSViewController, SettingsPane {
    let paneIdentifier = Settings.PaneIdentifier.general
    // Nami: its name, its icon and its rows are of SettingsLayout.swift
    let paneTitle = NSLocalizedString("settings-general", comment: "Settings: title of the first pane, on the theme, the windows and going through images")
    let toolbarItemIcon = NSImage(systemSymbolName: "gearshape", accessibilityDescription: "")!

    override var nibName: NSNib.Name? { "GeneralSettingsViewController" }

    @IBOutlet weak var scrollSensitivitySlider: NSSlider!
    
    @IBOutlet weak var terminateAfterLastWindowClosedCheckbox: NSButton!
    @IBOutlet weak var autoHideToolbarCheckbox: NSButton!
    @IBOutlet weak var autoHideCursorWhenFullscreenCheckbox: NSButton!
    @IBOutlet weak var collectionViewItemShowTooltipCheckbox: NSButton!

    @IBOutlet weak var radioHomeFolder: NSButton!
    @IBOutlet weak var radioLastFolder: NSButton!

    @IBOutlet weak var labelHomeFolder: NSTextField!
    @IBOutlet weak var buttonSelectHomeFolder: NSButton!
    /// Nami: the field of UserName.swift
    weak var userNameField: NSTextField?

    override func viewDidLoad() {
        super.viewDidLoad()
        
        // self.preferredContentSize = NSSize(width: 600, height: 400)
        
        // 初始化 scrollSensitivitySlider 和标签
        // Initialize scrollSensitivitySlider and labels
        scrollSensitivitySlider.doubleValue = globalVar.scrollSensitivity
        
        terminateAfterLastWindowClosedCheckbox.state = globalVar.terminateAfterLastWindowClosed ? .on : .off
        autoHideToolbarCheckbox.state = globalVar.autoHideToolbar ? .on : .off
        autoHideCursorWhenFullscreenCheckbox.state = globalVar.autoHideCursorWhenFullscreen ? .on : .off
        collectionViewItemShowTooltipCheckbox.state = globalVar.collectionViewItemShowTooltip ? .on : .off
        
        radioLastFolder.state = globalVar.openLastFolder ? .on : .off
        radioHomeFolder.state = !globalVar.openLastFolder ? .on : .off
        labelHomeFolder.stringValue = globalVar.homeFolder.removingPercentEncoding!.replacingOccurrences(of: "file://", with: "")
        labelHomeFolder.textColor = globalVar.openLastFolder ? .disabledControlTextColor : .controlTextColor
        buttonSelectHomeFolder.isEnabled = !globalVar.openLastFolder

        // Nami: window settings, and open behavior buttons as wide as their titles (WindowOptions.swift)
        addWindowOptions()
        fitToTitles(radioHomeFolder, radioLastFolder)
        // Nami: the name of the person, which goes to the Advanced pane (UserName.swift)
        addUserName()

        // MARK: RTL support
        if let container = radioHomeFolder.superview {
            convertToLeadingLayoutForRTL(container)
        }
    }
    
    @IBAction func terminateAfterLastWindowClosedToggled(_ sender: NSButton) {
        globalVar.terminateAfterLastWindowClosed = (sender.state == .on)
        UserDefaults.standard.set(globalVar.terminateAfterLastWindowClosed, forKey: "terminateAfterLastWindowClosed")
    }
    
    @IBAction func autoHideToolbarToggled(_ sender: NSButton) {
        UserDefaults.standard.set((sender.state == .on), forKey: "autoHideToolbar")
    }

    @IBAction func autoHideCursorWhenFullscreenToggled(_ sender: NSButton) {
        globalVar.autoHideCursorWhenFullscreen = (sender.state == .on)
        UserDefaults.standard.set(globalVar.autoHideCursorWhenFullscreen, forKey: "autoHideCursorWhenFullscreen")
    }
    
    @IBAction func collectionViewItemShowTooltipToggled(_ sender: NSButton) {
        globalVar.collectionViewItemShowTooltip = (sender.state == .on)
        UserDefaults.standard.set(globalVar.collectionViewItemShowTooltip, forKey: "collectionViewItemShowTooltip")
        if let appDelegate=NSApplication.shared.delegate as? AppDelegate {
            for windowController in appDelegate.windowControllers {
                for viewController in windowController.paneViewControllers {
                    if let visibleItems = viewController.collectionView.visibleItems() as? [CustomCollectionViewItem] {
                        for item in visibleItems {
                            item.setTooltip()
                        }
                    }
                }
            }
        }
    }
    
    @IBAction func openSystemPreferences(_ sender: Any) {
        _ = requestAppleEventsPermission()
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy")!
        NSWorkspace.shared.open(url)
    }
    
    @IBAction func setAsDefaultApp(_ sender: Any) {
        guard let fileTypes = getSupportedFileTypes() else {
            log("Failed to get supported file types", level: .error)
            // Failed to get supported file types
            return
        }
        let appBundleID = Bundle.main.bundleIdentifier!
        
        var allSuccess = true
        var errorMessages = [String]()
        
        let roleMask: LSRolesMask = [.all]
        
        for fileType in fileTypes {
            guard UTType(fileType)?.conforms(to: .image) == true else { continue }
            let status = LSSetDefaultRoleHandlerForContentType(fileType as CFString, roleMask, appBundleID as CFString)
            
            if status != noErr {
                allSuccess = false
                // Nami: the format by its name in the alert, the technical details in the log
                let name = UTType(fileType)?.localizedDescription ?? fileType
                if !errorMessages.contains(name) { errorMessages.append(name) }
                log("Default app: \(fileType) refused, status \(status)", level: .error)
            }
        }
        
        let alert = NSAlert()
        if allSuccess {
            alert.messageText = NSLocalizedString("Success", comment: "成功")
            alert.informativeText = NSLocalizedString("This app is now the default for all specified file types.", comment: "此应用现在是所有指定文件类型的默认应用程序。")
            alert.alertStyle = .informational
        } else {
            alert.messageText = NSLocalizedString("Error", comment: "错误")
            alert.informativeText = NSLocalizedString("Failed to set this app as the default for some file types:", comment: "未能将此应用设置为某些文件类型的默认应用程序：") + "\n" + errorMessages.joined(separator: "\n")
            alert.alertStyle = .critical
        }
        alert.runModal()
    }
    
    private func getSupportedFileTypes() -> [String]? {
        guard let infoPlist = Bundle.main.infoDictionary,
              let documentTypes = infoPlist["CFBundleDocumentTypes"] as? [[String: Any]] else {
            return nil
        }
        
        var fileTypes = [String]()
        for documentType in documentTypes {
            if let contentTypes = documentType["LSItemContentTypes"] as? [String] {
                fileTypes.append(contentsOf: contentTypes)
            }
        }
        return fileTypes
    }

    @IBAction func openBehaviorToggled(_ sender: NSButton) {
        let tag = sender.tag
        if tag == 0 {
            globalVar.openLastFolder = false
        } else if tag == 1 {
            globalVar.openLastFolder = true
        }
        UserDefaults.standard.set(globalVar.openLastFolder, forKey: "openLastFolder")
        if globalVar.openLastFolder {
            labelHomeFolder.textColor = .disabledControlTextColor
            buttonSelectHomeFolder.isEnabled = false
        } else {
            labelHomeFolder.textColor = .controlTextColor
            buttonSelectHomeFolder.isEnabled = true
        }
    }

    @IBAction func selectHomeFolder(_ sender: Any) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = URL(string: globalVar.homeFolder)
        if panel.runModal() == .OK, let url = panel.url {
            globalVar.homeFolder = url.absoluteString
            labelHomeFolder.stringValue = globalVar.homeFolder.removingPercentEncoding!.replacingOccurrences(of: "file://", with: "")
            UserDefaults.standard.set(globalVar.homeFolder, forKey: "homeFolder")
        }
    }
    
    @IBAction func scrollSensitivitySliderChanged(_ sender: NSSlider) {
        let newValue = sender.doubleValue
        globalVar.scrollSensitivity = newValue
        UserDefaults.standard.set(newValue, forKey: "scrollSensitivity")
    }
}
