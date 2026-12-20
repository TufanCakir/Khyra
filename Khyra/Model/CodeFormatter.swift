//
//  CodeFormatter.swift
//  Khyra
//
//  Created by Tufan Cakir on 31.07.26.
//

import Foundation

enum CodeFormatter {
    static func format(
        _ source: String,
        language: CodeLanguage,
        indent: String = "  ",
        formatJSON: Bool = false
    ) -> String {
        switch language.id {
        case "html":
            formatMarkup(source, indent: indent)
        case "css", "javascript":
            formatBracedCode(source, indent: indent)
        case "json" where formatJSON:
            prettyJSON(source, indent: indent)
        default:
            source
        }
    }

    // Validate first, then change only whitespace outside strings to preserve numeric literals and key order.
    static func prettyJSON(_ source: String, indent: String) -> String {
        guard
            (try? JSONSerialization.jsonObject(
                with: Data(source.utf8),
                options: .fragmentsAllowed
            )) != nil
        else {
            return source
        }
        var result = ""
        var depth = 0
        var quoted = false
        var escaped = false
        var previous: Character?
        for character in source {
            if quoted {
                result.append(character)
                if escaped {
                    escaped = false
                } else if character == "\\" {
                    escaped = true
                } else if character == "\"" {
                    quoted = false
                }
                previous = character
                continue
            }
            if character.isWhitespace { continue }
            let closing = character == "]" || character == "}"
            let afterOpen = previous == "[" || previous == "{"
            if closing { depth = max(0, depth - 1) }
            if (closing && !afterOpen)
                || (!closing && (afterOpen || previous == ","))
            {
                result += "\n" + String(repeating: indent, count: depth)
            }
            result.append(character)
            if character == ":" { result += " " }
            if character == "\"" { quoted = true }
            if character == "[" || character == "{" { depth += 1 }
            previous = character
        }
        return result
    }

    private static func formatMarkup(_ source: String, indent: String) -> String
    {
        let normalized = source.replacingOccurrences(of: "><", with: ">\n<")
        let lines = normalized.components(separatedBy: .newlines)
        var indentLevel = 0
        var formattedLines: [String] = []

        for rawLine in lines {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }

            if line.hasPrefix("</") {
                indentLevel = max(0, indentLevel - 1)
            }

            formattedLines.append(
                String(repeating: indent, count: indentLevel) + line
            )

            if isOpeningMarkupLine(line) {
                indentLevel += 1
            }
        }

        return formattedLines.joined(separator: "\n")
    }

    private static func isOpeningMarkupLine(_ line: String) -> Bool {
        guard line.hasPrefix("<"),
            !line.hasPrefix("</"),
            !line.hasPrefix("<!"),
            !line.hasSuffix("/>")
        else {
            return false
        }

        let singleLineTags = [
            "area", "base", "br", "col", "embed", "hr", "img", "input", "link",
            "meta", "param", "source", "track", "wbr",
        ]
        let lowercasedLine = line.lowercased()
        if singleLineTags.contains(where: { lowercasedLine.hasPrefix("<\($0)") }
        ) {
            return false
        }

        guard let tagName = tagName(in: line) else { return false }
        return !lowercasedLine.contains("</\(tagName)>")
    }

    private static func tagName(in line: String) -> String? {
        guard line.hasPrefix("<") else { return nil }
        let afterBracket = line.dropFirst()
        let name = afterBracket.prefix { character in
            character.isLetter || character.isNumber || character == "-"
        }
        return name.isEmpty ? nil : String(name).lowercased()
    }

    private static func formatBracedCode(_ source: String, indent: String)
        -> String
    {
        var result = ""
        var indentLevel = 0
        var pendingWhitespace = false

        for character in source {
            switch character {
            case "{":
                result = result.trimmedRight + " {\n"
                indentLevel += 1
                result += indentation(indentLevel, indent: indent)
                pendingWhitespace = false
            case "}":
                indentLevel = max(0, indentLevel - 1)
                result =
                    result.trimmedRight + "\n"
                    + indentation(indentLevel, indent: indent) + "}"
                pendingWhitespace = false
            case ";":
                result =
                    result.trimmedRight + ";\n"
                    + indentation(indentLevel, indent: indent)
                pendingWhitespace = false
            case "\n", "\t", " ":
                pendingWhitespace = !result.hasSuffix("\n")
            default:
                if pendingWhitespace && !result.hasSuffix(" ")
                    && !result.hasSuffix("\n")
                {
                    result += " "
                }
                result.append(character)
                pendingWhitespace = false
            }
        }

        return
            result
            .components(separatedBy: .newlines)
            .map { $0.trimmedRight }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    private static func indentation(_ level: Int, indent: String) -> String {
        String(repeating: indent, count: level)
    }
}

extension String {
    fileprivate var trimmedRight: String {
        var value = self
        while value.last == " " || value.last == "\t" {
            value.removeLast()
        }
        return value
    }
}
