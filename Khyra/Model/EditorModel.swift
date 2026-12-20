//
//  EditorModel.swift
//  Khyra
//
//  Created by Tufan Cakir on 31.07.26.
//

import Observation
import SwiftUI

@MainActor
@Observable
final class EditorModel {
    private static let selectedThemeKey = "khyra.selectedThemeID"
    private static let appLanguageKey = "khyra.appLanguageCode"

    var languageStore = LanguageStore.load()
    var selectedLanguageID = "html"
    var selectedThemeID = EditorTheme.classicDark.id {
        didSet {
            UserDefaults.standard.set(
                selectedThemeID,
                forKey: Self.selectedThemeKey
            )
        }
    }
    var appLanguageCode = "system" {
        didSet {
            UserDefaults.standard.set(
                appLanguageCode,
                forKey: Self.appLanguageKey
            )
        }
    }
    var documents: [String: String] = [:]
    var showConsole = true
    var showNavigator = false
    var cursorLocation = 0
    var editorSelectionLength = 0
    var editorNavigationID = 0
    private var snippetSession: SnippetSession?
    var selectedDiagnostic: LintIssue?
    var projectItems: [ProjectItem] = []
    var selectedProjectItemID: UUID?
    var projectName = "Untitled"
    var projectIdentifier = "untitled"
    var currentProjectID = UUID()
    var hasActiveProject = false
    var snippetLibrary = SnippetLibraryViewModel()
    var codeVersions: [CodeVersion] = []

    var selectedLanguage: CodeLanguage {
        if let activeItem, let languageID = activeItem.languageID {
            return languageStore.languages.first { $0.id == languageID }
                ?? CodeLanguage.htmlFallback
        }
        return languageStore.languages.first { $0.id == selectedLanguageID }
            ?? CodeLanguage.htmlFallback
    }

    var selectedTheme: EditorTheme {
        EditorTheme.all.first { $0.id == selectedThemeID } ?? .classicDark
    }

    private static let germanStrings = AppStrings.load(languageCode: "de")
    private static let englishStrings = AppStrings.load(languageCode: "en")

    var appStrings: AppStrings {
        resolvedAppLanguageCode == "de"
            ? Self.germanStrings : Self.englishStrings
    }

    var resolvedAppLanguageCode: String {
        if appLanguageCode == "system" {
            return Locale.current.language.languageCode?.identifier == "de"
                ? "de" : "en"
        }
        return appLanguageCode == "de" ? "de" : "en"
    }

    var appLocale: Locale {
        appLanguageCode == "system"
            ? .autoupdatingCurrent
            : Locale(identifier: appLanguageCode)
    }

    var activeCodeText: String {
        get {
            documents[activeDocumentKey] ?? selectedLanguage.sampleCode
        }
        set {
            setCode(newValue, for: activeDocumentKey)
        }
    }

    var activeCode: Binding<String> {
        Binding(
            get: { self.activeCodeText },
            set: { self.activeCodeText = $0 }
        )
    }

    var activeItem: ProjectItem? {
        guard let selectedProjectItemID else { return nil }
        return projectItems.first { $0.id == selectedProjectItemID }
    }

    private var activeDocumentKey: String {
        activeItem?.documentKey ?? "scratch-\(selectedLanguageID)"
    }

    var issues: [LintIssue] {
        CodeLinter.lint(
            activeCodeText,
            language: selectedLanguage,
            german: resolvedAppLanguageCode == "de"
        )
    }

    var cleanCodePlan: CleanCodePlan {
        let htmlCode = activeCode.wrappedValue
        guard selectedLanguage.id == "html" else {
            return CleanCodePlan(
                title: "Format Code",
                summary:
                    "This will format the current \(selectedLanguage.name) file.",
                files: [selectedLanguage.fileExtension],
                extractsFiles: false
            )
        }

        var files: [String] = [
            activeItem?.name ?? selectedLanguage.fileExtension
        ]
        let containsCSS = containsElement("style", in: htmlCode)
        let containsJS = containsElement("script", in: htmlCode)

        if containsCSS {
            files.append("style.css")
        }
        if containsJS {
            files.append("app.js")
        }

        let summary =
            containsCSS || containsJS
            ? "Inline CSS/JS will be moved into separate project files."
            : "No inline CSS or JS found. This will format the current HTML file."

        return CleanCodePlan(
            title: containsCSS || containsJS
                ? "Clean Code Refactor" : "Format HTML",
            summary: summary,
            files: files,
            extractsFiles: containsCSS || containsJS
        )
    }

    var lineCount: Int {
        activeCodeText.reduce(into: 1) { count, character in
            if character.isNewline { count += 1 }
        }
    }

    init() {
        appLanguageCode =
            UserDefaults.standard.string(forKey: Self.appLanguageKey)
            ?? "system"
        selectedThemeID =
            UserDefaults.standard.string(forKey: Self.selectedThemeKey)
            ?? EditorTheme.classicDark.id
        seedDocumentsIfNeeded()
        reloadVersions()
    }

    func setLanguage(_ languageCode: String) {
        appLanguageCode =
            ["system", "de", "en"].contains(languageCode)
            ? languageCode : "system"
    }

    func seedDocumentsIfNeeded() {
        if let activeItem {
            if documents[activeItem.documentKey] == nil {
                setCode("", for: activeItem.documentKey)
            }
        } else {
            if documents[activeDocumentKey] == nil {
                setCode("", for: activeDocumentKey)
            }
        }
    }

    func insertBoilerplate() {
        let boilerplate =
            selectedLanguage.boilerplateCode ?? selectedLanguage.sampleCode
        setActiveCode(boilerplate)
        cursorLocation = boilerplate.utf16.count
    }

    func formatActiveDocument() {
        let formatted = CodeFormatter.format(
            activeCode.wrappedValue,
            language: selectedLanguage,
            indent: ExtensionLibrary.shared.indent,
            formatJSON: ExtensionLibrary.shared.installed.contains(
                EditorExtension.json.id
            )
        )
        guard formatted != activeCodeText else { return }
        if selectedLanguage.id == "json" { saveCodeVersion(title: "JSON") }
        editorSelectionLength = 0
        setActiveCode(formatted)
        cursorLocation = min(cursorLocation, formatted.utf16.count)
    }

    func cleanCodeRefactor() {
        guard selectedLanguage.id == "html" else {
            formatActiveDocument()
            return
        }

        var html = activeCode.wrappedValue
        let extractedCSS = extractContent(tag: "style", from: &html)
        let extractedJS = extractContent(tag: "script", from: &html)

        if !extractedCSS.isEmpty {
            let cssItem = fileForLanguage("css", fallbackName: "style.css")
            let currentCSS = documents[cssItem.documentKey] ?? ""
            setCode(
                merged(existing: currentCSS, extracted: extractedCSS),
                for: cssItem.documentKey
            )
            html = insertLinkIfNeeded(in: html)
        }

        if !extractedJS.isEmpty {
            let jsItem = fileForLanguage("javascript", fallbackName: "app.js")
            let currentJS = documents[jsItem.documentKey] ?? ""
            setCode(
                merged(existing: currentJS, extracted: extractedJS),
                for: jsItem.documentKey
            )
            html = insertScriptIfNeeded(in: html)
        }

        setActiveCode(CodeFormatter.format(html, language: selectedLanguage))
        selectedLanguageID = "html"
        cursorLocation = documents[activeDocumentKey]?.utf16.count ?? 0
    }

    func createProject(template: ProjectTemplate) {
        currentProjectID = UUID()
        projectName = template.title
        projectIdentifier = normalizedProjectIdentifier(template.title)
        hasActiveProject = true
        documents = [:]
        projectItems = []
        selectedProjectItemID = nil
        selectedLanguageID = "html"
        cursorLocation = 0

        for file in template.files {
            guard
                let language = languageStore.languages.first(where: {
                    $0.id == file.languageID
                })
            else { continue }
            addFile(language: language, name: file.name)
            if let activeItem {
                setCode(file.code, for: activeItem.documentKey)
            }
        }

        selectedProjectItemID = projectItems.first?.id
        if let activeItem, let languageID = activeItem.languageID {
            selectedLanguageID = languageID
        }
        reloadVersions()
    }

    func createProject(
        template: ProjectTemplate,
        name: String,
        identifier: String,
        languageID: String,
        frameworkID: String?,
        includeReadme: Bool
    ) {
        createProject(template: template)
        projectName = normalizedFileName(name, fallback: template.title)
        projectIdentifier = normalizedProjectIdentifier(identifier)

        guard
            let language = languageStore.languages.first(where: {
                $0.id == languageID
            })
        else {
            return
        }

        selectedLanguageID = language.id
        if let item = projectItems.first(where: { $0.languageID == language.id }
        ) {
            selectedProjectItemID = item.id
        } else {
            addFile(language: language, name: language.fileExtension)
        }

        if let frameworkID,
            let framework = language.frameworks.first(where: {
                $0.id == frameworkID
            }),
            let activeItem
        {
            setCode(framework.boilerplateCode, for: activeItem.documentKey)
        }

        if includeReadme {
            addReadmeIfNeeded()
        }
    }

    var projectSnapshot: SavedProject {
        var project = SavedProject(
            id: currentProjectID,
            projectIdentifier: projectIdentifier,
            projectName: projectName,
            selectedLanguageID: selectedLanguageID,
            selectedProjectItemID: selectedProjectItemID,
            documents: documents,
            projectItems: projectItems,
            savedAt: Date()
        )
        project.cursorLocation = cursorLocation
        return project
    }

    func saveProject() {
        ProjectStore.save(projectSnapshot)
    }

    func saveSession(playground: Bool) {
        guard hasActiveProject else { return }
        if playground {
            if let data = try? JSONEncoder().encode(projectSnapshot) {
                UserDefaults.standard.set(data, forKey: ProjectStore.draftKey)
            }
        } else {
            saveProject()
            UserDefaults.standard.set(
                currentProjectID.uuidString,
                forKey: ProjectStore.lastKey
            )
        }
    }

    func loadProject(_ project: SavedProject) {
        currentProjectID = project.id
        projectIdentifier = project.projectIdentifier
        projectName = project.projectName
        hasActiveProject = true
        selectedLanguageID = project.selectedLanguageID
        selectedProjectItemID = project.selectedProjectItemID
        documents = project.documents
        projectItems = project.projectItems
        editorSelectionLength = 0
        cursorLocation = min(
            max(0, project.cursorLocation ?? 0),
            activeCodeText.utf16.count
        )
        editorNavigationID &+= 1
        reloadVersions()
    }

    func selectProjectItem(_ item: ProjectItem) {
        guard item.kind == .file, let languageID = item.languageID else {
            return
        }
        selectedProjectItemID = item.id
        selectedLanguageID = languageID
        editorSelectionLength = 0
        seedDocumentsIfNeeded()
        cursorLocation = min(
            cursorLocation,
            activeCode.wrappedValue.utf16.count
        )
        reloadVersions()
    }

    func selectLanguage(_ languageID: String) {
        guard
            let language = languageStore.languages.first(where: {
                $0.id == languageID
            })
        else {
            return
        }

        if hasActiveProject {
            if let item = projectItems.first(where: {
                $0.kind == .file && $0.languageID == languageID
            }) {
                selectProjectItem(item)
                return
            }

            addFile(language: language, name: language.fileExtension)
            let starterCode = language.boilerplateCode ?? language.sampleCode
            setActiveCode(starterCode)
        } else {
            selectedProjectItemID = nil
            selectedLanguageID = languageID
            seedDocumentsIfNeeded()
        }

        cursorLocation = min(
            cursorLocation,
            activeCodeText.utf16.count
        )
        reloadVersions()
    }

    func addFile(language: CodeLanguage, name: String) {
        let fileName = normalizedFileName(
            name,
            fallback: language.fileExtension
        )
        let item = ProjectItem(
            name: fileName,
            kind: .file,
            languageID: language.id,
            children: []
        )
        projectItems.append(item)
        selectedProjectItemID = item.id
        selectedLanguageID = language.id
        setCode("", for: item.documentKey)
        editorSelectionLength = 0
        cursorLocation = 0
        reloadVersions()
    }

    func addFolder() {
        let count = projectItems.filter { $0.kind == .folder }.count + 1
        projectItems.append(
            ProjectItem(
                name: "Folder \(count)",
                kind: .folder,
                languageID: nil,
                children: []
            )
        )
    }

    func renameProjectItem(_ item: ProjectItem, to newName: String) {
        let trimmedName = newName.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        guard !trimmedName.isEmpty,
            let index = projectItems.firstIndex(where: { $0.id == item.id })
        else { return }
        projectItems[index].name = trimmedName
    }

    func deleteProjectItem(_ item: ProjectItem) {
        projectItems.removeAll { $0.id == item.id }
        removeCode(for: item.documentKey)
        if selectedProjectItemID == item.id {
            selectedProjectItemID =
                projectItems.first(where: { $0.kind == .file })?.id
            if let activeItem, let languageID = activeItem.languageID {
                selectedLanguageID = languageID
            }
        }
        reloadVersions()
    }

    func saveCodeVersion(title: String? = nil) {
        let currentCode = activeCode.wrappedValue
        let trimmedCode = currentCode.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        guard !trimmedCode.isEmpty else { return }
        let trimmedTitle =
            title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        let version = CodeVersion(
            title: trimmedTitle.isEmpty ? defaultVersionTitle() : trimmedTitle,
            languageID: selectedLanguage.id,
            documentKey: activeDocumentKey,
            code: currentCode,
            lineCount: lineCount,
            issueCount: issues.count
        )
        VersionStore.save(
            version,
            projectID: currentProjectID,
            documentKey: activeDocumentKey
        )
        reloadVersions()
    }

    func deleteCodeVersion(_ version: CodeVersion) {
        VersionStore.delete(
            version,
            projectID: currentProjectID,
            documentKey: activeDocumentKey
        )
        reloadVersions()
    }

    func restoreCodeVersion(_ version: CodeVersion) {
        setCode(version.code, for: activeDocumentKey)
        selectedLanguageID = version.languageID
        cursorLocation = min(
            version.code.utf16.count,
            activeCode.wrappedValue.utf16.count
        )
    }

    func language(for languageID: String) -> CodeLanguage {
        languageStore.languages.first { $0.id == languageID }
            ?? selectedLanguage
    }

    func jumpToIssue(_ issue: LintIssue) {
        let source = activeCode.wrappedValue as NSString
        let lineStart = utf16OffsetForLine(
            issue.line,
            in: activeCode.wrappedValue
        )
        let lineRange = source.lineRange(
            for: NSRange(location: min(lineStart, source.length), length: 0)
        )
        cursorLocation = min(
            lineRange.location + max(issue.column - 1, 0),
            NSMaxRange(lineRange)
        )
        editorSelectionLength = 0
        editorNavigationID &+= 1
    }

    func selectLine(for issue: LintIssue) {
        let source = activeCode.wrappedValue as NSString
        let lineStart = utf16OffsetForLine(
            issue.line,
            in: activeCode.wrappedValue
        )
        let lineRange = source.lineRange(
            for: NSRange(location: min(lineStart, source.length), length: 0)
        )
        cursorLocation = lineRange.location
        editorSelectionLength =
            lineRange.length
            - (source.substring(with: lineRange).hasSuffix("\n") ? 1 : 0)
        selectedDiagnostic = issue
        editorNavigationID &+= 1
    }

    var selectedCode: String {
        let source = activeCode.wrappedValue as NSString
        let range = NSRange(
            location: cursorLocation,
            length: editorSelectionLength
        )
        guard range.location >= 0, NSMaxRange(range) <= source.length else {
            return ""
        }
        return source.substring(with: range)
    }

    func replaceSelectedCode(with replacement: String, versionTitle: String) {
        let source = activeCode.wrappedValue as NSString
        let range = NSRange(
            location: cursorLocation,
            length: editorSelectionLength
        )
        guard range.location >= 0, NSMaxRange(range) <= source.length else {
            return
        }

        saveCodeVersion(title: versionTitle)
        let updated = source.replacingCharacters(in: range, with: replacement)
        setActiveCode(updated)
        cursorLocation = range.location
        editorSelectionLength = replacement.utf16.count
    }

    @discardableResult
    func applyQuickFix(for issue: LintIssue) -> Bool {
        guard
            let fixedCode = CodeLinter.applyingQuickFix(
                issue,
                to: activeCode.wrappedValue,
                language: selectedLanguage
            )
        else { return false }

        saveCodeVersion(title: "Vor Quick Fix · Zeile \(issue.line)")
        setActiveCode(fixedCode)
        jumpToIssue(issue)
        return true
    }

    func exportText(for item: ProjectItem) -> String {
        documents[item.documentKey] ?? ""
    }

    func exportURL(for item: ProjectItem) -> URL? {
        guard item.kind == .file else { return nil }
        let sanitizedName = exportFileName(for: item)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(
            sanitizedName
        )
        do {
            try exportText(for: item).write(
                to: url,
                atomically: true,
                encoding: .utf8
            )
            return url
        } catch {
            return nil
        }
    }

    func prepareExportURLs() -> ProjectExportURLs? {
        guard let projectURL = exportProjectURL() else { return nil }
        let activeFileURL = activeItem.flatMap(exportURL(for:))
        return ProjectExportURLs(
            activeFileURL: activeFileURL,
            projectURL: projectURL
        )
    }

    private func exportProjectURL() -> URL? {
        let fileManager = FileManager.default
        let exportContainer = fileManager.temporaryDirectory
            .appendingPathComponent("Khyra Exports", isDirectory: true)
            .appendingPathComponent(
                currentProjectID.uuidString,
                isDirectory: true
            )
        let projectURL = exportContainer.appendingPathComponent(
            sanitizedExportName(projectName, fallback: "Khyra Project"),
            isDirectory: true
        )

        do {
            if fileManager.fileExists(atPath: exportContainer.path) {
                try fileManager.removeItem(at: exportContainer)
            }
            try fileManager.createDirectory(
                at: projectURL,
                withIntermediateDirectories: true
            )

            let files = flattenedProjectFiles(projectItems)
            let isSwiftProject =
                !files.isEmpty
                && files.allSatisfy { $0.languageID?.lowercased() == "swift" }
            let sourceRoot: URL
            if isSwiftProject {
                let moduleName = swiftModuleName(from: projectName)
                sourceRoot =
                    projectURL
                    .appendingPathComponent("Sources", isDirectory: true)
                    .appendingPathComponent(moduleName, isDirectory: true)
                try fileManager.createDirectory(
                    at: sourceRoot,
                    withIntermediateDirectories: true
                )
                try swiftPackageManifest(moduleName: moduleName).write(
                    to: projectURL.appendingPathComponent("Package.swift"),
                    atomically: true,
                    encoding: .utf8
                )
            } else {
                sourceRoot = projectURL
            }

            try writeProjectItems(projectItems, to: sourceRoot)
            return projectURL
        } catch {
            return nil
        }
    }

    private func writeProjectItems(_ items: [ProjectItem], to directory: URL)
        throws
    {
        let fileManager = FileManager.default
        for item in items {
            let name =
                item.kind == .file
                ? exportFileName(for: item)
                : sanitizedExportName(item.name, fallback: "Folder")
            let destination = directory.appendingPathComponent(
                name,
                isDirectory: item.kind == .folder
            )
            switch item.kind {
            case .folder:
                try fileManager.createDirectory(
                    at: destination,
                    withIntermediateDirectories: true
                )
                try writeProjectItems(item.children, to: destination)
            case .file:
                try exportText(for: item).write(
                    to: destination,
                    atomically: true,
                    encoding: .utf8
                )
            }
        }
    }

    private func flattenedProjectFiles(_ items: [ProjectItem]) -> [ProjectItem]
    {
        items.flatMap { item in
            item.kind == .file ? [item] : flattenedProjectFiles(item.children)
        }
    }

    func exportFileName(for item: ProjectItem) -> String {
        let baseName = sanitizedExportName(item.name, fallback: "Untitled")
        guard URL(fileURLWithPath: baseName).pathExtension.isEmpty,
            let languageID = item.languageID,
            let fileExtension = fileExtension(for: languageID)
        else {
            return baseName
        }
        return "\(baseName).\(fileExtension)"
    }

    private func fileExtension(for languageID: String) -> String? {
        switch languageID.lowercased() {
        case "swift": "swift"
        case "html": "html"
        case "css": "css"
        case "javascript", "js": "js"
        case "typescript", "ts": "ts"
        case "python", "py": "py"
        case "c": "c"
        case "cpp", "c++": "cpp"
        case "csharp", "c#": "cs"
        case "java": "java"
        case "kotlin": "kt"
        case "rust": "rs"
        case "go": "go"
        case "ruby": "rb"
        case "php": "php"
        case "json": "json"
        case "xml": "xml"
        case "yaml", "yml": "yml"
        case "markdown", "md": "md"
        case "sql": "sql"
        case "shell", "bash", "sh": "sh"
        default: nil
        }
    }

    private func sanitizedExportName(_ name: String, fallback: String) -> String
    {
        let invalidCharacters = CharacterSet(charactersIn: "/:\\?%*|\"<>")
        let components = name.components(separatedBy: invalidCharacters)
        let result = components.joined(separator: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return result.isEmpty || result == "." || result == ".."
            ? fallback : result
    }

    private func swiftModuleName(from name: String) -> String {
        let parts = name.components(separatedBy: .alphanumerics.inverted)
        let joined = parts.filter { !$0.isEmpty }.joined()
        let candidate = joined.isEmpty ? "KhyraProject" : joined
        return candidate.first?.isNumber == true
            ? "Project\(candidate)" : candidate
    }

    private func swiftPackageManifest(moduleName: String) -> String {
        """
        // swift-tools-version: 6.0
        import PackageDescription

        let package = Package(
            name: "\(moduleName)",
            platforms: [.iOS(.v17), .macOS(.v14)],
            products: [
                .library(name: "\(moduleName)", targets: ["\(moduleName)"])
            ],
            targets: [
                .target(name: "\(moduleName)")
            ]
        )
        """
    }

    func suggestions() -> [CodeSuggestion] {
        let prefix = currentPrefix()
        guard !prefix.isEmpty else { return [] }

        let extras = ExtensionLibrary.shared.suggestions(
            language: selectedLanguage.id,
            prefix: prefix
        )
        let contextualSuggestions = contextualSuggestions(for: prefix)

        let snippetSuggestions = selectedLanguage.snippets.map { snippet in
            CodeSuggestion(
                title: snippet.title,
                insertText: snippet.insertText,
                replacementPrefix: prefix,
                kind: .snippet
            )
        }

        let keywordSuggestions = selectedLanguage.keywords.map { keyword in
            CodeSuggestion(
                title: keyword,
                insertText: keyword,
                replacementPrefix: prefix,
                kind: .keyword
            )
        }

        let userSnippetSuggestions = snippetLibrary.snippets(
            for: selectedLanguage.id
        ).map { snippet in
            CodeSuggestion(
                title: snippet.title,
                insertText: snippet.code,
                replacementPrefix: prefix,
                kind: .userSnippet
            )
        }

        return
            (extras + contextualSuggestions + snippetSuggestions
            + userSnippetSuggestions
            + keywordSuggestions)
            .filter { suggestion in
                suggestion.title.localizedCaseInsensitiveContains(prefix)
                    || suggestion.insertText.localizedCaseInsensitiveContains(
                        prefix
                    )
            }
            .prefix(12)
            .map { $0 }
    }

    func applySuggestion(_ suggestion: CodeSuggestion) {
        let source = activeCode.wrappedValue
        let parsedSnippet = ParsedSnippet.parse(suggestion.insertText)
        let insertionStart = max(
            0,
            cursorLocation - suggestion.replacementPrefix.utf16.count
        )
        guard
            let range = prefixRange(
                in: source,
                cursorLocation: cursorLocation,
                prefix: suggestion.replacementPrefix
            )
        else {
            setActiveCode(source + parsedSnippet.text)
            beginSnippetSession(
                parsedSnippet,
                insertionStart: source.utf16.count
            )
            return
        }

        var updated = source
        updated.replaceSubrange(range, with: parsedSnippet.text)
        setActiveCode(updated)
        beginSnippetSession(parsedSnippet, insertionStart: insertionStart)
    }

    @discardableResult
    func advanceSnippetPlaceholder() -> Bool {
        guard var session = snippetSession,
            session.index + 1 < session.tabStops.count
        else {
            snippetSession = nil
            return false
        }

        session.index += 1
        let lengthDelta =
            activeCodeText.utf16.count - session.baseDocumentLength
        let tabStop = session.tabStops[session.index]
        cursorLocation = max(0, tabStop.location + lengthDelta)
        editorSelectionLength = tabStop.length
        editorNavigationID += 1
        snippetSession = session
        return true
    }

    private func beginSnippetSession(
        _ snippet: ParsedSnippet,
        insertionStart: Int
    ) {
        guard let first = snippet.tabStops.first else {
            snippetSession = nil
            cursorLocation = insertionStart + snippet.text.utf16.count
            editorSelectionLength = 0
            editorNavigationID += 1
            return
        }

        let absoluteStops = snippet.tabStops.map {
            NSRange(location: insertionStart + $0.location, length: $0.length)
        }
        snippetSession = SnippetSession(
            tabStops: absoluteStops,
            index: 0,
            baseDocumentLength: activeCodeText.utf16.count
        )
        cursorLocation = insertionStart + first.location
        editorSelectionLength = first.length
        editorNavigationID += 1
    }

    private func contextualSuggestions(for prefix: String) -> [CodeSuggestion] {
        let templates: [(String, String)]
        switch selectedLanguage.id.lowercased() {
        case "html":
            templates = [
                (
                    "div",
                    "<div class=\"${1:class}\">\n    ${2:content}\n</div>${0}"
                ),
                (
                    "button",
                    "<button type=\"${1:button}\">${2:Text}</button>${0}"
                ),
                ("a", "<a href=\"${1:url}\">${2:Text}</a>${0}"),
            ]
        case "css":
            templates = [
                (
                    "flex",
                    "display: flex;\nalign-items: ${1:center};\njustify-content: ${2:center};${0}"
                ),
                (
                    "grid",
                    "display: grid;\ngrid-template-columns: repeat(${1:2}, 1fr);\ngap: ${2:1rem};${0}"
                ),
            ]
        case "javascript", "js", "typescript", "ts":
            templates = [
                (
                    "function",
                    "function ${1:name}(${2:parameters}) {\n    ${3:body}\n}${0}"
                ),
                ("const", "const ${1:name} = ${2:value};${0}"),
            ]
        case "swift":
            templates = [
                (
                    "func",
                    "func ${1:name}(${2:parameters}) {\n    ${3:body}\n}${0}"
                ),
                ("if", "if ${1:condition} {\n    ${2:body}\n}${0}"),
                (
                    "guard",
                    "guard ${1:condition} else {\n    ${2:return}\n}${0}"
                ),
            ]
        default:
            templates = []
        }

        return templates.map {
            CodeSuggestion(
                title: $0.0,
                insertText: $0.1,
                replacementPrefix: prefix,
                kind: .snippet
            )
        }
    }

    func replaceActiveCode(with snippet: UserSnippet) {
        let replacement = codeForSnippet(snippet)
        setActiveCode(replacement)
        cursorLocation = replacement.utf16.count
    }

    func replaceActiveCode(with snippet: CodeSnippet) {
        let replacement = snippet.insertText
        setActiveCode(replacement)
        cursorLocation = replacement.utf16.count
    }

    func replaceActiveCode(with framework: CodeFramework) {
        let replacement = framework.boilerplateCode
        setActiveCode(replacement)
        cursorLocation = replacement.utf16.count
    }

    func replaceActiveCodeFromAI(_ code: String) {
        let replacement = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !replacement.isEmpty else { return }

        if !activeCode.wrappedValue.trimmingCharacters(
            in: .whitespacesAndNewlines
        ).isEmpty {
            saveCodeVersion(title: "Vor KI-Ersetzung")
        }
        setActiveCode(replacement)
        cursorLocation = replacement.utf16.count
        editorSelectionLength = 0
        saveProject()
    }

    func appendActiveCodeFromAI(_ code: String) {
        let addition = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !addition.isEmpty else { return }

        let existing = activeCode.wrappedValue
        if !existing.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            saveCodeVersion(title: "Vor KI-Ergänzung")
        }
        let separator =
            existing.trimmingCharacters(
                in: .whitespacesAndNewlines
            ).isEmpty ? "" : "\n\n"
        let updated = existing + separator + addition
        setActiveCode(updated)
        cursorLocation = updated.utf16.count
        editorSelectionLength = 0
        saveProject()
    }

    func applyAIProjectPlan(_ plan: AIProjectPlan, persist: Bool = true) {
        let safeFolders = plan.folders
            .map { safeAgentItemName($0) }
            .filter { !$0.isEmpty }
            .prefix(12)

        let safeFiles = plan.files.compactMap {
            change -> AIProjectFileChange? in
            let name = safeAgentItemName(change.name)
            guard !name.isEmpty, !change.content.isEmpty else { return nil }
            return AIProjectFileChange(
                name: name,
                languageID: change.languageID,
                content: change.content
            )
        }.prefix(20)

        guard !safeFiles.isEmpty else { return }

        if !hasActiveProject {
            currentProjectID = UUID()
            projectName = "Khyra AI Project"
            projectIdentifier = "khyra-ai-project"
            projectItems = []
            documents = [:]
            selectedProjectItemID = nil
            hasActiveProject = true
        }

        for folderName in safeFolders
        where !projectItems.contains(where: {
            $0.kind == .folder
                && $0.name.caseInsensitiveCompare(folderName) == .orderedSame
        }) {
            projectItems.append(
                ProjectItem(
                    name: folderName,
                    kind: .folder,
                    languageID: nil,
                    children: []
                )
            )
        }

        var firstChangedItem: ProjectItem?
        for change in safeFiles {
            let language =
                languageStore.languages.first {
                    $0.id == change.languageID
                } ?? languageForFileName(change.name)

            let item: ProjectItem
            if let existing = projectItems.first(where: {
                $0.kind == .file
                    && $0.name.caseInsensitiveCompare(change.name)
                        == .orderedSame
            }) {
                item = existing
                saveAgentVersionIfNeeded(for: existing, language: language)
            } else {
                item = ProjectItem(
                    name: change.name,
                    kind: .file,
                    languageID: language.id,
                    children: []
                )
                projectItems.append(item)
            }

            setCode(change.content, for: item.documentKey)
            if firstChangedItem == nil {
                firstChangedItem = item
            }
        }

        if let firstChangedItem, let languageID = firstChangedItem.languageID {
            selectedProjectItemID = firstChangedItem.id
            selectedLanguageID = languageID
            cursorLocation =
                documents[firstChangedItem.documentKey]?.utf16.count ?? 0
            editorSelectionLength = 0
        }

        if persist { saveProject() }
        reloadVersions()
    }

    private func saveAgentVersionIfNeeded(
        for item: ProjectItem,
        language: CodeLanguage
    ) {
        guard let code = documents[item.documentKey],
            !code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return }

        let version = CodeVersion(
            title: "Vor Khyra Agent",
            languageID: language.id,
            documentKey: item.documentKey,
            code: code,
            lineCount: max(
                1,
                code.components(separatedBy: .newlines).count
            ),
            issueCount: CodeLinter.lint(code, language: language).count
        )
        VersionStore.save(
            version,
            projectID: currentProjectID,
            documentKey: item.documentKey
        )
    }

    private func languageForFileName(_ name: String) -> CodeLanguage {
        let fileExtension = (name as NSString).pathExtension.lowercased()
        return languageStore.languages.first {
            ($0.fileExtension as NSString).pathExtension.lowercased()
                == fileExtension
        } ?? selectedLanguage
    }

    private func safeAgentItemName(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.contains("..") else { return "" }
        return
            trimmed
            .replacingOccurrences(of: "\\", with: "-")
            .replacingOccurrences(of: "/", with: "-")
    }

    func saveActiveSelectionAsSnippet(title: String, trigger: String) {
        let currentCode = activeCode.wrappedValue
        let codeToSave =
            currentCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? defaultSnippetCode(for: selectedLanguage) : currentCode
        snippetLibrary.save(
            title: title,
            languageID: selectedLanguage.id,
            trigger: trigger,
            code: codeToSave
        )
    }

    var supportsWebPreview: Bool {
        ["html", "css", "javascript"].contains(selectedLanguage.id)
    }

    func webPreviewHTML() -> String {
        let html = sanitizedHTML(firstCode(for: "html"))
        let css = firstCode(for: "css")
        let javascript = firstCode(for: "javascript")
        let previewCSS =
            css.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "html, body {\n  background: white;\n  color: black;\n}" : css
        let styleBlock = "<style>\n\(previewCSS)\n</style>"
        let scriptBlock = "<script>\n\(javascript)\n</script>"

        if html.localizedCaseInsensitiveContains("</head>")
            && html.localizedCaseInsensitiveContains("</body>")
        {
            return
                html
                .replacingOccurrences(
                    of: "</head>",
                    with: "\(styleBlock)\n</head>",
                    options: .caseInsensitive
                )
                .replacingOccurrences(
                    of: "</body>",
                    with: "\(scriptBlock)\n</body>",
                    options: .caseInsensitive
                )
        }

        return """
            <!DOCTYPE html>
            <html lang="de">
            <head>
            <meta charset="UTF-8">
            <meta name="viewport" content="width=device-width, initial-scale=1.0">
            \(styleBlock)
            </head>
            <body>
            \(html)
            \(scriptBlock)
            </body>
            </html>
            """
    }

    private func reloadVersions() {
        codeVersions = VersionStore.load(
            projectID: currentProjectID,
            documentKey: activeDocumentKey
        )
    }

    private func defaultVersionTitle() -> String {
        let dateText = Date().formatted(date: .omitted, time: .shortened)
        return "Version \(dateText)"
    }

    private func utf16OffsetForLine(_ line: Int, in source: String) -> Int {
        guard line > 1 else { return 0 }

        var currentLine = 1
        var offset = 0
        for character in source {
            if currentLine == line {
                return offset
            }
            offset += character.utf16.count
            if character.isNewline {
                currentLine += 1
            }
        }

        return source.utf16.count
    }

    var hasExactExtensionShortcut: Bool {
        let prefix = currentPrefix()
        guard !prefix.isEmpty else { return false }
        return ExtensionLibrary.shared.suggestions(
            language: selectedLanguage.id,
            prefix: prefix
        )
        .contains { $0.title == prefix }
    }

    private func currentPrefix() -> String {
        let source = activeCode.wrappedValue
        guard
            let cursorIndex = stringIndex(
                in: source,
                utf16Offset: cursorLocation
            )
        else { return "" }
        var startIndex = cursorIndex

        while startIndex > source.startIndex {
            let previousIndex = source.index(before: startIndex)
            let character = source[previousIndex]
            guard
                character.isLetter || character.isNumber || character == "-"
                    || character == "_"
            else {
                break
            }
            startIndex = previousIndex
        }

        return String(source[startIndex..<cursorIndex])
    }

    private func prefixRange(
        in source: String,
        cursorLocation: Int,
        prefix: String
    ) -> Range<String.Index>? {
        guard
            let cursorIndex = stringIndex(
                in: source,
                utf16Offset: cursorLocation
            )
        else { return nil }
        guard
            let startIndex = source.index(
                cursorIndex,
                offsetBy: -prefix.count,
                limitedBy: source.startIndex
            )
        else { return nil }
        return startIndex..<cursorIndex
    }

    private func stringIndex(in source: String, utf16Offset: Int) -> String
        .Index?
    {
        let boundedOffset = min(max(utf16Offset, 0), source.utf16.count)
        let utf16Index = source.utf16.index(
            source.utf16.startIndex,
            offsetBy: boundedOffset
        )
        return String.Index(utf16Index, within: source)
    }

    private func firstCode(for languageID: String) -> String {
        let projectCode =
            projectItems
            .filter { $0.kind == .file && $0.languageID == languageID }
            .compactMap { documents[$0.documentKey] }
            .filter {
                !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
            .joined(separator: "\n\n")

        if !projectCode.isEmpty {
            return projectCode
        }

        return documents["scratch-\(languageID)"] ?? ""
    }

    private func sanitizedHTML(_ html: String) -> String {
        let pattern = #"(?m)^\s*[^<>\n]+\{[^}]*\}\s*$"#
        guard let expression = try? NSRegularExpression(pattern: pattern) else {
            return html
        }
        let range = NSRange(location: 0, length: (html as NSString).length)
        return expression.stringByReplacingMatches(
            in: html,
            range: range,
            withTemplate: ""
        )
    }

    private func containsElement(_ tag: String, in html: String) -> Bool {
        let pattern = "<\(tag)(?:\\s[^>]*)?>[\\s\\S]*?</\(tag)>"
        guard
            let expression = try? NSRegularExpression(
                pattern: pattern,
                options: [.caseInsensitive]
            )
        else { return false }
        let range = NSRange(location: 0, length: (html as NSString).length)
        return expression.firstMatch(in: html, range: range) != nil
    }

    private func fileForLanguage(_ languageID: String, fallbackName: String)
        -> ProjectItem
    {
        if let item = projectItems.first(where: { $0.languageID == languageID })
        {
            return item
        }

        let item = ProjectItem(
            name: fallbackName,
            kind: .file,
            languageID: languageID,
            children: []
        )
        projectItems.append(item)
        setCode("", for: item.documentKey)
        return item
    }

    private func addReadmeIfNeeded() {
        guard
            !projectItems.contains(where: {
                $0.name.lowercased() == "readme.md"
            })
        else {
            return
        }
        let item = ProjectItem(
            name: "README.md",
            kind: .file,
            languageID: "markdown",
            children: []
        )
        projectItems.append(item)
        setCode(readmeTemplate(), for: item.documentKey)
    }

    private func readmeTemplate() -> String {
        let files =
            projectItems
            .filter { $0.kind == .file }
            .map { "- `\($0.name)`" }
            .joined(separator: "\n")
        return """
            # \(projectName)

            ## Project ID

            `\(projectIdentifier)`

            ## Overview

            Short description of the project.

            ## Files

            \(files.isEmpty ? "- No files yet" : files)

            ## Notes

            - Created in Khyra
            """
    }

    private func setActiveCode(_ code: String) {
        setCode(code, for: activeDocumentKey)
    }

    private func setCode(_ code: String, for key: String) {
        var updatedDocuments = documents
        updatedDocuments[key] = code
        documents = updatedDocuments
    }

    private func removeCode(for key: String) {
        var updatedDocuments = documents
        updatedDocuments[key] = nil
        documents = updatedDocuments
    }

    private func codeForSnippet(_ snippet: UserSnippet) -> String {
        let trimmedCode = snippet.code.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        if !trimmedCode.isEmpty {
            return snippet.code
        }

        let language =
            languageStore.languages.first { $0.id == snippet.languageID }
            ?? selectedLanguage
        return defaultSnippetCode(for: language)
    }

    private func defaultSnippetCode(for language: CodeLanguage) -> String {
        if let boilerplate = language.boilerplateCode,
            !boilerplate.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        {
            return boilerplate
        }

        if !language.sampleCode.trimmingCharacters(in: .whitespacesAndNewlines)
            .isEmpty
        {
            return language.sampleCode
        }

        return ""
    }

    private func normalizedFileName(_ name: String, fallback: String) -> String
    {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? fallback : trimmed
    }

    private func normalizedProjectIdentifier(_ identifier: String) -> String {
        let trimmed = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
        let allowed = trimmed.lowercased().map { character in
            character.isLetter || character.isNumber || character == "-"
                ? character : "-"
        }
        let compacted = String(allowed)
            .split(separator: "-")
            .joined(separator: "-")
        return compacted.isEmpty ? "untitled" : compacted
    }

    private func extractContent(tag: String, from html: inout String) -> String
    {
        let pattern = "<\(tag)(?:\\s[^>]*)?>([\\s\\S]*?)</\(tag)>"
        guard
            let expression = try? NSRegularExpression(
                pattern: pattern,
                options: [.caseInsensitive]
            )
        else { return "" }
        let source = html
        let range = NSRange(location: 0, length: (source as NSString).length)
        let matches = expression.matches(in: source, range: range).reversed()
        var extracted: [String] = []

        for match in matches {
            let nsSource = source as NSString
            extracted.append(
                nsSource.substring(with: match.range(at: 1)).trimmingCharacters(
                    in: .whitespacesAndNewlines
                )
            )
            if let swiftRange = Range(match.range(at: 0), in: html) {
                html.removeSubrange(swiftRange)
            }
        }

        return extracted.reversed().filter { !$0.isEmpty }.joined(
            separator: "\n\n"
        )
    }

    private func merged(existing: String, extracted: String) -> String {
        guard !existing.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return extracted }
        return existing + "\n\n" + extracted
    }

    private func insertLinkIfNeeded(in html: String) -> String {
        guard !html.localizedCaseInsensitiveContains("style.css") else {
            return html
        }
        let link = "  <link rel=\"stylesheet\" href=\"style.css\">"
        if html.localizedCaseInsensitiveContains("</head>") {
            return html.replacingOccurrences(
                of: "</head>",
                with: "\(link)\n</head>",
                options: .caseInsensitive
            )
        }
        return link + "\n" + html
    }

    private func insertScriptIfNeeded(in html: String) -> String {
        guard !html.localizedCaseInsensitiveContains("app.js") else {
            return html
        }
        let script = "  <script src=\"app.js\"></script>"
        if html.localizedCaseInsensitiveContains("</body>") {
            return html.replacingOccurrences(
                of: "</body>",
                with: "\(script)\n</body>",
                options: .caseInsensitive
            )
        }
        return html + "\n" + script
    }
}

struct ProjectItem: Identifiable, Equatable, Codable {
    let id: UUID
    var name: String
    var kind: ProjectItemKind
    var languageID: String?
    var children: [ProjectItem]

    init(
        id: UUID = UUID(),
        name: String,
        kind: ProjectItemKind,
        languageID: String?,
        children: [ProjectItem]
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.languageID = languageID
        self.children = children
    }

    var documentKey: String {
        id.uuidString
    }
}

struct ProjectExportURLs: Identifiable {
    let id = UUID()
    let activeFileURL: URL?
    let projectURL: URL
}

struct CleanCodePlan: Equatable {
    let title: String
    let summary: String
    let files: [String]
    let extractsFiles: Bool
}

enum ProjectItemKind: Equatable, Codable {
    case file
    case folder
}

struct ProjectTemplate: Identifiable, Equatable {
    let id: String
    let category: ProjectTemplateCategory
    let title: String
    let subtitle: String
    let systemImage: String
    let files: [ProjectTemplateFile]

    static let all: [ProjectTemplate] = [
        .blank,
        .swiftBasics,
        .swiftUIApp,
        .swiftUINavigation,
        .swiftDataApp,
        .foundationModelsApp,
        .webApp,
        .game,
        .extensionLike,
    ]

    static func catalog(from languageStore: LanguageStore) -> [ProjectTemplate]
    {
        all + languageTemplates(from: languageStore)
            + frameworkTemplates(from: languageStore)
    }

    static let blank = ProjectTemplate(
        id: "blank",
        category: .app,
        title: "Blank Project",
        subtitle: "Start with empty files.",
        systemImage: "doc",
        files: []
    )

    static let webApp = ProjectTemplate(
        id: "webapp",
        category: .web,
        title: "Web App",
        subtitle: "HTML, CSS and JS starter.",
        systemImage: "globe",
        files: [
            ProjectTemplateFile(
                name: "index.html",
                languageID: "html",
                code:
                    "<!DOCTYPE html>\n<html lang=\"de\">\n<head>\n  <meta charset=\"UTF-8\">\n  <meta name=\"viewport\" content=\"width=device-width, initial-scale=1.0\">\n  <title>Khyra App</title>\n</head>\n<body>\n  <main class=\"app\">\n    <h1>Hello Khyra</h1>\n  </main>\n</body>\n</html>"
            ),
            ProjectTemplateFile(
                name: "style.css",
                languageID: "css",
                code:
                    "body {\n  margin: 0;\n  min-height: 100vh;\n  background: #050706;\n  color: #19f26b;\n  font-family: system-ui, sans-serif;\n}\n\n.app {\n  padding: 24px;\n}"
            ),
            ProjectTemplateFile(
                name: "app.js",
                languageID: "javascript",
                code: "console.log('Khyra ready');"
            ),
        ]
    )

    static let game = ProjectTemplate(
        id: "game",
        category: .game,
        title: "Game",
        subtitle: "Small canvas game starter.",
        systemImage: "gamecontroller",
        files: [
            ProjectTemplateFile(
                name: "index.html",
                languageID: "html",
                code:
                    "<canvas id=\"game\" width=\"320\" height=\"240\"></canvas>"
            ),
            ProjectTemplateFile(
                name: "style.css",
                languageID: "css",
                code:
                    "body {\n  margin: 0;\n  display: grid;\n  place-items: center;\n  min-height: 100vh;\n  background: black;\n}\n\ncanvas {\n  background: #08120c;\n}"
            ),
            ProjectTemplateFile(
                name: "game.js",
                languageID: "javascript",
                code:
                    "const canvas = document.querySelector('#game');\nconst context = canvas.getContext('2d');\n\ncontext.fillStyle = '#19f26b';\ncontext.fillRect(40, 40, 80, 80);"
            ),
        ]
    )

    static let extensionLike = ProjectTemplate(
        id: "extension",
        category: .extension,
        title: "Extension",
        subtitle: "Manifest-style starter.",
        systemImage: "puzzlepiece.extension",
        files: [
            ProjectTemplateFile(
                name: "manifest.json",
                languageID: "json",
                code:
                    "{\n  \"name\": \"Khyra Extension\",\n  \"version\": \"1.0.0\",\n  \"enabled\": true\n}"
            ),
            ProjectTemplateFile(
                name: "README.md",
                languageID: "markdown",
                code: "# Khyra Extension\n\nNotes and setup."
            ),
        ]
    )

    private static func languageTemplates(from languageStore: LanguageStore)
        -> [ProjectTemplate]
    {
        languageStore.languages.compactMap { language in
            guard let boilerplateCode = language.boilerplateCode,
                !boilerplateCode.trimmingCharacters(in: .whitespacesAndNewlines)
                    .isEmpty
            else {
                return nil
            }

            return ProjectTemplate(
                id: "language-\(language.id)",
                category: category(for: language),
                title: templateTitle(for: language),
                subtitle: templateSubtitle(for: language),
                systemImage: iconName(for: language),
                files: [
                    ProjectTemplateFile(
                        name: language.fileExtension,
                        languageID: language.id,
                        code: boilerplateCode
                    )
                ]
            )
        }
    }

    private static func templateTitle(for language: CodeLanguage) -> String {
        switch language.id {
        case "javascript": "JavaScript"
        case "php": "PHP Page"
        case "markdown": "README"
        case "sql": "SQL Query"
        default: language.name
        }
    }

    private static func templateSubtitle(for language: CodeLanguage) -> String {
        switch language.id {
        case "html": "Basic page structure."
        case "css": "Stylesheet starter."
        case "javascript": "Browser script starter."
        case "swift": "Swift starter code."
        case "python": "Python script starter."
        case "json": "Structured data starter."
        case "php": "PHP with embedded HTML."
        case "markdown": "Project README starter."
        case "sql": "Database query starter."
        default: "Starter for \(language.fileExtension)."
        }
    }

    private static func frameworkTemplates(from languageStore: LanguageStore)
        -> [ProjectTemplate]
    {
        languageStore.languages.flatMap { language in
            language.frameworks.map { framework in
                ProjectTemplate(
                    id: "framework-\(language.id)-\(framework.id)",
                    category: .frameworks,
                    title: framework.name,
                    subtitle: framework.runtime,
                    systemImage: framework.previewSupported
                        ? "shippingbox.fill" : "shippingbox",
                    files: [
                        ProjectTemplateFile(
                            name: language.fileExtension,
                            languageID: language.id,
                            code: framework.boilerplateCode
                        )
                    ]
                )
            }
        }
    }

    private static func category(for language: CodeLanguage)
        -> ProjectTemplateCategory
    {
        switch language.id {
        case "html", "css", "javascript", "php":
            return .web
        case "json", "sql", "markdown":
            return .data
        default:
            return .app
        }
    }

    private static func iconName(for language: CodeLanguage) -> String {
        switch language.id {
        case "html": "chevron.left.forwardslash.chevron.right"
        case "css": "paintbrush.pointed.fill"
        case "javascript": "curlybraces"
        case "php": "globe.badge.chevron.backward"
        case "json": "curlybraces.square"
        case "markdown": "doc.richtext"
        case "sql": "cylinder.split.1x2"
        case "swift": "swift"
        case "python": "terminal"
        default: "doc.text"
        }
    }
}

struct ProjectTemplateFile: Equatable {
    let name: String
    let languageID: String
    let code: String
}

enum ProjectTemplateCategory: String, CaseIterable, Identifiable {
    case all
    case web
    case app
    case game
    case `extension`
    case data
    case frameworks

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: "All"
        case .web: "Web"
        case .app: "App"
        case .game: "Game"
        case .extension: "Extensions"
        case .data: "Data"
        case .frameworks: "Frameworks"
        }
    }

    var systemImage: String {
        switch self {
        case .all: "square.grid.2x2"
        case .web: "globe"
        case .app: "app"
        case .game: "gamecontroller"
        case .extension: "puzzlepiece.extension"
        case .data: "cylinder.split.1x2"
        case .frameworks: "shippingbox"
        }
    }
}

struct CodeSuggestion: Identifiable, Equatable {
    let title: String
    let insertText: String
    let replacementPrefix: String
    let kind: CodeSuggestionKind

    var id: String {
        "\(kind.rawValue)|\(title)|\(insertText)|\(replacementPrefix)"
    }
}

enum CodeSuggestionKind: String, Equatable {
    case snippet
    case userSnippet
    case keyword

    var iconName: String {
        switch self {
        case .snippet: "curlybraces.square"
        case .userSnippet: "tray.full"
        case .keyword: "textformat"
        }
    }
}

private struct SnippetSession {
    let tabStops: [NSRange]
    var index: Int
    let baseDocumentLength: Int
}

private struct ParsedSnippet {
    struct TabStop {
        let order: Int
        let location: Int
        let length: Int
    }

    let text: String
    let tabStops: [TabStop]

    static func parse(_ source: String) -> ParsedSnippet {
        let pattern = #"\$\{(\d+)(?::([^}]*))?\}|<#([^#]+)#>"#
        guard let expression = try? NSRegularExpression(pattern: pattern) else {
            return ParsedSnippet(text: source, tabStops: [])
        }

        let sourceString = source as NSString
        let matches = expression.matches(
            in: source,
            range: NSRange(location: 0, length: sourceString.length)
        )
        guard !matches.isEmpty else {
            return ParsedSnippet(text: source, tabStops: [])
        }

        let output = NSMutableString()
        var inputLocation = 0
        var stops: [TabStop] = []

        for (index, match) in matches.enumerated() {
            let preceding = NSRange(
                location: inputLocation,
                length: match.range.location - inputLocation
            )
            output.append(sourceString.substring(with: preceding))

            let isXcodePlaceholder = match.range(at: 3).location != NSNotFound
            let labelRange = match.range(at: isXcodePlaceholder ? 3 : 2)
            let label =
                labelRange.location == NSNotFound
                ? "" : sourceString.substring(with: labelRange)
            let orderRange = match.range(at: 1)
            let order =
                isXcodePlaceholder
                ? index + 1
                : Int(sourceString.substring(with: orderRange)) ?? index + 1
            let location = output.length
            output.append(label)
            stops.append(
                TabStop(
                    order: order,
                    location: location,
                    length: label.utf16.count
                )
            )
            inputLocation = NSMaxRange(match.range)
        }

        output.append(
            sourceString.substring(from: inputLocation)
        )
        stops.sort {
            if $0.order == 0 { return false }
            if $1.order == 0 { return true }
            return $0.order < $1.order
        }
        return ParsedSnippet(text: output as String, tabStops: stops)
    }
}

struct ProjectBackup: Encodable {
    let project: SavedProject
    let history: [String: [CodeVersion]]
    let customExtensions: [ExtensionSnippet]
    let installed: [String]

    @MainActor
    init(model: EditorModel) {
        project = model.projectSnapshot
        history = VersionStore.history(for: project.id)
        customExtensions = ExtensionLibrary.shared.custom
        installed = ExtensionLibrary.shared.installed.sorted()
    }

    // The coordinator creates a local ZIP snapshot of the staging directory.
    nonisolated static func archive(folder: URL, metadata: Data) throws -> URL {
        let manager = FileManager.default
        let staging = manager.temporaryDirectory.appendingPathComponent(
            UUID().uuidString,
            isDirectory: true
        )
        try manager.createDirectory(
            at: staging,
            withIntermediateDirectories: true
        )
        defer { try? manager.removeItem(at: staging) }
        try manager.copyItem(
            at: folder,
            to: staging.appendingPathComponent("Project", isDirectory: true)
        )
        try metadata.write(
            to: staging.appendingPathComponent("Khyra.json"),
            options: .atomic
        )
        let destination = folder.deletingLastPathComponent()
            .appendingPathComponent("Khyra-\(UUID().uuidString).zip")
        var coordinationError: NSError?
        var copyError: Error?
        NSFileCoordinator().coordinate(
            readingItemAt: staging,
            options: .forUploading,
            error: &coordinationError
        ) { snapshot in
            do { try manager.copyItem(at: snapshot, to: destination) } catch {
                copyError = error
            }
        }
        if let error = coordinationError { throw error }
        if let copyError { throw copyError }
        return destination
    }
}
