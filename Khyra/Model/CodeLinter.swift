//
//  CodeLinter.swift
//  Khyra
//
//  Created by Tufan Cakir on 31.07.26.
//

import SwiftUI

nonisolated enum CodeLinter {
    private static let htmlSelfClosingTags: Set<String> = {
        let tagNames =
            "area base br col embed hr img input link meta param source track wbr"
        return Set(tagNames.split(separator: " ").map(String.init))
    }()

    static func lint(
        _ source: String,
        language: CodeLanguage,
        german: Bool = false
    ) -> [LintIssue] {
        lint(source, id: language.id, german: german)
    }

    static func lint(_ source: String, id: String, german: Bool) -> [LintIssue]
    {
        if id == "html" { return htmlIssues(source, german: german) }
        guard id != "markdown" else { return [] }
        var issues: [LintIssue] = []
        let pairs: [Character: Character] = ["(": ")", "[": "]", "{": "}"]
        var stack: [(Character, Int)] = []
        var quote: Character?
        var quoteLine = 0
        var escaped = false
        var blockComment = false
        for (index, raw) in source.split(
            omittingEmptySubsequences: false,
            whereSeparator: \.isNewline
        ).enumerated() {
            let line = index + 1
            let trimmed = raw.trimmingCharacters(in: .whitespaces)
            if quote == nil && !blockComment {
                if id == "javascript" && trimmed.hasPrefix("var ") {
                    issues.append(
                        LintIssue(
                            line: line,
                            severity: .warning,
                            message: german
                                ? "Verwende „let“ oder „const“ statt „var“."
                                : "Use let or const instead of var.",
                            fix: .variable
                        )
                    )
                }
                if id == "css", trimmed.contains(":"), !trimmed.hasSuffix(";"),
                    !trimmed.hasSuffix("{"),
                    !trimmed.hasSuffix("}"), !trimmed.hasSuffix("*/")
                {
                    issues.append(
                        LintIssue(
                            line: line,
                            severity: .warning,
                            message: german
                                ? "Semikolon am Ende der CSS-Deklaration ergänzen."
                                : "End the CSS declaration with a semicolon.",
                            fix: .append(";")
                        )
                    )
                }
            }
            var cursor = raw.startIndex
            while cursor < raw.endIndex {
                let c = raw[cursor]
                cursor = raw.index(after: cursor)
                let next: Character? = cursor < raw.endIndex ? raw[cursor] : nil
                if blockComment {
                    if c == "*" && next == "/" {
                        blockComment = false
                        cursor = raw.index(after: cursor)
                    }
                    continue
                }
                if let delimiter = quote {
                    if escaped {
                        escaped = false
                    } else if c == "\\" {
                        escaped = true
                    } else if c == delimiter {
                        quote = nil
                    }
                    continue
                }
                if (id == "python" && c == "#")
                    || (id == "sql" && c == "-" && next == "-")
                    || (id != "python" && id != "sql" && c == "/"
                        && next == "/")
                {
                    break
                }
                if c == "/" && next == "*" && id != "python" {
                    blockComment = true
                    cursor = raw.index(after: cursor)
                    continue
                }
                if c == "\"" || c == "'"
                    || (id == "javascript" && c == "\u{60}")
                {
                    quote = c
                    quoteLine = line
                } else if let end = pairs[c] {
                    stack.append((end, line))
                } else if ")]}".contains(c) {
                    if stack.last?.0 == c {
                        stack.removeLast()
                    } else {
                        issues.append(
                            LintIssue(
                                line: line,
                                severity: .error,
                                message: german
                                    ? "Unerwartete Klammer „\(c)“."
                                    : "Unexpected closing bracket ‘\(c)’."
                            )
                        )
                        _ = stack.popLast()
                    }
                }
            }
            escaped = false
        }
        if let quote {
            issues.append(
                LintIssue(
                    line: quoteLine,
                    severity: .error,
                    message: german
                        ? "Schließendes Zeichen „\(quote)“ fehlt."
                        : "Missing closing ‘\(quote)’."
                )
            )
        } else if let (token, line) = stack.last {
            issues.append(
                LintIssue(
                    line: line,
                    severity: .error,
                    message: german
                        ? "Schließende Klammer „\(token)“ fehlt."
                        : "Missing closing ‘\(token)’.",
                    fix: .append(String(token))
                )
            )
        }
        var seen = Set<String>()
        return issues.filter { seen.insert($0.id).inserted }.sorted {
            $0.line < $1.line
        }
    }

    // Consume an incomplete tag in source order, as if its missing delimiter existed.
    private static let tags = try? NSRegularExpression(
        pattern:
            #"(?is)<!--.*?(?:-->|\z)|<(script|style)\b[^>]*>.*?</\1\s*>|<(/?)([a-z][a-z0-9:-]*)(?:"[^"]*"|'[^']*'|[^<>"'])*?(>|(?=<|\z))"#
    )

    private static func htmlIssues(_ source: String, german: Bool)
        -> [LintIssue]
    {
        var stack: [(name: String, line: Int)] = []
        var result: [LintIssue] = []
        let text = source as NSString
        var line = 1
        var lineStart = 0
        var lineEnd = 0
        func advance(to offset: Int) {
            while lineEnd <= offset && lineEnd < text.length {
                if lineEnd > 0 { line += 1 }
                lineStart = lineEnd
                lineEnd = NSMaxRange(
                    text.lineRange(for: NSRange(location: lineStart, length: 0))
                )
            }
        }
        tags?.enumerateMatches(
            in: source,
            range: NSRange(location: 0, length: text.length)
        ) { match, _, _ in
            guard let match, match.range(at: 3).location != NSNotFound else {
                return
            }
            advance(to: match.range.location)
            let tagLine = line
            let tagColumn = match.range.location - lineStart + 1
            let name = text.substring(with: match.range(at: 3)).lowercased()
            let closing = match.range(at: 2).length > 0
            let full = text.substring(with: match.range).trimmingCharacters(
                in: .whitespacesAndNewlines
            )
            if match.range(at: 4).length == 0 {
                let end = match.range.location + full.utf16.count
                advance(to: end - 1)
                result.append(
                    LintIssue(
                        line: line,
                        column: end - lineStart + 1,
                        severity: .error,
                        message: german
                            ? "Das schließende Zeichen „>“ fehlt."
                            : "Missing closing ‘>’.",
                        fix: .delimiter
                    )
                )
            }
            if htmlSelfClosingTags.contains(name) || full.hasSuffix("/>") {
                return
            }
            if !closing {
                stack.append((name, tagLine))
            } else if stack.last?.name == name {
                stack.removeLast()
            } else if let index = stack.lastIndex(where: { $0.name == name }) {
                if let missing = stack.last {
                    result.append(
                        LintIssue(
                            line: tagLine,
                            column: tagColumn,
                            severity: .error,
                            message: german
                                ? "Vor </\(name)> fehlt </\(missing.name)>."
                                : "Missing </\(missing.name)> before </\(name)>."
                        )
                    )
                }
                stack.removeSubrange(index...)
            } else {
                result.append(
                    LintIssue(
                        line: tagLine,
                        column: tagColumn,
                        severity: .error,
                        message: german
                            ? "Kein öffnendes Tag für </\(name)>."
                            : "No opening tag for </\(name)>."
                    )
                )
            }
        }
        if let missing = stack.last {
            result.append(
                LintIssue(
                    line: missing.line,
                    severity: .error,
                    message: german
                        ? "Schließendes Tag </\(missing.name)> fehlt."
                        : "Missing closing tag </\(missing.name)>."
                )
            )
        }
        return result
    }

    static func applyingQuickFix(
        _ issue: LintIssue,
        to source: String,
        language: CodeLanguage
    ) -> String? {
        guard let fix = issue.fix else { return nil }
        let text = source as NSString
        var start = 0
        var end = 0
        var contentEnd = 0
        for _ in 1...max(1, issue.line) {
            guard end < text.length else { return nil }
            start = end
            text.getLineStart(
                nil,
                end: &end,
                contentsEnd: &contentEnd,
                for: NSRange(location: start, length: 0)
            )
        }
        let range = NSRange(location: start, length: contentEnd - start)
        let line = text.substring(with: range)
        switch fix {
        case .delimiter:
            let index = start + issue.column - 1
            guard index >= start, index <= contentEnd, language.id == "html"
            else { return nil }
            return text.replacingCharacters(
                in: NSRange(location: index, length: 0),
                with: ">"
            )
        case .variable:
            guard let token = line.range(of: "var ") else { return nil }
            return text.replacingCharacters(
                in: range,
                with: line.replacingCharacters(in: token, with: "let ")
            )
        case .append(let token):
            return text.replacingCharacters(in: range, with: line + token)
        }
    }
}

nonisolated enum LintFix: Equatable {
    case delimiter, variable
    case append(String)
}

nonisolated struct LintIssue: Identifiable, Equatable {
    let line: Int
    var column: Int = 1
    let severity: LintSeverity
    let message: String
    var fix: LintFix? = nil

    var id: String { "\(line)-\(column)-\(severity)-\(message)" }
}

nonisolated enum LintSeverity: Equatable {
    case error
    case warning

    var iconName: String {
        switch self {
        case .error: "xmark.octagon.fill"
        case .warning: "exclamationmark.triangle.fill"
        }
    }

    @MainActor func color(in theme: EditorTheme) -> Color {
        switch self {
        case .error: theme.error
        case .warning: theme.warning
        }
    }
}
