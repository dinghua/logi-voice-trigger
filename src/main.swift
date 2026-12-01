import AppKit
import ApplicationServices
import CoreGraphics
import Darwin
import Foundation

struct ModifierSpec {
    let keyCode: CGKeyCode
    let modifierMask: UInt64
    let deviceMask: UInt64
}

enum TriggerMode: String {
    case gemini
    case doubleTap = "double-tap"
    case singleTap = "single-tap"
}

enum ResolvedAction: String {
    case cmdD = "cmd-d"
    case singleTap = "single-tap"
    case doubleTap = "double-tap"
}

let supportedKeys: [String: ModifierSpec] = [
    "right-option":  ModifierSpec(keyCode: 61, modifierMask: CGEventFlags.maskAlternate.rawValue, deviceMask: 0x40),
    "left-option":   ModifierSpec(keyCode: 58, modifierMask: CGEventFlags.maskAlternate.rawValue, deviceMask: 0x20),
    "right-command": ModifierSpec(keyCode: 54, modifierMask: CGEventFlags.maskCommand.rawValue,   deviceMask: 0x10),
    "left-command":  ModifierSpec(keyCode: 55, modifierMask: CGEventFlags.maskCommand.rawValue,   deviceMask: 0x08),
    "right-shift":   ModifierSpec(keyCode: 60, modifierMask: CGEventFlags.maskShift.rawValue,     deviceMask: 0x04),
    "left-shift":    ModifierSpec(keyCode: 56, modifierMask: CGEventFlags.maskShift.rawValue,     deviceMask: 0x02),
    "right-control": ModifierSpec(keyCode: 62, modifierMask: CGEventFlags.maskControl.rawValue,   deviceMask: 0x2000),
    "left-control":  ModifierSpec(keyCode: 59, modifierMask: CGEventFlags.maskControl.rawValue,   deviceMask: 0x01),
]

func printUsage() {
    let keys = supportedKeys.keys.sorted().joined(separator: ", ")
    print("""
    Usage: LogiVoiceTrigger [options]

    Options:
      --key <name>     Target modifier key (default from Info.plist LVTKey, or right-option)
                       Supported: \(keys)
      --mode <mode>    Trigger mode: gemini, double-tap, single-tap
                       (default from Info.plist LVTMode, or gemini)
      --dry-run        Print resolved config and planned action without posting events
      -h, --help       Show this help message
    """)
}

// Parse CLI arguments, falling back to Info.plist (LVTKey / LVTMode) then defaults.
var keyName = (Bundle.main.object(forInfoDictionaryKey: "LVTKey") as? String) ?? "right-option"
var modeName = (Bundle.main.object(forInfoDictionaryKey: "LVTMode") as? String) ?? "gemini"
var dryRun = false

var idx = 1
let args = CommandLine.arguments
while idx < args.count {
    switch args[idx] {
    case "-h", "--help":
        printUsage()
        exit(0)
    case "--dry-run":
        dryRun = true
    case "--key":
        idx += 1
        guard idx < args.count else {
            fputs("Error: --key requires a value\n", stderr)
            exit(2)
        }
        keyName = args[idx]
    case "--mode":
        idx += 1
        guard idx < args.count else {
            fputs("Error: --mode requires a value\n", stderr)
            exit(2)
        }
        modeName = args[idx]
    default:
        fputs("Error: unknown option '\(args[idx])'\n", stderr)
        exit(2)
    }
    idx += 1
}

guard let spec = supportedKeys[keyName] else {
    fputs("Error: unsupported key '\(keyName)'\n", stderr)
    exit(2)
}

guard let mode = TriggerMode(rawValue: modeName) else {
    fputs("Error: unsupported mode '\(modeName)' (expected gemini, double-tap, or single-tap)\n", stderr)
    exit(2)
}

func isGeminiFrontmost() -> Bool {
    return NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.google.GeminiMacOS"
}

/// Detects Gemini's Talk to Window floating overlay/highlight panel via window owner and layer.
/// Only reads owner name and layer metadata, which does not require Screen Recording permission.
func isGeminiTalkActive() -> Bool {
    guard let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else {
        return false
    }
    for window in info {
        let owner = window[kCGWindowOwnerName as String] as? String ?? ""
        let layer = window[kCGWindowLayer as String] as? Int ?? 0
        if owner == "Gemini" && (layer == 2 || layer == 3) {
            return true
        }
    }
    return false
}

let geminiFrontmost = (mode == .gemini) ? isGeminiFrontmost() : false
let geminiActive = (mode == .gemini && !geminiFrontmost) ? isGeminiTalkActive() : false

let action: ResolvedAction
switch mode {
case .gemini:
    if geminiFrontmost {
        action = .cmdD
    } else if geminiActive {
        action = .singleTap
    } else {
        action = .doubleTap
    }
case .doubleTap:
    action = .doubleTap
case .singleTap:
    action = .singleTap
}

if dryRun {
    print("key=\(keyName) keyCode=\(spec.keyCode) mode=\(mode.rawValue) geminiFrontmost=\(geminiFrontmost) geminiActive=\(geminiActive) action=\(action.rawValue)")
    exit(0)
}

// Non-blocking lock prevents interleaved events on rapid accidental clicks.
let lockPath = (NSTemporaryDirectory() as NSString).appendingPathComponent("logi-voice-trigger.lock")
let lockFD = open(lockPath, O_CREAT | O_RDWR, 0o600)
if lockFD >= 0 {
    if flock(lockFD, LOCK_EX | LOCK_NB) != 0 {
        exit(0)
    }
}

let promptOptions = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
guard AXIsProcessTrustedWithOptions(promptOptions) else {
    exit(1)
}

// Use .privateState with explicit flags so stale modifiers in .hidSystemState
// (e.g. a leftover Command flag after synthetic Cmd+C context capture) never leak in.
guard let source = CGEventSource(stateID: .privateState) else {
    exit(2)
}

let nxNonCoalescedMask: UInt64 = 0x100

func postModifier(down: Bool) {
    guard let event = CGEvent(keyboardEventSource: source, virtualKey: spec.keyCode, keyDown: down) else {
        return
    }
    event.type = .flagsChanged
    event.flags = CGEventFlags(rawValue: down ? (spec.modifierMask | spec.deviceMask | nxNonCoalescedMask) : nxNonCoalescedMask)
    event.post(tap: .cghidEventTap)
}

func postCommandD() {
    let keyCodeD: CGKeyCode = 2 // kVK_ANSI_D
    let cmdFlags = CGEventFlags(rawValue: CGEventFlags.maskCommand.rawValue | 0x08 | nxNonCoalescedMask)
    guard let down = CGEvent(keyboardEventSource: source, virtualKey: keyCodeD, keyDown: true),
          let up = CGEvent(keyboardEventSource: source, virtualKey: keyCodeD, keyDown: false) else {
        return
    }
    down.flags = cmdFlags
    up.flags = cmdFlags
    down.post(tap: .cghidEventTap)
    usleep(40_000)
    up.post(tap: .cghidEventTap)
    usleep(20_000)
}

switch action {
case .cmdD:
    postCommandD()
case .singleTap:
    postModifier(down: true)
    usleep(50_000)
    postModifier(down: false)
    usleep(20_000)
case .doubleTap:
    postModifier(down: true)
    usleep(40_000)
    postModifier(down: false)
    usleep(80_000)
    postModifier(down: true)
    usleep(40_000)
    postModifier(down: false)
    usleep(20_000)
}
