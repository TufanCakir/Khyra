//
//  EditorExtension.swift
//  Khyra
//
//  Created by Tufan Cakir on 20.12.26.
//

import Foundation
import Observation

enum EditorExtension: String, CaseIterable, Identifiable {
    case swift, web, python, sql, corrections, fourSpaces, json
    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .swift: "swift"
        case .web: "globe"
        case .python: "terminal"
        case .sql: "cylinder.split.1x2"
        case .corrections: "text.badge.checkmark"
        case .fourSpaces: "increase.indent"
        case .json: "curlybraces"
        }
    }

    func title(_ de: Bool) -> String {
        switch self {
        case .swift: "Swift Snippets"
        case .web: "Web Snippets"
        case .python: "Python Snippets"
        case .sql: "SQL Snippets"
        case .corrections: de ? "Code-Autokorrektur" : "Code Autocorrect"
        case .fourSpaces: de ? "Vier Leerzeichen" : "Four Spaces"
        case .json: de ? "JSON formatieren" : "JSON Formatter"
        }
    }

    func detail(_ de: Bool) -> String {
        switch self {
        case .corrections:
            return de
                ? "Korrigiert am Zeilenanfang nach einem Leerzeichen z. B. „retrun“ zu „return“ in Swift, JavaScript, Python und PHP."
                : "Fixes line-start typos like “retrun” after a space in Swift, JavaScript, Python and PHP."
        case .fourSpaces:
            return de
                ? "Rückt mit vier statt zwei Leerzeichen ein. Gilt für Tab, Zeilenaktionen, neue Blöcke und Formatieren."
                : "Use four spaces for Tab, line actions, new blocks and formatting."
        case .json:
            return de
                ? "Formatiert gültiges JSON über „Formatieren“. Reihenfolge und Zahlen bleiben erhalten."
                : "Use Format on valid JSON. Preserves key order and number spelling."
        default:
            let triggers = snippets.map(\.trigger).joined(separator: " · ")
            return de
                ? "Kürzel tippen und mit Tab einsetzen. \(triggers)"
                : "Type a shortcut and press Tab. \(triggers)"
        }
    }

    var snippets: [ExtensionSnippet] {
        switch self {
        case .swift:
            [
                .init(
                    "swift",
                    "xguard",
                    "guard let ${1:value} else {\n    return\n}\n${0}"
                ),
                .init("swift", "xtask", "Task {\n    ${1:await work()}\n}${0}"),
                .init(
                    "swift",
                    "xview",
                    "struct ${1:ContentView}: View {\n    var body: some View {\n        ${2:Text(\"Hello\")}\n    }\n}${0}"
                ),
            ]
        case .web:
            [
                .init(
                    "html",
                    "xcard",
                    "<article class=\"card\">\n  <h2>${1:Title}</h2>\n  <p>${2:Text}</p>\n</article>${0}"
                ),
                .init(
                    "css",
                    "xcenter",
                    "display: grid;\nplace-items: center;${0}"
                ),
                .init("javascript", "xlog", "console.log(${1:value});${0}"),
            ]
        case .python:
            [
                .init(
                    "python",
                    "xmain",
                    "if __name__ == \"__main__\":\n    ${1:main()}${0}"
                ),
                .init(
                    "python",
                    "xdef",
                    "def ${1:name}(${2:args}):\n    ${3:pass}${0}"
                ),
            ]
        case .sql:
            [
                .init("sql", "xcount", "SELECT COUNT(*) FROM ${1:users};${0}"),
                .init(
                    "sql",
                    "xtop",
                    "SELECT * FROM ${1:users} LIMIT ${2:10};${0}"
                ),
            ]
        default: []
        }
    }
}

struct ExtensionSnippet: Identifiable, Codable {
    let id: String
    let language: String
    let trigger: String
    let code: String

    init(
        _ language: String,
        _ trigger: String,
        _ code: String,
        id: String? = nil
    ) {
        self.id = id ?? "\(language).\(trigger)"
        self.language = language
        self.trigger = trigger
        self.code = code
    }
}

@Observable
@MainActor
final class ExtensionLibrary {
    static let shared = ExtensionLibrary()
    private let defaults: UserDefaults
    private let activeKey = "khyra.extensions.installed"
    private let customKey = "khyra.extensions.custom"
    private(set) var installed: Set<String>
    private(set) var custom: [ExtensionSnippet]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        installed = Set(defaults.stringArray(forKey: activeKey) ?? [])
        custom =
            (try? JSONDecoder().decode(
                [ExtensionSnippet].self,
                from: defaults.data(forKey: customKey) ?? Data()
            )) ?? []
    }

    func toggle(_ id: String) {
        if installed.contains(id) {
            installed.remove(id)
        } else {
            installed.insert(id)
        }
        defaults.set(Array(installed), forKey: activeKey)
    }

    func add(language: String, trigger: String, code: String) {
        let snippet = ExtensionSnippet(
            language,
            trigger,
            code,
            id: UUID().uuidString
        )
        custom.append(snippet)
        defaults.set(try? JSONEncoder().encode(custom), forKey: customKey)
        toggle(snippet.id)
    }

    func delete(_ item: ExtensionSnippet) {
        if installed.contains(item.id) { toggle(item.id) }
        custom.removeAll { $0.id == item.id }
        defaults.set(try? JSONEncoder().encode(custom), forKey: customKey)
    }

    var indent: String {
        installed.contains(EditorExtension.fourSpaces.id) ? "    " : "  "
    }

    func suggestions(language: String, prefix: String) -> [CodeSuggestion] {
        let items =
            custom.filter { installed.contains($0.id) }
            + EditorExtension.allCases.filter { installed.contains($0.id) }
            .flatMap(\.snippets)
        return items.filter {
            $0.language == language && $0.trigger.hasPrefix(prefix)
        }
        .sorted { $0.trigger.count < $1.trigger.count }
        .map {
            CodeSuggestion(
                title: $0.trigger,
                insertText: $0.code,
                replacementPrefix: prefix,
                kind: .snippet
            )
        }
    }

    func correction(line: String, language: String) -> String? {
        guard installed.contains(EditorExtension.corrections.id) else {
            return nil
        }
        let word = line.drop(while: { $0 == " " || $0 == "\t" })
        let fixes: [String: String]
        switch language {
        case "swift":
            fixes = [
                "fucn": "func", "gaurd": "guard", "retrun": "return",
                "improt": "import",
            ]
        case "javascript":
            fixes = [
                "cosnt": "const", "funtion": "function", "retrun": "return",
            ]
        case "python":
            fixes = ["dfe": "def", "improt": "import", "retrun": "return"]
        case "php": fixes = ["funtion": "function", "retrun": "return"]
        default: return nil
        }
        guard let fixed = fixes[String(word)] else { return nil }
        return String(line.prefix(line.count - word.count)) + fixed + " "
    }
}
