//
//  EditorEnhancementsView.swift
//  Khyra
//
//  Created by Tufan Cakir on 31.07.26.
//

import SwiftUI

#if canImport(FoundationModels)
    import FoundationModels
#endif

enum EditorAIAction: String, CaseIterable, Identifiable {
    case explain
    case improve
    case repair
    case comment, tests, convert, custom

    var id: String { rawValue }

    func title(isGerman: Bool) -> String {
        switch self {
        case .explain: isGerman ? "Erklären" : "Explain"
        case .improve: isGerman ? "Verbessern" : "Improve"
        case .comment: isGerman ? "Kommentieren" : "Comment"
        case .tests: isGerman ? "Tests erstellen" : "Generate Tests"
        case .convert: isGerman ? "Konvertieren" : "Convert"
        case .custom: isGerman ? "Eigener Auftrag" : "Custom Request"
        case .repair: isGerman ? "Reparieren" : "Repair"
        }
    }

    var systemImage: String {
        switch self {
        case .explain: "text.magnifyingglass"
        case .improve: "wand.and.stars"
        case .comment: "text.bubble"
        case .tests: "checkmark.diamond"
        case .convert: "arrow.triangle.2.circlepath"
        case .custom: "pencil"
        case .repair: "wrench.and.screwdriver"
        }
    }
}

struct EditorAISelectionView: View {
    let model: EditorModel
    let initialAction: EditorAIAction

    @Environment(\.dismiss) private var dismiss
    @State private var action: EditorAIAction
    @State private var instruction = ""
    @State private var target = ""
    @State private var generation: Task<Void, Never>?
    @State private var result = ""
    @State private var isGenerating = false
    @State private var errorMessage: String?

    init(model: EditorModel, initialAction: EditorAIAction) {
        self.model = model
        self.initialAction = initialAction
        _action = State(initialValue: initialAction)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Picker("KI-Aktion", selection: $action) {
                        ForEach(EditorAIAction.allCases) { item in
                            Label(
                                item.title(isGerman: isGerman),
                                systemImage: item.systemImage
                            )
                            .tag(item)
                        }
                    }
                    .pickerStyle(.menu)
                    .disabled(isGenerating)
                    .onChange(of: action) {
                        result = ""
                        errorMessage = nil
                    }

                    if action == .custom {
                        TextField(
                            isGerman
                                ? "Was soll sich ändern?"
                                : "What should change?",
                            text: $instruction,
                            axis: .vertical
                        )
                        .textFieldStyle(.roundedBorder)
                        .disabled(isGenerating)
                        .onChange(of: instruction) { result = "" }
                    }
                    if action == .convert {
                        Picker(
                            isGerman ? "Zielsprache" : "Target Language",
                            selection: $target
                        ) {
                            Text("–").tag("")
                            ForEach(model.languageStore.languages, id: \.id) {
                                language in
                                Text(language.name).tag(language.name)
                            }
                        }
                        .disabled(isGenerating)
                        .onChange(of: target) { result = "" }
                    }

                    SelectionCodeCard(
                        code: model.selectedCode,
                        title: isGerman ? "Auswahl" : "Selection"
                    )

                    if isGenerating {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text(
                                isGerman
                                    ? "KI arbeitet lokal …"
                                    : "AI is working on device…"
                            )
                        }
                    }

                    if let errorMessage {
                        Label(
                            errorMessage,
                            systemImage: "exclamationmark.triangle.fill"
                        )
                        .foregroundStyle(.red)
                    }

                    if !result.isEmpty {
                        SelectionCodeCard(
                            code: result,
                            title: action.title(isGerman: isGerman)
                        )

                        if action != .explain {
                            CodeDiffView(
                                lines: CodeDiffEngine.compare(
                                    old: model.selectedCode,
                                    new: result
                                ),
                                theme: model.selectedTheme,
                                oldTitle: isGerman ? "Vorher" : "Before",
                                newTitle: isGerman ? "Nachher" : "After"
                            )
                            .frame(height: 230)
                            Button(isGerman ? "Verwerfen" : "Discard") {
                                result = ""
                            }
                            if action == .tests || action == .convert {
                                Button(isGerman ? "Kopieren" : "Copy") {
                                    UIPasteboard.general.string = result
                                }
                            } else {
                                Button {
                                    model.replaceSelectedCode(
                                        with: sanitizedCode(result),
                                        versionTitle:
                                            "Vor KI-\(action.title(isGerman: true))"
                                    )
                                    dismiss()
                                } label: {
                                    Label(
                                        isGerman
                                            ? "Auswahl ersetzen"
                                            : "Replace selection",
                                        systemImage: "checkmark.circle.fill"
                                    )
                                    .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.borderedProminent)
                            }
                        }
                    }

                    Button(action: generate) {
                        Label(
                            isGerman
                                ? "Mit Apple Intelligence ausführen"
                                : "Run with Apple Intelligence",
                            systemImage: "apple.intelligence"
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(
                        model.selectedCode.isEmpty || isGenerating
                            || (action == .convert && target.isEmpty)
                            || (action == .custom
                                && instruction.trimmingCharacters(
                                    in: .whitespacesAndNewlines
                                ).isEmpty)
                    )
                }
                .padding()
            }
            .navigationTitle(isGerman ? "KI für Auswahl" : "AI Selection")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isGerman ? "Schließen" : "Close") { dismiss() }
                }
            }
        }
        .onDisappear { generation?.cancel() }
        .preferredColorScheme(model.selectedTheme.preferredScheme)
    }

    private var isGerman: Bool { model.resolvedAppLanguageCode == "de" }

    private func generate() {
        guard !model.selectedCode.isEmpty else { return }
        guard #available(iOS 26.0, *) else {
            errorMessage = isGerman ? "Benötigt iOS 26." : "Requires iOS 26."
            return
        }

        isGenerating = true
        result = ""
        errorMessage = nil
        generateWithFoundationModels()
    }

    @available(iOS 26.0, *)
    private func generateWithFoundationModels() {
        #if canImport(FoundationModels)
            guard case .available = SystemLanguageModel.default.availability
            else {
                isGenerating = false
                errorMessage =
                    isGerman
                    ? "Apple Intelligence ist nicht verfügbar."
                    : "Apple Intelligence is unavailable."
                return
            }

            let selectedCode = model.selectedCode
            let language = model.selectedLanguage.name
            let task: String
            switch action {
            case .explain:
                task =
                    "Explain this code clearly and compactly in \(isGerman ? "German" : "English")."
            case .comment:
                task =
                    "Add concise comments in \(isGerman ? "German" : "English"). Return only the commented code."
            case .tests:
                task =
                    "Write unit tests for this code. For Swift use Swift Testing. Return only test code."
            case .convert:
                task = "Translate the code to \(target). Return only code."
            case .custom:
                task = "\(instruction) Return only replacement code."
            case .improve:
                task =
                    "Improve readability, safety, and modern API usage. Return only replacement code."
            case .repair:
                if let diagnostic = model.selectedDiagnostic {
                    task =
                        """
                        Repair only this diagnostic: \(diagnostic.message)
                        Make the smallest possible edit. Do not add missing \
                        closing tags when the diagnostic only requires a \
                        delimiter such as >. Return only replacement code.
                        """
                } else {
                    task =
                        "Repair errors while preserving behavior. Make the smallest possible edit. Return only replacement code."
                }
            }

            generation = Task {
                defer { isGenerating = false }
                do {
                    let session = LanguageModelSession(
                        instructions: """
                            You are Khyra's precise code assistant.
                            Never invent unavailable APIs. Keep the response compact.
                            """
                    )
                    let response = try await session.respond(
                        to: """
                            Language: \(language)
                            Task: \(task)

                            Selected code:
                            \(selectedCode)
                            """
                    )
                    try Task.checkCancellation()
                    result =
                        action == .explain
                        ? response.content.trimmingCharacters(
                            in: .whitespacesAndNewlines
                        )
                        : sanitizedCode(response.content)
                } catch {
                    guard !Task.isCancelled else { return }
                    errorMessage =
                        isGerman
                        ? "Die KI-Aktion konnte nicht ausgeführt werden."
                        : "The AI action could not be completed."
                }
            }
        #else
            isGenerating = false
            errorMessage =
                isGerman
                ? "Foundation Models fehlt."
                : "Foundation Models is unavailable."
        #endif
    }

    private func sanitizedCode(_ value: String) -> String {
        var code = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if code.hasPrefix("```"), let end = code.firstIndex(of: "\n") {
            code = String(code[code.index(after: end)...])
        }
        if code.hasSuffix("```") {
            code.removeLast(3)
        }
        return code.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

private struct SelectionCodeCard: View {
    let code: String
    let title: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline)
            Text(code.isEmpty ? "—" : code)
                .font(.system(.callout, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding()
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 14))
    }
}

struct InlineDiagnosticsView: View {
    let issues: [LintIssue]
    let theme: EditorTheme
    let isGerman: Bool
    let onSelect: (LintIssue) -> Void
    let onQuickFix: (LintIssue) -> Void
    let onAIFix: (LintIssue) -> Void

    var body: some View {
        if !issues.isEmpty {
            ScrollView(.vertical) {
                VStack(spacing: 6) {
                    ForEach(issues.prefix(3)) { issue in
                        InlineDiagnosticCard(
                            issue: issue,
                            theme: theme,
                            isGerman: isGerman,
                            onSelect: { onSelect(issue) },
                            onQuickFix: { onQuickFix(issue) },
                            onAIFix: { onAIFix(issue) }
                        )
                    }
                    if issues.count > 3 {
                        Text(
                            isGerman
                                ? "\(issues.count - 3) weitere in der Konsole"
                                : "\(issues.count - 3) more in the console"
                        )
                        .font(.caption2)
                        .foregroundStyle(theme.secondaryText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
            }
            .scrollIndicators(.hidden)
            .frame(maxHeight: 142)
            .background(theme.panelBackground)
        }
    }
}

private struct InlineDiagnosticCard: View {
    let issue: LintIssue
    let theme: EditorTheme
    let isGerman: Bool
    let onSelect: () -> Void
    let onQuickFix: () -> Void
    let onAIFix: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onSelect) {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: issue.severity.iconName)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(
                            isGerman
                                ? "Zeile \(issue.line)" : "Line \(issue.line)"
                        )
                        .font(.caption2.weight(.semibold))
                        Text(issue.message)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Menu {
                Button(action: onQuickFix) {
                    Label(
                        isGerman ? "Schnellkorrektur" : "Quick Fix",
                        systemImage: "bolt.fill"
                    )
                }
                Button(action: onAIFix) {
                    Label(
                        isGerman ? "Mit KI reparieren" : "Repair with AI",
                        systemImage: "apple.intelligence"
                    )
                }
            } label: {
                Image(systemName: "wrench.adjustable.fill")
            }
            .accessibilityLabel(isGerman ? "Fehler beheben" : "Fix issue")
        }
        .font(.caption)
        .foregroundStyle(issue.severity.color(in: theme))
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            theme.controlBackground,
            in: RoundedRectangle(cornerRadius: 10)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .stroke(issue.severity.color(in: theme).opacity(0.4))
        }
    }
}

enum EditorWorkspacePanel: String, CaseIterable, Identifiable {
    case editor
    case console

    var id: String { rawValue }

    func title(isGerman: Bool) -> String {
        switch self {
        case .editor: isGerman ? "Editor" : "Editor"
        case .console: isGerman ? "Konsole" : "Console"
        }
    }

    var systemImage: String {
        switch self {
        case .editor: "chevron.left.forwardslash.chevron.right"
        case .console: "terminal"
        }
    }
}

struct EditorLayoutCustomizationView: View {
    @AppStorage("khyra.autoComplete") private var automatic = true
    @AppStorage("khyra.extraKeys") private var extraKeys = ""
    @Binding var panels: [EditorWorkspacePanel]
    @Binding var showsSuggestions: Bool
    @Binding var showsDiagnostics: Bool
    let isGerman: Bool

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Toggle(
                    isGerman
                        ? "Automatische KI-Vorschläge"
                        : "Automatic AI Suggestions",
                    isOn: $automatic
                )
                Section(isGerman ? "Codezeichen" : "Code Keys") {
                    TextField(
                        isGerman
                            ? "Durch Leerzeichen trennen"
                            : "Separate with spaces",
                        text: $extraKeys
                    )
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    Button(
                        isGerman
                            ? "Automatisch je Sprache" : "Automatic by Language"
                    ) { extraKeys = "" }
                }
                Section(isGerman ? "Andocken & Reihenfolge" : "Docking & Order")
                {
                    ForEach(panels) { panel in
                        HStack {
                            Label(
                                panel.title(isGerman: isGerman),
                                systemImage: panel.systemImage
                            )
                        }
                    }
                    .onMove { source, destination in
                        panels.move(fromOffsets: source, toOffset: destination)
                    }
                }

                Section(isGerman ? "Editor-Bereiche" : "Editor Areas") {
                    Toggle(
                        isGerman ? "Vorschläge" : "Suggestions",
                        isOn: $showsSuggestions
                    )
                    Toggle(
                        isGerman ? "Inline-Fehler" : "Inline diagnostics",
                        isOn: $showsDiagnostics
                    )
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle(isGerman ? "Layout bearbeiten" : "Edit Layout")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(isGerman ? "Fertig" : "Done") { dismiss() }
                }
            }
        }
    }

}

struct EditorDiagnostics: ViewModifier {
    let model: EditorModel
    @Binding var issues: [LintIssue]
    @Binding var selected: LintIssue?

    private struct Input: Equatable {
        let file: UUID?
        let source: String
        let language: String
        let german: Bool
    }

    func body(content: Content) -> some View {
        let input = Input(
            file: model.selectedProjectItemID,
            source: model.activeCodeText,
            language: model.selectedLanguage.id,
            german: model.resolvedAppLanguageCode == "de"
        )
        return
            content
            .task(id: input) {
                do { try await Task.sleep(for: .milliseconds(220)) } catch {
                    return
                }
                let result = await Task.detached(priority: .utility) {
                    CodeLinter.lint(
                        input.source,
                        id: input.language,
                        german: input.german
                    )
                }.value
                guard !Task.isCancelled else { return }
                issues = result
            }
            .onChange(of: input.file) {
                issues = []
                selected = nil
            }
            .sheet(item: $selected) { issue in
                NavigationStack {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            Text(issue.message).font(.headline)
                            if let fixed = CodeLinter.applyingQuickFix(
                                issue,
                                to: input.source,
                                language: model.selectedLanguage
                            ) {
                                let old = line(input.source, issue.line)
                                let new = line(fixed, issue.line)
                                Text(verbatim: "− " + old).foregroundStyle(.red)
                                Text(verbatim: "+ " + new).foregroundStyle(
                                    .green
                                )
                                Button(
                                    input.german
                                        ? "Korrektur übernehmen" : "Apply Fix"
                                ) {
                                    if model.activeCodeText == input.source,
                                        model.issues.contains(issue)
                                    {
                                        _ = model.applyQuickFix(for: issue)
                                    }
                                    selected = nil
                                }
                                .buttonStyle(.borderedProminent)
                            }
                        }
                        .font(.system(.callout, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                    }
                    .navigationTitle(
                        input.german
                            ? "Zeile \(issue.line) · Schnellkorrektur"
                            : "Line \(issue.line) · Quick Fix"
                    )
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        Button(model.appStrings.cancel) { selected = nil }
                    }
                }
                .presentationDetents([.medium, .large])
            }
    }

    private func line(_ text: String, _ number: Int) -> String {
        let parts = text.split(
            omittingEmptySubsequences: false,
            whereSeparator: \.isNewline
        )
        return parts.indices.contains(number - 1)
            ? String(parts[number - 1]) : ""
    }
}
