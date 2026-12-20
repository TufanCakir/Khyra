//
//  AIAgentModels.swift
//  Khyra
//
//  Created by Tufan Cakir on 31.07.26.
//

import Foundation

struct AIProjectPlan: Equatable {
    let summary: String
    let folders: [String]
    let files: [AIProjectFileChange]
}

struct AIProjectFileChange: Identifiable, Equatable {
    var id: String { name }
    let name: String
    let languageID: String
    let content: String
}

#if canImport(FoundationModels)
    import FoundationModels

    @available(iOS 26.0, *)
    @Generable(description: "A safe project creation or refactoring plan")
    struct GeneratedAIProjectPlan {
        @Guide(description: "A short summary of the planned project changes")
        var summary: String

        @Guide(
            description:
                "Folder names to create. Use simple relative names without parent traversal."
        )
        var folders: [String]

        @Guide(
            description: "Complete files to create or update",
            .minimumCount(1)
        )
        var files: [GeneratedAIProjectFile]
    }

    @available(iOS 26.0, *)
    @Generable(description: "A complete source file in a project")
    struct GeneratedAIProjectFile {
        @Guide(
            description:
                "Relative file name including extension, for example index.html"
        )
        var name: String

        @Guide(
            description:
                "Khyra language identifier such as html, css, javascript, swift, python, json, or markdown"
        )
        var languageID: String

        @Guide(
            description:
                "The complete content of the file without Markdown fences"
        )
        var content: String
    }

    @available(iOS 26.0, *)
    extension GeneratedAIProjectPlan {
        var projectPlan: AIProjectPlan {
            AIProjectPlan(
                summary: summary,
                folders: folders,
                files: files.map {
                    AIProjectFileChange(
                        name: $0.name,
                        languageID: $0.languageID,
                        content: $0.content
                    )
                }
            )
        }
    }
#endif

extension AIProjectPlan {
    func checked(german: Bool) -> AIProjectPlan {
        let pages = files.filter {
            $0.languageID == "html" || $0.name.lowercased().hasSuffix(".html")
        }
        let entry =
            pages.first { $0.name.lowercased() == "index.html" } ?? pages.first
        let assets = files.filter {
            ["js", "css"].contains(
                ($0.name as NSString).pathExtension.lowercased()
            )
        }
        var linked: [String] = []
        let checkedFiles = files.map { file -> AIProjectFileChange in
            guard file.name == entry?.name else { return file }
            var html = file.content
            for asset in assets {
                let name = asset.name
                guard !name.contains(".."),
                    name.range(
                        of: #"^[\p{L}\p{N}_. -]+$"#,
                        options: .regularExpression
                    ) != nil
                else { continue }
                let script = name.lowercased().hasSuffix(".js")
                let attribute = script ? "src" : "href"
                let tag = script ? "script" : "link"
                let escaped = NSRegularExpression.escapedPattern(for: name)
                let pattern =
                    #"(?i)<"# + tag + #"\b[^>]*?\s"# + attribute
                    + #"\s*=\s*['"]?(?:\./|/)?"# + escaped + #"(?=['"\s>?#])"#
                let markup = html.replacingOccurrences(
                    of: #"(?s)<!--.*?-->"#,
                    with: "",
                    options: .regularExpression
                )
                guard
                    markup.range(of: pattern, options: .regularExpression)
                        == nil
                else { continue }
                let element =
                    script
                    ? "<script src=\"\(name)\" defer></script>"
                    : "<link rel=\"stylesheet\" href=\"\(name)\">"
                let anchor =
                    html.range(of: "</head>", options: .caseInsensitive)
                    ?? html.range(
                        of: script ? "</body>" : "<body",
                        options: .caseInsensitive
                    )
                    ?? html.range(of: "</html>", options: .caseInsensitive)
                if let anchor {
                    html.insert(
                        contentsOf: element + "\n",
                        at: anchor.lowerBound
                    )
                } else if script {
                    html += "\n" + element
                } else {
                    html = element + "\n" + html
                }
                linked.append(name)
            }
            return AIProjectFileChange(
                name: file.name,
                languageID: file.languageID,
                content: html
            )
        }
        let names = checkedFiles.map(\.name).joined(separator: ", ")
        var description = german ? "Geplante Dateien: \(names)." : summary
        if german && !folders.isEmpty {
            description += " Ordner: \(folders.joined(separator: ", "))."
        }
        if !linked.isEmpty, let entry {
            description +=
                german
                ? " In \(entry.name) eingebunden: "
                : " Linked in \(entry.name): "
            description += linked.joined(separator: ", ") + "."
        }
        return AIProjectPlan(
            summary: description,
            folders: folders,
            files: checkedFiles
        )
    }
}
