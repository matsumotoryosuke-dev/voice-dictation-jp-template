import AppKit
import Carbon
import Foundation
import os

class CursorPaster {
    private typealias ClipboardItemSnapshot = [(NSPasteboard.PasteboardType, Data)]
    private typealias ClipboardSnapshot = [ClipboardItemSnapshot]
    private static let logger = Logger(subsystem: "com.prakashjoshipax.voiceink", category: "CursorPaster")

    enum PasteResult: Equatable {
        case commandPosted
        case commandNotPosted
        /// Direct Typing stopped part-way. Never retried: a retry could type text twice.
        case commandPartiallyPosted
        /// Cmd+V was posted, but the app never read the text (PR #1100).
        case commandNotReceived

        var didPostPasteCommand: Bool {
            self == .commandPosted
        }
    }

    struct PasteOutcome {
        let result: PasteResult
        let autoLearnGeneration: UInt64?
    }

    /// Upstream VoiceInk raised this from 0.10 s (PR #1009): the target app needs the extra
    /// time to take keyboard focus back after the recorder panel closes.
    private static let prePasteDelay: TimeInterval = 0.20
    private static let pasteShortcutEventDelay: TimeInterval = 0.01
    private static let minimumClipboardRestoreDelay: TimeInterval = 0.25
    private static let maximumClipboardRestoreDelay: TimeInterval = 5.0
    /// How long a paste the app did not take keeps watching for a late read (PR #1100).
    private static let lateReadWindow: TimeInterval = 3.0
    private static let clipboardPollInterval: TimeInterval = 0.05

    static func pasteAtCursor(_ text: String) {
        Task {
            let pasteTask = await MainActor.run {
                startPasteAtCursor(text)
            }
            _ = await pasteTask.value
        }
    }

    /// The user's clipboard while a paste has it, until that paste puts it back. Ownership is
    /// told by the pasteboard's change count, not by reading the text back, so checking it
    /// never answers a read the target app has not made yet.
    @MainActor private static var clipboardAwaitingRestore: (sessionID: String, changeCount: Int, contents: ClipboardSnapshot)?

    /// Pastes run one at a time (PR #1009), so two ⌘V never overlap. Unlike upstream, the next
    /// paste does not wait for the previous restore: a part inserted with Right Option and the
    /// stop right after it would otherwise wait out the whole restore delay.
    @MainActor private static var pasteQueueTask: Task<Void, Never>?
    /// Counts paste requests, so a text kept on the clipboard stops waiting for a late read
    /// as soon as another paste is asked for.
    @MainActor private static var pasteRequestCount = 0

    /// `autoLearnText` is what Auto Learn should follow in the field when it is more than
    /// this paste: every part of a dictation inserted while recording went on.
    @MainActor
    @discardableResult
    static func startPasteAtCursor(_ text: String, autoLearnText: String? = nil) -> Task<PasteOutcome, Never> {
        let requestedAt = ProcessInfo.processInfo.systemUptime
        pasteRequestCount += 1
        let requestNumber = pasteRequestCount
        let previousPasteTask = pasteQueueTask
        let sessionTask = Task { @MainActor in
            await previousPasteTask?.value
            return await performPasteSession(
                text, autoLearnText: autoLearnText ?? text, requestedAt: requestedAt, requestNumber: requestNumber)
        }
        pasteQueueTask = Task { @MainActor in
            _ = await sessionTask.value
        }
        return sessionTask
    }

    @MainActor
    private static func performPasteSession(
        _ text: String,
        autoLearnText: String,
        requestedAt: TimeInterval,
        requestNumber: Int
    ) async -> PasteOutcome {
        let startedAt = ProcessInfo.processInfo.systemUptime
        let queueWaitMs = elapsedMilliseconds(since: requestedAt)
        let method = PasteMethod.current()
        let directTyping = method == .directTyping
        let textToDeliver = directTyping ? DirectTextTyper.normalizedText(text) : text
        let autoLearnText = directTyping ? DirectTextTyper.normalizedText(autoLearnText) : autoLearnText
        let pasteboard = NSPasteboard.general
        let shouldRestoreClipboard = method.usesClipboard
            && UserDefaults.standard.bool(forKey: "restoreClipboardAfterPaste")
        let sessionID = UUID().uuidString
        var savedContents: ClipboardSnapshot = []
        var ownedChangeCount = pasteboard.changeCount
        var readWatcher: PasteReadWatcher?

        if method.usesClipboard {
            if !shouldRestoreClipboard {
                savedContents = []
            } else if let previous = clipboardAwaitingRestore, pasteboard.changeCount == previous.changeCount {
                // The previous paste has not put the user's clipboard back yet, so the clipboard
                // holds that paste's text. Carry the user's own contents forward instead.
                savedContents = previous.contents
            } else {
                savedContents = snapshotClipboard(from: pasteboard)
            }

            // The text goes on as a promise: the app reading it after Cmd+V tells us it took
            // the paste. Nothing here may read `.string` back, or it would answer the promise.
            let watcher = PasteReadWatcher(text: textToDeliver)
            guard
                watcher.write(
                    to: pasteboard,
                    transient: shouldRestoreClipboard,
                    sessionID: shouldRestoreClipboard ? sessionID : nil
                ),
                let writtenChangeCount = watcher.writtenChangeCount
            else {
                logger.error("Failed to prepare clipboard for paste id=\(sessionID, privacy: .public)")
                return PasteOutcome(result: .commandNotPosted, autoLearnGeneration: nil)
            }
            ownedChangeCount = writtenChangeCount
            readWatcher = watcher
        }

        // Direct Typing waits too: the target needs its focus back just as much. Upstream skips
        // the wait for Direct Typing.
        await wait(prePasteDelay)

        let application = NSWorkspace.shared.frontmostApplication
        readWatcher?.commandWillPost()
        var pasteResult = await deliverText(textToDeliver, method: method)
        var pasteRead = "not-checked"
        var verdictMs = 0
        if let readWatcher, pasteResult.didPostPasteCommand {
            let verdictStartedAt = ProcessInfo.processInfo.systemUptime
            let verdict = await readWatcher.waitForVerdict(processID: application?.processIdentifier)
            verdictMs = elapsedMilliseconds(since: verdictStartedAt)
            pasteRead = verdict.rawValue
            if verdict == .notRead || verdict == .appNotResponding {
                pasteResult = .commandNotReceived
            }
        }
        logger.notice(
            "Paste id=\(sessionID, privacy: .public) app=\(application?.bundleIdentifier ?? "unknown", privacy: .public) method=\(method.rawValue, privacy: .public) result=\(String(describing: pasteResult), privacy: .public) commandPosted=\(pasteResult.didPostPasteCommand, privacy: .public) pasteRead=\(pasteRead, privacy: .public) verdictMs=\(verdictMs, privacy: .public) queueMs=\(queueWaitMs, privacy: .public) elapsedMs=\(elapsedMilliseconds(since: startedAt), privacy: .public)"
        )
        let keptOnClipboard = readWatcher != nil && !pasteResult.didPostPasteCommand

        let autoLearnGeneration: UInt64?
        if AutoLearnSettings.isEnabled {
            autoLearnGeneration = await AutoLearnService.shared.pasteDidFinish(
                text: autoLearnText,
                processID: application?.processIdentifier,
                commandPosted: pasteResult.didPostPasteCommand
            )
        } else {
            autoLearnGeneration = nil
        }
        if keptOnClipboard, let readWatcher {
            keepTextOnClipboard(
                textToDeliver,
                watcher: readWatcher,
                savedContents: savedContents,
                shouldRestoreClipboard: shouldRestoreClipboard,
                sessionID: sessionID,
                ownedChangeCount: ownedChangeCount,
                requestNumber: requestNumber,
                on: pasteboard
            )
        } else if shouldRestoreClipboard {
            clipboardAwaitingRestore = (sessionID, ownedChangeCount, savedContents)
            scheduleClipboardRestore(
                savedContents,
                sessionID: sessionID,
                ownedChangeCount: ownedChangeCount,
                on: pasteboard
            )
        }

        return PasteOutcome(result: pasteResult, autoLearnGeneration: autoLearnGeneration)
    }

    private static func snapshotClipboard(from pasteboard: NSPasteboard) -> ClipboardSnapshot {
        (pasteboard.pasteboardItems ?? []).map { item in
            item.types.compactMap { type in
                if let data = item.data(forType: type) {
                    return (type, data)
                }
                return nil
            }
        }
    }

    @MainActor
    private static func deliverText(_ text: String, method: PasteMethod) async -> PasteResult {
        switch method {
        case .appleScript:
            return pasteUsingAppleScript() ? .commandPosted : .commandNotPosted
        case .standard:
            return await pasteFromClipboard()
        case .directTyping:
            switch await DirectTextTyper.type(text) {
            case .posted: return .commandPosted
            case .notPosted: return .commandNotPosted
            case .partiallyPosted: return .commandPartiallyPosted
            }
        }
    }

    @MainActor
    @discardableResult
    private static func scheduleClipboardRestore(
        _ savedContents: ClipboardSnapshot,
        sessionID: String,
        ownedChangeCount: Int,
        on pasteboard: NSPasteboard
    ) -> Task<Void, Never> {
        let delay = min(
            max(UserDefaults.standard.double(forKey: "clipboardRestoreDelay"), minimumClipboardRestoreDelay),
            maximumClipboardRestoreDelay
        )

        return Task { @MainActor in
            await wait(delay)
            if clipboardAwaitingRestore?.sessionID == sessionID {
                clipboardAwaitingRestore = nil
            }
            guard pasteboard.changeCount == ownedChangeCount else {
                logger.notice("Clipboard restore skipped: clipboard changed id=\(sessionID, privacy: .public)")
                return
            }
            pasteboard.clearContents()
            if !savedContents.isEmpty, !pasteboard.writeObjects(pasteboardItems(from: savedContents)) {
                logger.error("Clipboard restore failed id=\(sessionID, privacy: .public)")
                return
            }
            logger.notice("Clipboard restored id=\(sessionID, privacy: .public)")
        }
    }

    /// Shows "Copied to clipboard" when the app did not take the paste. If the app reads the
    /// text late after all, takes the notice back and restores like a normal paste; otherwise
    /// replaces the promise with an ordinary clipboard entry. Ported from PR #1100 (1028184).
    @MainActor
    private static func keepTextOnClipboard(
        _ text: String,
        watcher: PasteReadWatcher,
        savedContents: ClipboardSnapshot,
        shouldRestoreClipboard: Bool,
        sessionID: String,
        ownedChangeCount: Int,
        requestNumber: Int,
        on pasteboard: NSPasteboard
    ) {
        let noticeID = NotificationManager.shared.showNotification(
            title: String(localized: "Copied to clipboard"),
            type: .copied,
            duration: 4.0
        )
        let startedAt = ProcessInfo.processInfo.systemUptime
        Task { @MainActor in
            // Checked after every wait, so nothing is replaced once the clipboard changes.
            while true {
                guard pasteboard.changeCount == ownedChangeCount else {
                    logger.notice("Paste not received; clipboard changed since id=\(sessionID, privacy: .public)")
                    return
                }
                if watcher.wasReadAfterCommand {
                    NotificationManager.shared.dismissNotification(ifCurrent: noticeID)
                    logger.notice("Paste read late id=\(sessionID, privacy: .public) afterMs=\(elapsedMilliseconds(since: startedAt), privacy: .public)")
                    if shouldRestoreClipboard {
                        await scheduleClipboardRestore(
                            savedContents,
                            sessionID: sessionID,
                            ownedChangeCount: ownedChangeCount,
                            on: pasteboard
                        ).value
                    }
                    return
                }
                if pasteRequestCount != requestNumber
                    || ProcessInfo.processInfo.systemUptime - startedAt >= lateReadWindow {
                    break
                }
                await wait(clipboardPollInterval)
            }
            let copied = ClipboardManager.copyToClipboard(text)
            logger.notice("Paste not received; kept text on clipboard id=\(sessionID, privacy: .public) copied=\(copied, privacy: .public)")
        }
    }

    private static func pasteboardItems(from snapshot: ClipboardSnapshot) -> [NSPasteboardItem] {
        snapshot.map { itemSnapshot in
            let item = NSPasteboardItem()
            for (type, data) in itemSnapshot {
                item.setData(data, forType: type)
            }
            return item
        }
    }

    // MARK: - AppleScript paste

    // "X – QWERTY ⌘" layouts remap to QWERTY when Command is held, so keystroke "v" resolves
    // the wrong key code. key code 9 (physical V) bypasses layout translation for those layouts.
    private static func makeScript(_ source: String) -> NSAppleScript? {
        let script = NSAppleScript(source: source)
        var error: NSDictionary?
        script?.compileAndReturnError(&error)
        return script
    }

    private static let pasteScriptKeystroke = makeScript(
        "tell application \"System Events\" to keystroke \"v\" using command down")
    private static let pasteScriptKeyCode = makeScript(
        "tell application \"System Events\" to key code 9 using command down")

    @MainActor
    private static var layoutSwitchesToQWERTYOnCommand: Bool {
        let source = TISCopyCurrentKeyboardInputSource().takeRetainedValue()
        guard let nameRef = TISGetInputSourceProperty(source, kTISPropertyLocalizedName) else { return false }
        return (Unmanaged<CFString>.fromOpaque(nameRef).takeUnretainedValue() as String).hasSuffix("⌘")
    }

    @MainActor
    private static func pasteUsingAppleScript() -> Bool {
        guard let script = layoutSwitchesToQWERTYOnCommand ? pasteScriptKeyCode : pasteScriptKeystroke else {
            logger.error("AppleScript paste script is unavailable")
            return false
        }

        var error: NSDictionary?
        script.executeAndReturnError(&error)
        if let error {
            logger.error("AppleScript paste failed: \(String(describing: error), privacy: .public)")
        }
        return error == nil
    }

    // MARK: - CGEvent paste

    // Posts Cmd+V via CGEvent without modifying the active input source.
    @MainActor
    private static func pasteFromClipboard() async -> PasteResult {
        guard AXIsProcessTrusted() else {
            logger.error("Accessibility permission is required to paste with simulated key events")
            return .commandNotPosted
        }

        let source = CGEventSource(stateID: .privateState)

        guard let cmdDown = CGEvent(keyboardEventSource: source, virtualKey: 0x37, keyDown: true),
            let vDown = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: true),
            let vUp = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: false),
            let cmdUp = CGEvent(keyboardEventSource: source, virtualKey: 0x37, keyDown: false)
        else {
            logger.error("Failed to create Cmd+V keyboard events")
            return .commandNotPosted
        }

        cmdDown.flags = .maskCommand
        vDown.flags = .maskCommand
        vUp.flags = .maskCommand
        cmdUp.flags = []

        cmdDown.post(tap: .cghidEventTap)
        await wait(pasteShortcutEventDelay)
        vDown.post(tap: .cghidEventTap)
        await wait(pasteShortcutEventDelay)
        vUp.post(tap: .cghidEventTap)
        await wait(pasteShortcutEventDelay)
        cmdUp.post(tap: .cghidEventTap)

        return .commandPosted
    }

    private static func elapsedMilliseconds(since start: TimeInterval) -> Int {
        Int((ProcessInfo.processInfo.systemUptime - start) * 1_000)
    }

    private static func wait(_ seconds: TimeInterval) async {
        guard seconds > 0 else { return }
        let nanoseconds = UInt64(seconds * 1_000_000_000)
        try? await Task.sleep(nanoseconds: nanoseconds)
    }

    // MARK: - Send Key

    static func performSendKey(_ key: FinishAndSendKey) {
        guard key.isEnabled else { return }
        guard AXIsProcessTrusted() else { return }

        let source = CGEventSource(stateID: .privateState)
        let enterDown = CGEvent(keyboardEventSource: source, virtualKey: 0x24, keyDown: true)
        let enterUp = CGEvent(keyboardEventSource: source, virtualKey: 0x24, keyDown: false)

        switch key {
        case .none: return
        case .enter: break
        case .shiftEnter:
            enterDown?.flags = .maskShift
            enterUp?.flags = .maskShift
        case .commandEnter:
            enterDown?.flags = .maskCommand
            enterUp?.flags = .maskCommand
        }

        enterDown?.post(tap: .cghidEventTap)
        enterUp?.post(tap: .cghidEventTap)
    }
}
