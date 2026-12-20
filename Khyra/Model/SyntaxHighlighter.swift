//
//  SyntaxHighlighter.swift
//  Khyra
//
//  Created by Tufan Cakir on 31.07.26.
//

import SwiftUI
import UIKit

enum SyntaxHighlighter {
    static func highlight(
        _ source: String,
        language: CodeLanguage,
        theme: EditorTheme,
        fontSize: CGFloat = 15
    ) -> NSAttributedString {
        let text = source as NSString
        let attributed = NSMutableAttributedString(
            string: source,
            attributes: [
                .font: UIFont.monospacedSystemFont(
                    ofSize: fontSize,
                    weight: .regular
                ),
                .foregroundColor: UIColor(theme.codeText),
            ]
        )

        apply(
            pattern: "//.*|/\\*[\\s\\S]*?\\*/|<!--(?:.|\\n)*?-->",
            color: theme.comment,
            in: text,
            attributed: attributed
        )
        apply(
            pattern: "\"(?:\\\\.|[^\"\\\\])*\"|'(?:\\\\.|[^'\\\\])*'",
            color: theme.string,
            in: text,
            attributed: attributed
        )
        apply(
            pattern: "\\b\\d+(?:\\.\\d+)?\\b",
            color: theme.number,
            in: text,
            attributed: attributed
        )

        if language.id == "html" || language.id == "php" {
            apply(
                pattern: "</?[A-Za-z][A-Za-z0-9-]*|/?>",
                color: theme.tag,
                in: text,
                attributed: attributed
            )
            apply(
                pattern: "<\\?php|<\\?=|\\?>",
                color: theme.keyword,
                in: text,
                attributed: attributed
            )
        }

        // Match all keywords in a single pass rather than scanning the document once per word.
        if !language.keywords.isEmpty {
            let alternatives = language.keywords.map(
                NSRegularExpression.escapedPattern(for:)
            ).joined(separator: "|")
            let prefix = language.id == "html" ? "(?<=<|\\s)" : ""
            apply(
                pattern: prefix + "\\b(?:\(alternatives))\\b",
                color: theme.keyword,
                in: text,
                attributed: attributed
            )
        }

        return attributed
    }

    private static let expressions = NSCache<NSString, NSRegularExpression>()

    private static func apply(
        pattern: String,
        color: Color,
        in text: NSString,
        attributed: NSMutableAttributedString
    ) {
        let expression: NSRegularExpression
        if let cached = expressions.object(forKey: pattern as NSString) {
            expression = cached
        } else {
            guard let compiled = try? NSRegularExpression(pattern: pattern)
            else { return }
            expressions.setObject(compiled, forKey: pattern as NSString)
            expression = compiled
        }
        let range = NSRange(location: 0, length: text.length)
        expression.enumerateMatches(in: text as String, range: range) {
            match,
            _,
            _ in
            guard let match else { return }
            attributed.addAttribute(
                .foregroundColor,
                value: UIColor(color),
                range: match.range
            )
        }
    }
}
