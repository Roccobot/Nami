//
//  ServiceLaunch.swift
//  Not part of Nami: Tests/run_in_app_checks.py --service-launch runs it to start the throwaway
//  copy of the app as macOS starts an app that must run one of its services. The launch event
//  says so (keyAELaunchedAsServiceItem), and the `open` command can't send one.
//  swift Tests/ServiceLaunch.swift <app> [NAME=value ...]: the values are the environment of the app.
//

import AppKit

let arguments = CommandLine.arguments
guard arguments.count > 1 else {
    FileHandle.standardError.write(Data("usage: swift Tests/ServiceLaunch.swift <app> [NAME=value ...]\n".utf8))
    exit(2)
}
let event = NSAppleEventDescriptor(eventClass: AEEventClass(kCoreEventClass), eventID: AEEventID(kAEOpenApplication), targetDescriptor: nil,
                                   returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
event.setParam(NSAppleEventDescriptor(enumCode: OSType(keyAELaunchedAsServiceItem)), forKeyword: AEKeyword(keyAEPropData))
let configuration = NSWorkspace.OpenConfiguration()
configuration.appleEvent = event
configuration.activates = false
configuration.addsToRecentItems = false
configuration.createsNewApplicationInstance = true
configuration.environment = Dictionary(arguments.dropFirst(2).compactMap { pair -> (String, String)? in
    let parts = pair.split(separator: "=", maxSplits: 1)
    return parts.count == 2 ? (String(parts[0]), String(parts[1])) : nil
}, uniquingKeysWith: { $1 })
var failure: Error?, isDone = false
NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: arguments[1]), configuration: configuration) { _, error in
    failure = error
    isDone = true
}
while !isDone { RunLoop.main.run(until: Date().addingTimeInterval(0.1)) }
if let failure = failure {
    FileHandle.standardError.write(Data("The app did not start: \(failure.localizedDescription)\n".utf8))
    exit(1)
}
