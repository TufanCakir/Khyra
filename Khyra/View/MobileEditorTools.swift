//
//  SessionSaving.swift
//  Khyra
//
//  Created by Tufan Cakir on 20.12.26.
//

import SwiftUI

struct SessionSaving: ViewModifier {
    let model: EditorModel
    let playground: Bool
    @Environment(\.scenePhase) private var phase
    @State private var pending: Task<Void, Never>?

    func body(content: Content) -> some View {
        var snapshot = model.projectSnapshot
        snapshot.savedAt = .distantPast
        return
            content
            .onChange(of: snapshot) { previous, current in
                guard model.hasActiveProject else {
                    pending?.cancel()
                    pending = nil
                    return
                }
                if playground {
                    guard previous.id == current.id else { return }
                    // Merely opening a template or moving the cursor must not displace a draft.
                    if previous.documents == current.documents
                        && previous.projectItems == current.projectItems
                        && pending == nil
                        && ProjectStore.draft?.id != current.id
                    {
                        return
                    }
                }
                pending?.cancel()
                pending = Task { @MainActor in
                    do { try await Task.sleep(for: .milliseconds(800)) } catch {
                        return
                    }
                    flush()
                }
            }
            .onChange(of: phase) { _, value in
                if value != .active { flush() }
            }
            .onDisappear { flush() }
    }

    private func flush() {
        guard pending != nil else { return }
        pending?.cancel()
        pending = nil
        model.saveSession(playground: playground)
    }
}

#if canImport(FoundationModels)
    import FoundationModels
#endif

@Observable
@MainActor
final class MobileCompletion {
    private var request: Task<Void, Never>?
    private var source = ""
    private var offset = 0
    private var file: UUID?
    private var language = ""
    var suggestion = ""
    var message = ""
    var running = false

    func clear() {
        request?.cancel()
        request = nil
        running = false
        suggestion = ""
        message = ""
        source = ""
    }

    func generate(_ model: EditorModel, automatic: Bool = false) {
        clear()
        let german = model.resolvedAppLanguageCode == "de"
        if !automatic {
            message =
                german
                ? "Apple Intelligence nicht verfügbar"
                : "Apple Intelligence unavailable"
        }
        #if canImport(FoundationModels)
            guard #available(iOS 26, *),
                case .available = SystemLanguageModel.default.availability,
                model.editorSelectionLength == 0
            else { return }
            source = model.activeCodeText
            file = model.selectedProjectItemID
            language = model.selectedLanguage.id
            offset = model.cursorLocation
            guard
                let range = Range(
                    NSRange(location: offset, length: 0),
                    in: source
                )
            else { return }
            let prompt = """
                Language: \(language)
                Before cursor: \(source[..<range.lowerBound].suffix(2200))
                After cursor: \(source[range.upperBound...].prefix(900))
                """
            running = !automatic
            message = ""
            request = Task {
                do {
                    let session = LanguageModelSession(
                        instructions:
                            "Complete code at the cursor. Return only the missing fragment, at most three lines. Preserve indentation. Never repeat surrounding code or add Markdown."
                    )
                    let response = try await session.respond(
                        to: prompt,
                        options: GenerationOptions(maximumResponseTokens: 140)
                    )
                    try Task.checkCancellation()
                    let fragment = MobileEditing.filteredCompletion(
                        response.content,
                        before: String(
                            source[..<range.lowerBound].suffix(1200)
                        ),
                        after: String(source[range.upperBound...]),
                        language: language
                    )
                    guard !fragment.contains("```"),
                        !fragment.trimmingCharacters(
                            in: .whitespacesAndNewlines
                        ).isEmpty
                    else {
                        running = false
                        if !automatic {
                            message =
                                german
                                ? "Keine passende Ergänzung."
                                : "No matching completion."
                        }
                        return
                    }
                    suggestion = fragment
                } catch {
                    guard !Task.isCancelled else { return }
                    if !automatic {
                        message = model.appStrings.aiGenerationFailed
                    }
                }
                running = false
            }
        #endif
    }

    func accept(_ model: EditorModel) -> Bool {
        guard !suggestion.isEmpty else { return false }
        defer { clear() }
        guard model.activeCodeText == source, model.cursorLocation == offset,
            model.selectedProjectItemID == file,
            model.selectedLanguage.id == language,
            model.editorSelectionLength == 0
        else { return false }
        model.replaceSelectedCode(with: suggestion, versionTitle: "Khyra AI")
        model.cursorLocation = offset + suggestion.utf16.count
        model.editorSelectionLength = 0
        return true
    }
}

@MainActor
final class MobileEditBridge {
    weak var coordinator: CodeEditorTextView.Coordinator?
}

struct MobileKeyRow: View {

    let model: EditorModel
    let completion: MobileCompletion
    let bridge: MobileEditBridge
    @State private var lastStep = 0
    @AppStorage("khyra.autoComplete") private var automatic = true
    @State private var pending: Task<Void, Never>?
    @AppStorage("khyra.extraKeys") private var extraKeys = ""
    private var german: Bool { model.resolvedAppLanguageCode == "de" }

    private var keys: [String] {
        let defaults: String
        switch model.selectedLanguage.id {
        case "html": defaults = "< > </ /> = \" ' &"
        case "python": defaults = ": ( [ { # = . _"
        case "css": defaults = "{ : ; . # % ( -"
        case "swift": defaults = "{ ( [ : . = -> ? !"
        case "sql": defaults = "( , ; ' * ="
        default: defaults = "{ ( [ ; : . = \""
        }
        if !extraKeys.isEmpty {
            return extraKeys.split(separator: " ").prefix(24).map(String.init)
        }
        let source = model.activeCodeText as NSString
        let end = min(max(0, model.cursorLocation), source.length)
        let prefix = source.substring(
            with: NSRange(location: max(0, end - 120), length: min(120, end))
        )
        let line =
            prefix.split(separator: "\n", omittingEmptySubsequences: false).last
            ?? ""
        let first: [String]
        switch model.selectedLanguage.id {
        case "html"
        where line.lastIndex(of: "<").map({ !line[$0...].contains(">") })
            == true:
            first = ["=", "\"", ">", "/>"]
        case "swift" where line.contains("func "):
            first = line.contains(")") ? ["->", "{"] : ["(", ":", ",", ")"]
        case "swift" where line.hasSuffix(")"): first = [".", "{", "?"]
        case "css" where line.contains(":"): first = [";", "%", "#"]
        case "python" where line.hasPrefix("def "): first = ["(", ")", ":"]
        default: first = []
        }
        return first
            + defaults.split(separator: " ").map(String.init).filter {
                !first.contains($0)
            }
    }

    var body: some View {
        HStack(spacing: 5) {
            if completion.running || !completion.message.isEmpty
                || !completion.suggestion.isEmpty
            {
                if completion.running { ProgressView() }
                if !completion.message.isEmpty {
                    Text(completion.message).font(.caption)
                }
                if !completion.suggestion.isEmpty {
                    Button {
                        _ = completion.accept(model)
                    } label: {
                        Text(verbatim: completion.suggestion).font(
                            .system(.caption, design: .monospaced)
                        )
                        .foregroundStyle(.secondary).lineLimit(3)
                        .simultaneousGesture(
                            DragGesture(minimumDistance: 28).onEnded { value in
                                if value.translation.width > 40
                                    && abs(value.translation.height) < 24
                                {
                                    _ = completion.accept(model)
                                }
                            }
                        )
                    }
                    Button("Tab") { _ = completion.accept(model) }
                }
                Spacer()
                Button(german ? "Verwerfen" : "Dismiss") { completion.clear() }
            } else {
                Button {
                    pending?.cancel()
                    completion.generate(model)
                } label: {
                    Image(systemName: "sparkles").frame(width: 38, height: 38)
                }
                .accessibilityLabel(
                    german ? "KI-Vervollständigung" : "AI Completion"
                )
                .disabled(model.editorSelectionLength > 0)
                Button {
                    selectLine()
                } label: {
                    Text(verbatim: String(currentLine)).font(
                        .caption.monospacedDigit()
                    )
                    .frame(minWidth: 32, minHeight: 38)
                }
                .accessibilityLabel(german ? "Zeile auswählen" : "Select Line")
                .simultaneousGesture(
                    DragGesture(minimumDistance: 8).onChanged { gesture in
                        let step = Int(gesture.translation.width / 10)
                        let delta = step - lastStep
                        guard delta != 0 else { return }
                        lastStep = step
                        let text = model.activeCodeText
                        guard
                            let range = Range(
                                NSRange(
                                    location: model.cursorLocation,
                                    length: 0
                                ),
                                in: text
                            )
                        else { return }
                        let limit = delta > 0 ? text.endIndex : text.startIndex
                        let index =
                            text.index(
                                range.lowerBound,
                                offsetBy: delta,
                                limitedBy: limit
                            ) ?? limit
                        model.editorSelectionLength = 0
                        model.cursorLocation = index.utf16Offset(in: text)
                    }.onEnded { _ in lastStep = 0 }
                )
                .contextMenu {
                    Button(german ? "Zeile kopieren" : "Copy Line") {
                        selectLine()
                        UIPasteboard.general.string = model.selectedCode
                    }
                    Button(german ? "Zeile duplizieren" : "Duplicate Line") {
                        selectLine()
                        let line = model.selectedCode
                        model.replaceSelectedCode(
                            with: line + "\n" + line,
                            versionTitle: "Duplicate"
                        )
                    }
                }
                ScrollView(.horizontal) {
                    HStack(spacing: 3) {
                        ForEach(Array(keys.enumerated()), id: \.offset) {
                            _,
                            key in
                            Button {
                                insert(key)
                            } label: {
                                Text(verbatim: key).font(
                                    .system(.body, design: .monospaced)
                                )
                                .frame(minWidth: 39, minHeight: 38)
                                .background(
                                    .secondary.opacity(0.1),
                                    in: RoundedRectangle(cornerRadius: 7)
                                )
                            }
                        }
                        Button {
                            moveLine(-1)
                        } label: {
                            Image(systemName: "arrow.up").frame(
                                width: 40,
                                height: 38
                            )
                        }
                        .accessibilityLabel(
                            german ? "Zeile nach oben" : "Previous Line"
                        )
                        Button {
                            moveLine(1)
                        } label: {
                            Image(systemName: "arrow.down").frame(
                                width: 40,
                                height: 38
                            )
                        }
                        .accessibilityLabel(
                            german ? "Zeile nach unten" : "Next Line"
                        )
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
        .padding(.horizontal, 6)
        .onChange(of: model.activeCodeText) { previous, current in
            pending?.cancel()
            completion.clear()
            guard automatic, current.utf16.count > previous.utf16.count,
                model.editorSelectionLength == 0, model.cursorLocation > 0
            else { return }
            let cursor = model.cursorLocation
            let file = model.selectedProjectItemID
            pending = Task { @MainActor in
                do { try await Task.sleep(for: .milliseconds(750)) } catch {
                    return
                }
                guard automatic, file == model.selectedProjectItemID,
                    cursor == model.cursorLocation,
                    model.activeCodeText == current,
                    model.editorSelectionLength == 0,
                    !completion.running, completion.suggestion.isEmpty,
                    !model.hasExactExtensionShortcut
                else { return }
                completion.generate(model, automatic: true)
            }
        }
        .onChange(of: automatic) {
            pending?.cancel()
            completion.clear()
        }
        .onChange(of: model.cursorLocation) { completion.clear() }
        .onChange(of: model.editorSelectionLength) { completion.clear() }
        .onChange(of: model.selectedProjectItemID) { completion.clear() }
        .onDisappear {
            pending?.cancel()
            completion.clear()
        }
    }

    private func moveLine(_ direction: Int) {
        let source = model.activeCodeText as NSString
        let offset = min(model.cursorLocation, source.length)
        let line = source.lineRange(for: NSRange(location: offset, length: 0))
        let target = direction < 0 ? line.location - 1 : NSMaxRange(line)
        guard target >= 0, target <= source.length, target != line.location
        else { return }
        var start = 0
        var end = 0
        source.getLineStart(
            &start,
            end: nil,
            contentsEnd: &end,
            for: NSRange(location: target, length: 0)
        )
        let proposed = min(start + offset - line.location, end)
        model.cursorLocation =
            proposed < end
            ? source.rangeOfComposedCharacterSequence(at: proposed).location
            : end
        model.editorSelectionLength = 0
        model.editorNavigationID &+= 1
    }

    private var currentLine: Int {
        let source = model.activeCodeText as NSString
        return source.substring(to: min(model.cursorLocation, source.length))
            .reduce(1) { $1.isNewline ? $0 + 1 : $0 }
    }

    private func selectLine() {
        let source = model.activeCodeText as NSString
        var start = 0
        var end = 0
        source.getLineStart(
            &start,
            end: nil,
            contentsEnd: &end,
            for: NSRange(
                location: min(model.cursorLocation, source.length),
                length: 0
            )
        )
        model.cursorLocation = start
        model.editorSelectionLength = end - start
    }

    private func insert(_ key: String) {
        let closing: String?
        switch key {
        case "(": closing = ")"
        case "[": closing = "]"
        case "{": closing = "}"
        case "\"", "'": closing = key
        default: closing = nil
        }
        let range = NSRange(
            location: model.cursorLocation,
            length: model.editorSelectionLength
        )
        guard let selection = Range(range, in: model.activeCodeText) else {
            return
        }
        let replacement =
            key + (closing == nil ? "" : model.selectedCode) + (closing ?? "")
        if let coordinator = bridge.coordinator {
            coordinator.insertKey(
                replacement,
                selection: NSRange(
                    location: range.location + key.utf16.count,
                    length: closing == nil ? 0 : range.length
                )
            )
            return
        }
        var text = model.activeCodeText
        text.replaceSubrange(selection, with: replacement)
        model.activeCodeText = text
        model.cursorLocation = range.location + key.utf16.count
        model.editorSelectionLength = closing == nil ? 0 : range.length
    }
}

enum MobileCommand: CaseIterable {
    case search, line, format, preview, live, console, ai, fix, layout

    func title(_ german: Bool) -> String {
        switch self {
        case .search: german ? "Suchen und ersetzen" : "Find and Replace"
        case .line: german ? "Gehe zu Zeile" : "Go to Line"
        case .format: german ? "Code formatieren" : "Format Code"
        case .preview: german ? "Vorschau" : "Preview"
        case .live: german ? "Live-Vorschau umschalten" : "Toggle Live Preview"
        case .console: german ? "Konsole und Fehler" : "Console and Issues"
        case .ai: german ? "KI für Auswahl" : "AI for Selection"
        case .fix: german ? "Ersten Fehler beheben" : "Fix First Issue"
        case .layout: german ? "Layout und Codezeichen" : "Layout and Code Keys"
        }
    }
}

struct CommandPalette: View {
    let model: EditorModel
    let choose: (MobileCommand) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var filename = ""
    private var german: Bool { model.resolvedAppLanguageCode == "de" }

    private func matches(_ text: String) -> Bool {
        search.isEmpty || text.localizedCaseInsensitiveContains(search)
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(
                    MobileCommand.allCases.filter { matches($0.title(german)) },
                    id: \.self
                ) { command in
                    Button(command.title(german)) {
                        choose(command)
                        dismiss()
                    }
                    .disabled(command == .live && !model.supportsWebPreview)
                    .disabled(
                        (command == .ai && model.selectedCode.isEmpty)
                            || (command == .fix && model.issues.isEmpty)
                    )
                }

                Section(german ? "Dateien" : "Files") {
                    ForEach(
                        model.projectItems.filter {
                            $0.kind == .file && matches($0.name)
                        }
                    ) { item in
                        Button(item.name) {
                            model.selectProjectItem(item)
                            dismiss()
                        }
                    }
                    HStack {
                        TextField(
                            german ? "Neue Datei" : "New File",
                            text: $filename
                        )
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        Button(german ? "Anlegen" : "Create") {
                            model.addFile(
                                language: model.selectedLanguage,
                                name: filename
                            )
                            dismiss()
                        }
                        .disabled(
                            filename.trimmingCharacters(
                                in: .whitespacesAndNewlines
                            ).isEmpty
                        )
                    }
                }

                Section(german ? "Symbole" : "Symbols") {
                    ForEach(symbols, id: \.offset) { symbol in
                        Button {
                            model.cursorLocation = symbol.offset
                            model.editorSelectionLength = 0
                            model.editorNavigationID &+= 1
                            dismiss()
                        } label: {
                            Text(verbatim: symbol.name).lineLimit(1)
                        }
                    }
                }
            }
            .searchable(text: $search)
            .navigationTitle(german ? "Befehle" : "Commands")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button(model.appStrings.cancel) { dismiss() }
            }
        }
    }

    private var symbols: [(offset: Int, name: String)] {
        var offset = 0
        var results: [(Int, String)] = []
        let pattern =
            #"\b(func|function|class|struct|enum|def|interface|protocol|actor|fn)\s+\w+"#
        for line in model.activeCodeText.split(
            separator: "\n",
            omittingEmptySubsequences: false
        ) {
            let name = line.trimmingCharacters(in: .whitespaces)
            if matches(name),
                name.range(of: pattern, options: .regularExpression) != nil
            {
                results.append((offset, name))
            }
            offset += line.utf16.count + 1
        }
        return results
    }
}

struct LiveWebPanel: View {
    let model: EditorModel
    @Binding var shown: Bool
    @State private var html = ""
    @State private var logs: [String] = []
    @State private var showLogs = false

    var body: some View {
        let source = model.documents
        VStack(spacing: 0) {
            HStack {
                Text(
                    model.resolvedAppLanguageCode == "de"
                        ? "Live-Vorschau" : "Live Preview"
                ).font(.caption.bold())
                Spacer()
                Button("JS (\(logs.count))") { showLogs.toggle() }
                Button {
                    shown = false
                } label: {
                    Image(systemName: "xmark.circle")
                }
                .accessibilityLabel(model.appStrings.cancel)
            }
            .padding(.horizontal)
            .frame(height: 32)
            ZStack {
                HTMLPreviewWebView(
                    html: html,
                    onLog: { line in
                        logs = Array((logs + [line]).suffix(60))
                    }
                )
                if showLogs {
                    ScrollView {
                        Text(verbatim: logs.joined(separator: "\n"))
                            .font(.system(.caption, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                    .background(model.selectedTheme.background)
                }
            }
            .frame(height: 150)
        }
        .task(id: source) {
            do { try await Task.sleep(for: .milliseconds(500)) } catch {
                return
            }
            logs = []
            html = model.webPreviewHTML()
        }
    }
}

enum MobileEditing {
    static func filteredCompletion(
        _ fragment: String,
        before: String,
        after: String,
        language: String
    ) -> String {
        var result = fragment
        let suffix = after.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmed = result.trimmingCharacters(in: .whitespacesAndNewlines)
        if suffix.hasPrefix(trimmed) { return "" }
        if language == "html" {
            // Remove duplicate outer closers while retaining the useful part of a suggestion.
            while let closing = result.range(
                of: #"(?i)</(?:html|body|head)>\s*$"#,
                options: .regularExpression
            ) {
                let tag = result[closing].trimmingCharacters(
                    in: .whitespacesAndNewlines
                )
                guard
                    suffix.localizedCaseInsensitiveContains(tag)
                        || before.localizedCaseInsensitiveContains(tag)
                else { break }
                result.removeSubrange(closing)
            }
        }
        if !suffix.isEmpty {
            let tail = result.trimmingCharacters(in: .newlines)
            guard !tail.isEmpty else { return "" }
            for count in (1...max(1, min(160, tail.count, suffix.count)))
                .reversed()
            {
                let overlap = tail.suffix(count)
                guard count >= 3 || ")]};".contains(overlap) else { continue }
                if suffix.hasPrefix(overlap) {
                    return String(tail.dropLast(count))
                }
            }
        }
        return result
    }

    static func block(in text: String, at caret: Int) -> NSRange? {
        let source = text as NSString
        let pairs = Array("()[]{}".utf16)
        for start in [caret, caret - 1]
        where start >= 0 && start < source.length {
            guard let index = pairs.firstIndex(of: source.character(at: start))
            else { continue }
            let direction = index.isMultiple(of: 2) ? 1 : -1
            var depth = 1
            var cursor = start + direction
            while cursor >= 0 && cursor < source.length {
                let unit = source.character(at: cursor)
                if unit == pairs[index] { depth += 1 }
                if unit == pairs[index + direction] { depth -= 1 }
                if depth == 0 {
                    return NSRange(
                        location: min(start, cursor),
                        length: abs(start - cursor) + 1
                    )
                }
                cursor += direction
            }
        }
        return nil
    }
}
