//
//  SentryBootstrap.swift
//  dime
//
//  This build doesn't include Sentry and reports nothing. What's left is what the rest of the app calls:
//  the sheet breadcrumbs, which only reach the device's own log, and the hang watchdog's tag names.
//

import Foundation
import SwiftUI

private enum SheetDiagnostics {
    @MainActor private static var lastSheet: (name: String, uptime: TimeInterval)?

    @MainActor fileprivate static func record(_ name: StaticString) {
        let route = String(describing: name)
        let uptime = ProcessInfo.processInfo.systemUptime
        // SwiftUI can ask for the same content more than once during a transition.
        if let lastSheet, lastSheet.name == route, uptime - lastSheet.uptime < 1 {
            return
        }

        lastSheet = (route, uptime)
        DataIntegrityLog.breadcrumb("presenting sheet", tokens: ["sheet": route])
    }
}

extension View {
    @MainActor
    func diagnosedSheet<Sheet: View>(
        _ name: StaticString,
        isPresented: Binding<Bool>,
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping @MainActor () -> Sheet
    ) -> some View {
        sheet(isPresented: isPresented, onDismiss: onDismiss) {
            let _ = SheetDiagnostics.record(name)
            content()
        }
    }

    @MainActor
    func diagnosedSheet<Item: Identifiable, Sheet: View>(
        _ name: StaticString,
        item: Binding<Item?>,
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping @MainActor (Item) -> Sheet
    ) -> some View {
        sheet(item: item, onDismiss: onDismiss) { selection in
            let _ = SheetDiagnostics.record(name)
            content(selection)
        }
    }
}

enum HangWatchdog {
    static let tagKeys = ["hang.runloop", "hang.paused", "hang.operation", "hang.cloudkit", "hang.appstate", "hang.screen"]

    static func tags(from report: [String: String]) -> [String: String] {
        [
            "hang.runloop": report["runLoop"] ?? "unknown",
            "hang.paused": report["paused"] ?? "unknown",
            "hang.operation": report["operation"] ?? "none",
            "hang.cloudkit": report["cloudKit"] ?? "none",
            "hang.appstate": report["appState"] ?? "unknown",
            "hang.screen": report["screen"] ?? "unknown"
        ]
    }
}
