import AppKit
import SwiftUI
import WebKit
import WorkspaceCore

/// Keeps one web view per target alive, so that switching keeps open files and terminals.
@MainActor
final class WebViewStore {
    private var views: [String: EditorWebView] = [:]
    /// Files to open, by target path, for editors that have no web view yet.
    private var pendingFiles: [String: String] = [:]
    /// Target paths of editors without a web view yet that must show their Claude tab.
    private var pendingClaude: Set<String> = []

    func webView(path: String, url: URL) -> EditorWebView {
        if let view = views[path], view.editorURL == url { return view }
        let file = pendingFiles.removeValue(forKey: path)
        let view = EditorWebView(editorURL: url, loading: file.map { QuickOpen.editorURL(url, opening: $0) } ?? url)
        views[path] = view
        if pendingClaude.remove(path) != nil { view.openClaude() }
        return view
    }

    /// Shows the last Claude Code tab in VS Code of the folder `path`, also when VS Code still starts.
    func openClaude(path: String) {
        if let view = views[path] { view.openClaude() } else { pendingClaude.insert(path) }
    }

    func hasView(path: String) -> Bool { views[path] != nil }

    /// Opens `file` of the folder `path` in its VS Code. VS Code loads again, because it reads the file from the address.
    func open(file: String, path: String) {
        if let view = views[path] {
            view.load(URLRequest(url: QuickOpen.editorURL(view.editorURL, opening: file)))
        } else {
            pendingFiles[path] = file
        }
    }

    /// Loads the editor again, for example to use a new VS Code server and updated extensions.
    func reload(path: String) {
        views[path]?.reload()
    }

    func remove(path: String) {
        views[path]?.stopLoading()
        views[path] = nil
    }
}

/// A web view that sends the editor shortcuts to the editor instead of the app menu.
final class EditorWebView: WKWebView, WKUIDelegate, WKNavigationDelegate {
    let editorURL: URL

    /// Shortcuts that stay with the app: quit, hide, minimize, settings and the Edit menu.
    private static let appKeys: Set<String> = ["q", "h", "m", ",", "c", "v", "x", "a", "z"]
    /// Shortcuts of the app menu that the page must not see: ⌘1 to ⌘5 and **Open Quickly**.
    /// WebKit gives the page every key first, and VS Code uses these keys itself.
    private static let menuKeys: Set<String> = ["1", "2", "3", "4", "5", "g"]

    /// - Parameter url: the first address to load: `editorURL`, or an address that also opens a file.
    init(editorURL: URL, loading url: URL) {
        self.editorURL = editorURL
        let configuration = WKWebViewConfiguration()
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = true
        super.init(frame: .zero, configuration: configuration)
        uiDelegate = self
        navigationDelegate = self
        if #available(macOS 13.3, *) { isInspectable = true }
        load(URLRequest(url: url))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Time stamp of the last event sent to the editor. WebKit can send an event that the page
    /// did not handle back to the window; that second pass must go to the app menu.
    private var lastForwardedTimestamp: TimeInterval = -1

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard flags.contains(.command), isFocused, event.timestamp != lastForwardedTimestamp,
              let key = event.charactersIgnoringModifiers?.lowercased() else {
            return super.performKeyEquivalent(with: event)
        }
        let plain = !flags.contains(.shift) && !flags.contains(.option) && !flags.contains(.control)
        if plain && Self.menuKeys.contains(key) { return false }
        let isAppKey = Self.appKeys.contains(key) && !flags.contains(.shift) && !flags.contains(.option)
        if isAppKey {
            return super.performKeyEquivalent(with: event)
        }
        lastForwardedTimestamp = event.timestamp
        keyDown(with: event)
        return true
    }

    private var isFocused: Bool {
        guard let responder = window?.firstResponder as? NSView else { return false }
        return responder === self || responder.isDescendant(of: self)
    }

    /// The checks left while the app waits for VS Code to load, and the keys left to send. See `EditorClaude`.
    private var claudeChecks = 0
    private var claudeTries = 0
    private var claudeKeySent = false

    /// Goes to the last Claude Code tab of VS Code, also when the page still loads.
    func openClaude() {
        let isChecking = claudeChecks > 0
        claudeChecks = 300
        claudeTries = EditorClaude.tries
        claudeKeySent = false
        if !isChecking { checkClaude() }
    }

    private func checkClaude() {
        claudeChecks -= 1
        evaluateJavaScript(EditorClaude.stateScript) { [weak self] result, _ in
            guard let self, claudeChecks > 0 else { return }
            // A hidden web view gets no keys: it waits until it shows.
            switch EditorClaude.step(state: window == nil ? 0 : result as? Int, sent: claudeKeySent, triesLeft: claudeTries) {
            case .stop:
                claudeChecks = 0
                return
            case .send:
                claudeTries -= 1
                claudeKeySent = true
                sendClaudeKey()
            case .wait:
                break
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.checkClaude() }
        }
    }

    /// Sends `ImageFiles.claudeKey` to the page, like a key press of the user.
    private func sendClaudeKey() {
        guard let window else { return }
        window.makeFirstResponder(self)
        let key = String(Character(UnicodeScalar(UInt16(NSF19FunctionKey))!))
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            guard let event = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: [.control, .option, .shift],
                                               timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                               context: nil, characters: key, charactersIgnoringModifiers: key,
                                               isARepeat: false, keyCode: ImageFiles.claudeKey.keyCode) else { continue }
            if type == .keyDown { keyDown(with: event) } else { keyUp(with: event) }
        }
    }

    // While the server downloads a new VS Code version, it shows a page that does not load the editor by itself.
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        webView.evaluateJavaScript("document.body ? document.body.innerText : ''") { [weak self] result, _ in
            guard let text = result as? String, !EditorWait.isEditorPage(status: 200, body: text) else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { self?.reload() }
        }
    }

    // Links and sign-in pages open in the default browser of the Mac.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url { NSWorkspace.shared.open(url) }
        return nil
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
        guard navigationAction.targetFrame?.isMainFrame ?? false,
              let url = navigationAction.request.url,
              url.host != editorURL.host || url.port != editorURL.port else {
            decisionHandler(.allow)
            return
        }
        NSWorkspace.shared.open(url)
        decisionHandler(.cancel)
    }
}

/// Shows a kept-alive view, an editor or a terminal, in SwiftUI. The view keeps its state when SwiftUI hides it.
struct KeptAliveView: NSViewRepresentable {
    let view: NSView
    /// `true` gives the view the keyboard when it appears.
    var takesFocus = false

    final class Coordinator {
        var hadFocus = false
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView {
        let container = NSView()
        attach(to: container)
        return container
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        if view.superview !== nsView { attach(to: nsView) }
        // Only when the view appears, so that a later update does not take the keyboard from the sidebar.
        if takesFocus && !context.coordinator.hadFocus {
            DispatchQueue.main.async { [view] in view.window?.makeFirstResponder(view) }
        }
        context.coordinator.hadFocus = takesFocus
    }

    private func attach(to container: NSView) {
        view.removeFromSuperview()
        view.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(view)
        NSLayoutConstraint.activate([
            view.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            view.topAnchor.constraint(equalTo: container.topAnchor),
            view.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
    }
}
