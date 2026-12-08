import AppKit
import SwiftUI

// Exercise the real settings view without starting recording, timers, or hooks.
// This also lets a relocated .app prove that its resources are self-contained.
if CommandLine.arguments == [CommandLine.arguments[0], "--probe-settings"] {
    // KeyboardShortcuts and SettingsView can initialize defaults while rendering.
    // Only the checker-created copy may run this probe, never the user's app.
    guard Bundle.main.bundleIdentifier?.hasPrefix(
        Config.bundleIdentifier + ".settings-probe."
    ) == true else {
        fputs("Splitvox: use scripts/check-packaged-settings.sh for an isolated probe.\n", stderr)
        exit(2)
    }
    MainActor.assumeIsolated {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 640, height: 800),
            styleMask: [.titled], backing: .buffered, defer: false
        )
        let view = NSHostingView(rootView: SettingsView())
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        _ = view.fittingSize
        print("settings_view=ok")
    }
    exit(0)
}

// Diagnostics run headless and exit; they must not start the menu bar app.
if let index = CommandLine.arguments.firstIndex(of: "--probe-detect") {
    let seconds = CommandLine.arguments.dropFirst(index + 1).first.flatMap(Double.init) ?? 60
    let preferences = PreferenceStore()
    ProbeCommand.probeDetect(
        bundleIDs: preferences.meetingBundleIDs,
        seconds: seconds,
        conditions: preferences.autoRecordConditions,
        excludedBundleIDs: preferences.excludedBundleIDs,
        timing: preferences.autoRecordTiming
    )
    exit(0)
}

if CommandLine.arguments.contains("--list-apps") {
    ProbeCommand.listApps(configured: PreferenceStore().meetingBundleIDs)
    exit(0)
}

if CommandLine.arguments.contains("--probe-tap") {
    ProbeCommand.run(bundleIDs: Config.defaultMeetingBundleIDs)
    exit(0)
}

if CommandLine.arguments.contains("--probe-aggregate") {
    ProbeCommand.probeAggregate(
        bundleIDs: Config.defaultMeetingBundleIDs,
        preferredInputUID: nil
    )
    exit(0)
}

if let index = CommandLine.arguments.firstIndex(of: "--probe-live") {
    let seconds = CommandLine.arguments.dropFirst(index + 1).first.flatMap(Double.init) ?? 20
    let done = DispatchSemaphore(value: 0)
    Task {
        await ProbeCommand.probeLive(
            // Use the saved settings, not the built-in defaults, so this probe
            // exercises exactly what the app runs with.
            bundleIDs: PreferenceStore().meetingBundleIDs,
            preferredInputUID: PreferenceStore().inputDeviceUID,
            seconds: seconds,
            outputDirectory: FileManager.default.temporaryDirectory
                .appendingPathComponent("splitvox-live", isDirectory: true),
            pollProcessesWhileRecording: CommandLine.arguments.contains("--poll")
        )
        done.signal()
    }
    done.wait()
    exit(0)
}

if let index = CommandLine.arguments.firstIndex(of: "--probe-full") {
    let seconds = CommandLine.arguments.dropFirst(index + 1).first.flatMap(Double.init) ?? 20
    let done = DispatchSemaphore(value: 0)
    Task {
        await ProbeCommand.probeFull(
            bundleIDs: Config.defaultMeetingBundleIDs,
            preferredInputUID: nil,
            seconds: seconds,
            outputDirectory: FileManager.default.temporaryDirectory
                .appendingPathComponent("splitvox-probe", isDirectory: true)
        )
        done.signal()
    }
    done.wait()
    exit(0)
}

if let index = CommandLine.arguments.firstIndex(of: "--probe-transcribe") {
    let directory = CommandLine.arguments.dropFirst(index + 1).first.map {
        URL(fileURLWithPath: $0)
    } ?? FileManager.default.temporaryDirectory
        .appendingPathComponent("splitvox-probe", isDirectory: true)

    // Top-level code cannot await, so the async probe is driven to completion
    // before the process exits.
    let done = DispatchSemaphore(value: 0)
    Task {
        await ProbeCommand.probeTranscribe(directory: directory)
        done.signal()
    }
    done.wait()
    exit(0)
}

if let index = CommandLine.arguments.firstIndex(of: "--probe-record") {
    let seconds = CommandLine.arguments.dropFirst(index + 1).first.flatMap(Double.init) ?? 20
    // `--input <uid>` pins the microphone, so a probe is not at the mercy of
    // whatever macOS currently considers the default input.
    let inputUID = CommandLine.arguments.firstIndex(of: "--input")
        .flatMap { CommandLine.arguments.dropFirst($0 + 1).first }
    ProbeCommand.probeRecord(
        bundleIDs: Config.defaultMeetingBundleIDs,
        preferredInputUID: inputUID,
        seconds: seconds,
        outputDirectory: FileManager.default.temporaryDirectory
            .appendingPathComponent("splitvox-probe", isDirectory: true)
    )
    exit(0)
}

// Unknown CLI options must fail before starting an accessory process. Host
// integrations belong to external commands, rather than compatibility shims.
if CommandLine.arguments.dropFirst().contains(where: { $0.hasPrefix("--") }) {
    fputs("Splitvox: unknown option. Configure integrations as external local commands.\n", stderr)
    exit(2)
}

// Menu-bar-only app: no Dock icon, no Cmd+Tab entry.
// Program entry runs on the main thread == the main actor.
MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
