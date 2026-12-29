import AppKit
import UniformTypeIdentifiers
import NamiConvertCore

/// The panels and the questions about the profiles.
struct ProfilePanels {
    let store: ConverterStore
    let presentPanel: (NSSavePanel, @escaping () -> Void) -> Void
    let presentAlert: (NSAlert, @escaping (NSApplication.ModalResponse) -> Void) -> Void

    /// Panels attached to the window in front: for a view outside the window of the converter.
    static func inFrontWindow(store: ConverterStore) -> ProfilePanels {
        ProfilePanels(store: store, presentPanel: { panel, then in
            let done: (NSApplication.ModalResponse) -> Void = { if $0 == .OK { then() } }
            if let window = NSApp.keyWindow {
                panel.beginSheetModal(for: window, completionHandler: done)
            } else {
                panel.begin(completionHandler: done)
            }
        }, presentAlert: { alert, then in
            if let window = NSApp.keyWindow {
                alert.beginSheetModal(for: window, completionHandler: then)
            } else {
                then(alert.runModal())
            }
        })
    }

    static func type(_ fileExtension: String) -> UTType { UTType(filenameExtension: fileExtension) ?? .json }

    // MARK: Files

    /// Lets the person choose files of profiles and copies their profiles into the app.
    func importProfiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [Self.type(ProfileStore.profileExtension), Self.type(ProfileStore.listExtension), .json]
        presentPanel(panel) {
            let result = store.importFiles(panel.urls)
            let alert = NSAlert()
            alert.messageText = L10n.n("profiles.imported", result.added.count)
            if !result.unreadable.isEmpty {
                alert.alertStyle = .warning
                alert.informativeText = L10n.n("profiles.unreadable", result.unreadable.count) + "\n"
                    + result.unreadable.map(\.lastPathComponent).joined(separator: "\n")
            }
            later { presentAlert(alert) { _ in } }
        }
    }

    /// Saves one profile in a file of its own.
    func export(_ profile: ConversionProfile) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [Self.type(ProfileStore.profileExtension)]
        panel.nameFieldStringValue = profile.name
        presentPanel(panel) {
            guard let url = panel.url else { return }
            attempt { try store.export(profile, to: url) }
        }
    }

    /// Saves the profiles of the person in one file.
    func exportAll() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [Self.type(ProfileStore.listExtension)]
        panel.nameFieldStringValue = L10n.t("profiles.listName")
        presentPanel(panel) {
            guard let url = panel.url else { return }
            attempt { try store.export(store.userProfiles, toList: url) }
        }
    }

    // MARK: Changes

    /// Asks for a name and keeps the recipe as a new profile.
    func saveAs(_ recipe: Recipe) {
        askName(L10n.t("profiles.saveAsTitle"), initial: "", confirm: L10n.t("profiles.save")) { name in
            attempt { try store.add(recipe, named: name) }
        }
    }

    func update(_ profile: ConversionProfile, with recipe: Recipe) {
        guard !profile.isBuiltIn else { return }
        attempt { try store.update(profile.id, with: recipe) }
    }

    func rename(_ profile: ConversionProfile) {
        guard !profile.isBuiltIn else { return }
        askName(L10n.f("profiles.renameTitle", profile.name), initial: profile.name, confirm: L10n.t("profiles.rename"), except: profile.id) { name in
            attempt { try store.rename(profile.id, to: name) }
        }
    }

    func delete(_ profile: ConversionProfile) {
        guard !profile.isBuiltIn else { return }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L10n.f("profiles.deleteQuestion", profile.name)
        alert.informativeText = L10n.t("profiles.deleteDetail")
        // The answer that changes nothing is the default one.
        alert.addButton(withTitle: L10n.t("confirm.cancel"))
        alert.addButton(withTitle: L10n.t("profiles.delete")).hasDestructiveAction = true
        presentAlert(alert) { response in
            guard response == .alertSecondButtonReturn else { return }
            attempt { try store.delete(profile.id) }
        }
    }

    // MARK: Helpers

    /// After the sheet on screen has gone: a window shows one sheet at a time.
    private func later(_ work: @escaping () -> Void) { DispatchQueue.main.async(execute: work) }

    private func attempt(_ work: () throws -> Void) {
        do { try work() } catch { show(error) }
    }

    private func show(_ error: Error) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        if case ProfileError.nameTaken(let name) = error {
            alert.messageText = L10n.f("profiles.nameTaken", name)
        } else {
            alert.messageText = L10n.t("profiles.error")
            if !(error is ProfileError) { alert.informativeText = error.localizedDescription }
        }
        later { presentAlert(alert) { _ in } }
    }

    /// Asks for the name of a profile, again when the name is taken.
    private func askName(_ title: String, initial: String, confirm: String, except id: String? = nil, then: @escaping (String) -> Void) {
        let alert = NSAlert()
        alert.messageText = title
        let field = NSTextField(string: initial)
        let limit = NameLimit()
        field.delegate = limit
        field.frame = NSRect(x: 0, y: 0, width: 280, height: 24)
        field.setAccessibilityLabel(title)
        alert.accessoryView = field
        alert.addButton(withTitle: confirm)
        alert.addButton(withTitle: L10n.t("confirm.cancel"))
        alert.window.initialFirstResponder = field
        presentAlert(alert) { response in
            // The field does not keep its delegate alive.
            withExtendedLifetime(limit) {}
            guard response == .alertFirstButtonReturn else { return }
            let name = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else {
                later { askName(title, initial: initial, confirm: confirm, except: id, then: then) }
                return
            }
            guard store.isNameFree(name, except: id) else {
                let taken = NSAlert()
                taken.messageText = L10n.f("profiles.nameTaken", name)
                later { presentAlert(taken) { _ in later { askName(title, initial: name, confirm: confirm, except: id, then: then) } } }
                return
            }
            then(name)
        }
    }
}

/// Keeps the name being written within the longest one a profile can have.
final class NameLimit: NSObject, NSTextFieldDelegate {
    func controlTextDidChange(_ note: Notification) {
        guard let field = note.object as? NSTextField else { return }
        // A letter still being composed is left alone.
        if let editor = field.currentEditor() as? NSTextView, editor.hasMarkedText() { return }
        guard field.stringValue.count > ProfileStore.maxNameLength else { return }
        field.stringValue = String(field.stringValue.prefix(ProfileStore.maxNameLength))
        NSSound.beep()
    }
}

extension ConversionModel {
    /// The parameters of the window differ from the profile chosen.
    var isProfileModified: Bool { !recipe.isSameProfile(as: store.selectedProfile.recipe) }

    var profilePanels: ProfilePanels {
        ProfilePanels(store: store, presentPanel: { [weak self] panel, then in
            self?.present(panel, then: then)
        }, presentAlert: { [weak self] alert, then in
            self?.present(alert, then: then)
        })
    }

    /// Chooses a profile: its parameters take the place of the ones of the window.
    public func selectProfile(_ id: String) {
        guard !isRunning, let profile = store.profile(id) else { return }
        store.selectedProfileID = id
        var next = profile.recipe
        next.name = profile.name
        recipe = next
        selectStep(nil)
    }

    /// Keeps the parameters of the window as a new profile.
    func saveProfileAs() { profilePanels.saveAs(recipe) }
    /// Gives the profile chosen the parameters of the window.
    func updateProfile() { profilePanels.update(store.selectedProfile, with: recipe) }
    func renameProfile() { profilePanels.rename(store.selectedProfile) }
    func deleteProfile() { profilePanels.delete(store.selectedProfile) }
}
