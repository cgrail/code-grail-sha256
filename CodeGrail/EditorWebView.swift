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
    /// Opens a link of the editor in `path` on the Mac: the link, the address of the editor and the path.
    var openLink: (URL, URL, String) -> Void = { url, _, _ in NSWorkspace.shared.open(url) }

    func webView(path: String, url: URL) -> EditorWebView {
        if let view = views[path], view.editorURL == url { return view }
        let file = pendingFiles.removeValue(forKey: path)
        let view = EditorWebView(editorURL: url, loading: file.map { QuickOpen.editorURL(url, opening: $0) } ?? url) { [weak self] in
            self?.openLink($0, url, path)
        }
        views[path] = view
        return view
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
    private let openLink: (URL) -> Void

    /// Shortcuts that stay with the app: quit, hide, minimize, settings and the Edit menu.
    private static let appKeys: Set<String> = ["q", "h", "m", ",", "c", "v", "x", "a", "z"]
    /// Shortcuts of the app menu that the page must not see: ⌘1 to ⌘5 and **Open Quickly**.
    /// WebKit gives the page every key first, and VS Code uses these keys itself.
    private static let menuKeys: Set<String> = ["1", "2", "3", "4", "5", "g"]

    /// - Parameter url: the first address to load: `editorURL`, or an address that also opens a file.
    /// - Parameter openLink: opens a link on the Mac, with the port on the Mac for a server in the container.
    init(editorURL: URL, loading url: URL, openLink: @escaping (URL) -> Void) {
        self.editorURL = editorURL
        self.openLink = openLink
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
        // ⌥⌘1 to ⌥⌘5 run the command buttons of the folder.
        if flags == [.command, .option] && ["1", "2", "3", "4", "5"].contains(key) { return false }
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
        if let url = navigationAction.request.url { openLink(url) }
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
        openLink(url)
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
