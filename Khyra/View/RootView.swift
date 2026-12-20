//
//  RootView.swift
//  Khyra
//
//  Created by Tufan Cakir on 31.07.26.
//

import SwiftUI
import WebKit

struct RootView: View {
    @State private var editorModel: EditorModel
    @State private var restored = false
    @State private var navigationPath: [AppRoute] = []
    @State private var selectedTab: AppTab = .home

    init(model: EditorModel) {
        _editorModel = State(initialValue: model)
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            homeTab
            editorTab
            aiTab
            documentationTab
            settingsTab
        }
        .onAppear {
            guard !restored else { return }
            restored = true
            guard !editorModel.hasActiveProject,
                let id = UserDefaults.standard.string(
                    forKey: ProjectStore.lastKey
                ),
                let project = ProjectStore.loadProjects().first(where: {
                    $0.id.uuidString == id
                })
            else { return }
            editorModel.loadProject(project)
            selectedTab = .editor
        }
        .onChange(of: selectedTab) { _, tab in
            if tab == .home && editorModel.hasActiveProject {
                editorModel.saveSession(playground: false)
            }
        }
        .modifier(SessionSaving(model: editorModel, playground: false))
        .tint(editorModel.selectedTheme.accent)
        .preferredColorScheme(
            editorModel.selectedTheme.preferredScheme
        )
        .environment(\.locale, editorModel.appLocale)
    }

    // MARK: - Home

    private var homeTab: some View {
        NavigationStack(path: $navigationPath) {
            WelcomeView(
                model: editorModel,
                navigate: navigate,
                openEditor: openEditor
            )
            .navigationDestination(for: AppRoute.self) { route in
                destination(for: route)
            }
        }
        .tabItem {
            Label(
                editorModel.appStrings.home,
                systemImage: "house"
            )
        }
        .tag(AppTab.home)
    }

    // MARK: - Editor

    private var editorTab: some View {
        NavigationStack {
            Group {
                if editorModel.hasActiveProject {
                    EditorWorkspaceView(model: editorModel)
                } else {
                    projectRequiredView
                }
            }
        }
        .tabItem {
            Label(
                editorModel.appStrings.editor,
                systemImage:
                    "chevron.left.forwardslash.chevron.right"
            )
        }
        .tag(AppTab.editor)
    }

    private var projectRequiredView: some View {
        ContentUnavailableView {
            Label(
                editorModel.appStrings.editor,
                systemImage:
                    "chevron.left.forwardslash.chevron.right"
            )
        } description: {
            Text(
                String(
                    localized: "Create or open a project first.",
                    locale: editorModel.appLocale
                )
            )
        } actions: {
            Button {
                openHome()
            } label: {
                Label(
                    String(
                        localized: "Go to Projects",
                        locale: editorModel.appLocale
                    ),
                    systemImage: "folder"
                )
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(editorModel.selectedTheme.background)
    }

    // MARK: - AI

    private var aiTab: some View {
        NavigationStack {
            AIAssistantView(model: editorModel) {
                selectedTab = .editor
            }
        }
        .tabItem {
            Label {
                Text(verbatim: "AI")
            } icon: {
                Image(systemName: "apple.intelligence")
            }
        }
        .tag(AppTab.ai)
    }

    // MARK: - Documentation

    private var documentationTab: some View {
        NavigationStack {
            DocumentationView(model: editorModel)
        }
        .tabItem {
            Label(
                editorModel.appStrings.docs,
                systemImage: "book"
            )
        }
        .tag(AppTab.docs)
    }

    // MARK: - Settings

    private var settingsTab: some View {
        NavigationStack {
            SettingsView(model: editorModel)
        }
        .tabItem {
            Label(
                editorModel.appStrings.settings,
                systemImage: "gear"
            )
        }
        .tag(AppTab.settings)
    }

    // MARK: - Destinations

    @ViewBuilder
    private func destination(for route: AppRoute) -> some View {
        switch route {
        case .preview:
            if editorModel.hasActiveProject {
                WebPreviewScreen(model: editorModel)
            } else {
                projectRequiredView
            }

        case .playground(let templateID):
            let template = ProjectTemplate.catalog(
                from: editorModel.languageStore
            ).first { $0.id == templateID }

            PlaygroundView(template: template)
        }
    }

    // MARK: - Navigation

    private func navigate(to route: AppRoute) {
        switch route {
        case .preview:
            guard editorModel.hasActiveProject else {
                openHome()
                return
            }

            selectedTab = .home
            navigationPath.append(.preview)

        case .playground:
            selectedTab = .home
            navigationPath.append(route)
        }
    }

    private func openEditor() {
        guard editorModel.hasActiveProject else {
            openHome()
            return
        }
        navigationPath.removeAll()
        selectedTab = .editor
    }

    private func openHome() {
        navigationPath.removeAll()
        selectedTab = .home
    }
}

// MARK: - Navigation Types

private enum AppTab: Hashable {
    case home
    case editor
    case ai
    case docs
    case settings
}

enum AppRoute: Hashable {
    case preview
    case playground(String?)
}

// MARK: - Web Preview

struct WebPreviewScreen: View {
    @State private var width = 0
    @State private var customWidth = "390"
    @State private var rotated = false
    @State private var dark = false
    @State private var showConsole = true
    @State private var sql: LocalSQL.Result?
    private var german: Bool { model.resolvedAppLanguageCode == "de" }
    @State private var output: String?
    @State private var logs: [String] = []
    let model: EditorModel

    var body: some View {
        Group {
            switch model.selectedLanguage.id {
            case "sql":
                if let sql {
                    SQLResults(result: sql, german: german)
                } else {
                    ProgressView()
                }
            case "json":
                if let output {
                    ScrollView([.horizontal, .vertical]) {
                        Text(verbatim: output)
                            .font(.system(.body, design: .monospaced))
                            .textSelection(.enabled)
                            .padding()
                    }
                } else {
                    ProgressView()
                }
            case "markdown":
                ScrollView {
                    Text(
                        (try? AttributedString(
                            markdown: model.activeCodeText,
                            options: .init(
                                interpretedSyntax:
                                    .inlineOnlyPreservingWhitespace
                            )
                        ))
                            ?? AttributedString(model.activeCodeText)
                    )
                    .textSelection(.enabled)
                    .padding()
                }
                .environment(\.openURL, OpenURLAction { _ in .discarded })
            case "html", "css", "javascript":
                webContent
            default:
                ContentUnavailableView(
                    model.selectedLanguage.name,
                    systemImage: "terminal",
                    description: Text(
                        model.resolvedAppLanguageCode == "de"
                            ? "Für diese Sprache ist keine lokale Laufzeit eingebaut."
                            : "No local runtime is installed for this language."
                    )
                )
            }
        }
        .task(id: model.activeCodeText) {
            let code = model.activeCodeText
            let language = model.selectedLanguage.id
            if language == "sql" {
                sql = nil
                let de = german
                let result = await Task.detached {
                    LocalSQL.execute(code, german: de)
                }.value
                if !Task.isCancelled { sql = result }
                return
            }
            guard language == "json" else { return }
            output = nil
            let value = await Task.detached {
                do {
                    let object = try JSONSerialization.jsonObject(
                        with: Data(code.utf8),
                        options: .fragmentsAllowed
                    )
                    let data = try JSONSerialization.data(
                        withJSONObject: object,
                        options: [
                            .prettyPrinted, .sortedKeys, .fragmentsAllowed,
                        ]
                    )
                    return String(decoding: data, as: UTF8.self)
                } catch { return error.localizedDescription }
            }.value
            if !Task.isCancelled { output = value }
        }
        .navigationTitle(
            model.selectedLanguage.id == "sql"
                ? "SQLite" : model.appStrings.preview
        )
        .navigationBarTitleDisplayMode(.inline)
    }

    private var webContent: some View {
        VStack(spacing: 8) {
            Picker("Viewport", selection: $width) {
                Text("Auto").tag(0)
                Text("320").tag(320)
                Text("768").tag(768)
                Text("1024").tag(1024)
                Text(german ? "Eigene" : "Custom").tag(-1)
            }
            .pickerStyle(.segmented)
            HStack {
                if width == -1 {
                    TextField("px", text: $customWidth)
                        .keyboardType(.numberPad)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 76)
                        .onChange(of: customWidth) {
                            customWidth = String(
                                customWidth.filter(\.isNumber).prefix(4)
                            )
                        }
                }
                Button {
                    rotated.toggle()
                } label: {
                    Image(systemName: "rotate.right")
                }
                .accessibilityLabel(
                    german ? "Ansicht drehen" : "Rotate Viewport"
                )
                Button {
                    dark.toggle()
                } label: {
                    Image(systemName: dark ? "sun.max" : "moon")
                }
                .accessibilityLabel(
                    german ? "Farbschema wechseln" : "Switch Color Scheme"
                )
                Spacer()
                Button {
                    showConsole.toggle()
                } label: {
                    Label(
                        "JS (\(logs.count))",
                        systemImage: showConsole ? "chevron.down" : "chevron.up"
                    )
                }
            }
            .buttonStyle(.bordered)
            GeometryReader { proxy in
                let available = proxy.size
                let chosen =
                    width == -1
                    ? min(2560, max(240, Int(customWidth) ?? 390)) : width
                let w = chosen == 0 ? max(1, available.width) : CGFloat(chosen)
                let h =
                    chosen == 0 ? max(1, available.height) : max(560, w * 1.33)
                let viewport =
                    rotated
                    ? CGSize(width: h, height: w) : CGSize(width: w, height: h)
                let scale = min(
                    1,
                    available.width / viewport.width,
                    available.height / viewport.height
                )
                HTMLPreviewWebView(
                    html: model.webPreviewHTML(),
                    onLog: { line in
                        logs = Array((logs + [line]).suffix(60))
                    }
                )
                .environment(\.colorScheme, dark ? .dark : .light)
                .frame(width: viewport.width, height: viewport.height)
                .scaleEffect(scale, anchor: .top)
                .frame(
                    width: available.width,
                    height: available.height,
                    alignment: .top
                )
                .clipped()
            }
            if showConsole && !logs.isEmpty {
                ScrollView {
                    Text(verbatim: logs.joined(separator: "\n"))
                        .font(.system(.caption, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .frame(maxHeight: 110)
            }
        }
        .padding(.horizontal, 10)
        .background(model.selectedTheme.background)
    }
}

private struct SQLResults: View {
    let result: LocalSQL.Result
    let german: Bool
    @State private var asText = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if !result.tables.isEmpty {
                    Picker("SQLite", selection: $asText) {
                        Text(german ? "Tabelle" : "Table").tag(false)
                        Text("Text").tag(true)
                    }
                    .pickerStyle(.segmented)
                }
                ForEach(result.tables.indices, id: \.self) { index in
                    let table = result.tables[index]
                    let count = table.rows.count
                    Text(
                        german
                            ? "\(count) \(count == 1 ? "Datensatz" : "Datensätze")"
                            : "\(count) \(count == 1 ? "row" : "rows")"
                    )
                    .font(.subheadline.bold())
                    ScrollView(.horizontal) {
                        if asText {
                            Text(
                                verbatim: ([table.headers] + table.rows).map {
                                    $0.joined(separator: "\t")
                                }.joined(separator: "\n")
                            )
                            .textSelection(.enabled)
                        } else {
                            Grid(
                                alignment: .leading,
                                horizontalSpacing: 0,
                                verticalSpacing: 0
                            ) {
                                cells(table.headers).bold().background(
                                    .secondary.opacity(0.18)
                                )
                                ForEach(table.rows.indices, id: \.self) { row in
                                    cells(table.rows[row]).background(
                                        .secondary.opacity(
                                            row.isMultiple(of: 2) ? 0.04 : 0.1
                                        )
                                    )
                                }
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                    }
                    .font(.system(.callout, design: .monospaced))
                }
                if !result.message.isEmpty {
                    Text(verbatim: result.message).textSelection(.enabled)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        }
    }

    private func cells(_ values: [String]) -> some View {
        GridRow {
            ForEach(values.indices, id: \.self) { column in
                Text(verbatim: values[column])
                    .textSelection(.enabled)
                    .padding(10)
                    .frame(minWidth: 68, alignment: .leading)
            }
        }
    }
}

// MARK: - WKWebView

struct HTMLPreviewWebView: UIViewRepresentable {
    let html: String
    var onLog: ((String) -> Void)? = nil

    func makeCoordinator() -> Coordinator {
        Coordinator(html: html, onLog: onLog)
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()

        configuration.websiteDataStore = .nonPersistent()
        configuration.mediaTypesRequiringUserActionForPlayback = .all
        let restrict = """
            for (const key of ['RTCPeerConnection', 'webkitRTCPeerConnection', 'WebTransport']) {
              Object.defineProperty(window, key, {value: undefined, configurable: false});
            }
            """
        configuration.userContentController.addUserScript(
            WKUserScript(
                source: restrict,
                injectionTime: .atDocumentStart,
                forMainFrameOnly: false
            )
        )

        if onLog != nil {
            let controller = configuration.userContentController
            controller.add(context.coordinator, name: "khyraConsole")
            let script = """
                (() => {
                  let count = 0;
                  const viewport = () => send('Viewport', window.innerWidth, '×', window.innerHeight);
                  window.addEventListener('load', viewport);
                  window.addEventListener('resize', viewport);
                  const send = (...args) => {
                    if (count++ < 100) window.webkit.messageHandlers.khyraConsole.postMessage(args.map(String).join(' ').slice(0, 1000));
                  };
                  for (const level of ['log', 'info', 'warn', 'error']) {
                    const original = console[level].bind(console);
                    console[level] = (...args) => { original(...args); send(level, ...args); };
                  }
                  window.addEventListener('error', event => send(event.message));
                })();
                """
            controller.addUserScript(
                WKUserScript(
                    source: script,
                    injectionTime: .atDocumentStart,
                    forMainFrameOnly: true
                )
            )
        }
        configuration.defaultWebpagePreferences
            .allowsContentJavaScript = true

        let webView = WKWebView(
            frame: .zero,
            configuration: configuration
        )

        webView.overrideUserInterfaceStyle =
            context.environment.colorScheme == .dark ? .dark : .light
        webView.navigationDelegate = context.coordinator
        webView.isOpaque = true
        webView.backgroundColor = .white
        webView.scrollView.backgroundColor = .white

        webView.loadHTMLString(Self.offlineHTML(html), baseURL: nil)

        return webView
    }

    func updateUIView(
        _ webView: WKWebView,
        context: Context
    ) {
        webView.overrideUserInterfaceStyle =
            context.environment.colorScheme == .dark ? .dark : .light
        guard context.coordinator.lastHTML != html else {
            return
        }

        context.coordinator.lastHTML = html

        webView.loadHTMLString(Self.offlineHTML(html), baseURL: nil)
    }

    static func offlineHTML(_ source: String) -> String {
        // Set the policy before parsing any project markup or running project scripts.
        let policy = """
            <!doctype html><meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src data: blob:; media-src data: blob:; font-src data:; connect-src 'none'; frame-src 'none'; worker-src 'none'; form-action 'none'; base-uri 'none'; object-src 'none'">
            <meta http-equiv="x-dns-prefetch-control" content="off">
            """
        let normalized = source.replacingOccurrences(
            of: #"(?i)<meta\s+[^>]*name\s*=\s*['"]?viewport\b[^>]*>"#,
            with: "",
            options: .regularExpression
        )
        return policy
            + #"<meta name="viewport" content="width=device-width,initial-scale=1">"#
            + normalized
    }

    final class Coordinator: NSObject, WKScriptMessageHandler,
        WKNavigationDelegate
    {
        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction
        ) async -> WKNavigationActionPolicy {
            guard navigationAction.targetFrame?.isMainFrame == true,
                navigationAction.request.url?.absoluteString == "about:blank",
                navigationAction.navigationType == .other
            else { return .cancel }
            return .allow
        }

        var lastHTML: String
        let onLog: ((String) -> Void)?

        func userContentController(
            _ userContentController: WKUserContentController,
            didReceive message: WKScriptMessage
        ) {
            guard message.frameInfo.isMainFrame,
                let text = message.body as? String
            else { return }
            onLog?(String(text.prefix(1000)))
        }

        init(html: String, onLog: ((String) -> Void)?) {
            self.onLog = onLog
            self.lastHTML = html
        }
    }
}

// MARK: - Preview

#Preview {
    RootView(model: EditorModel())
}
