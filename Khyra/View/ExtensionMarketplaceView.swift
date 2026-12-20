//
//  ExtensionMarketplaceView.swift
//  Khyra
//
//  Created by Tufan Cakir on 20.12.26.
//

import SwiftUI

struct ExtensionMarketplaceView: View {
    let model: EditorModel
    private let library = ExtensionLibrary.shared
    @State private var installedOnly = false
    @State private var search = ""
    @State private var creating = false
    @State private var deleting: ExtensionSnippet?
    private var de: Bool { model.resolvedAppLanguageCode == "de" }

    private func matches(_ id: String, _ text: String) -> Bool {
        (!installedOnly || library.installed.contains(id))
            && (search.isEmpty || text.localizedCaseInsensitiveContains(search))
    }

    var body: some View {
        let packages = EditorExtension.allCases.filter {
            matches($0.id, $0.title(de) + " " + $0.detail(de))
        }
        let custom = library.custom.filter {
            matches($0.id, $0.trigger + " " + $0.language)
        }
        List {
            Section {
                Picker(de ? "Ansicht" : "View", selection: $installedOnly) {
                    Text(de ? "Marktplatz" : "Marketplace").tag(false)
                    Text(de ? "Installiert" : "Installed").tag(true)
                }
                .pickerStyle(.segmented)
                Button {
                    creating = true
                } label: {
                    Label(
                        de
                            ? "Eigenes Snippet erstellen"
                            : "Create Custom Snippet",
                        systemImage: "plus.circle.fill"
                    )
                }
            } footer: {
                Label(
                    de
                        ? "Alle Erweiterungen bleiben auf diesem Gerät und gelten auch im Playground."
                        : "Extensions stay on this device and also work in Playground.",
                    systemImage: "internaldrive"
                )
            }

            if packages.isEmpty && custom.isEmpty {
                ContentUnavailableView {
                    Label(
                        search.isEmpty
                            ? (de
                                ? "Noch nichts installiert"
                                : "No Extensions Installed")
                            : (de ? "Keine Treffer" : "No Results"),
                        systemImage: "puzzlepiece.extension"
                    )
                } actions: {
                    Button(de ? "Alle anzeigen" : "Show All") {
                        installedOnly = false
                        search = ""
                    }
                }
            }

            if !custom.isEmpty {
                Section(de ? "Eigene Erweiterungen" : "Custom Extensions") {
                    ForEach(custom) { item in
                        VStack(alignment: .leading) {
                            row(
                                item.id,
                                item.trigger,
                                model.language(for: item.language).name,
                                "chevron.left.forwardslash.chevron.right"
                            )
                            DisclosureGroup(de ? "Code ansehen" : "View Code") {
                                Text(verbatim: item.code).font(
                                    .system(.caption, design: .monospaced)
                                ).textSelection(.enabled)
                                Button(
                                    de
                                        ? "Dauerhaft löschen"
                                        : "Delete Permanently",
                                    role: .destructive
                                ) {
                                    deleting = item
                                }
                                .buttonStyle(.borderless)
                            }
                            .font(.subheadline)
                        }
                    }
                }
            }

            if !packages.isEmpty {
                Section("Khyra") {
                    ForEach(packages) { item in
                        row(
                            item.id,
                            item.title(de),
                            item.detail(de),
                            item.symbol
                        )
                    }
                }
            }
        }
        .navigationTitle(de ? "Erweiterungen" : "Extensions")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(
            text: $search,
            prompt: de ? "Name oder Kürzel" : "Name or shortcut"
        )
        .sheet(isPresented: $creating) {
            ExtensionCreator(model: model, de: de) {
                search = ""
                installedOnly = true
            }
        }
        .alert(
            de ? "Snippet dauerhaft löschen?" : "Permanently Delete Snippet?",
            isPresented: Binding(
                get: { deleting != nil },
                set: { if !$0 { deleting = nil } }
            ),
            presenting: deleting
        ) { item in
            Button(model.appStrings.delete, role: .destructive) {
                library.delete(item)
            }
            Button(model.appStrings.cancel, role: .cancel) {}
        } message: { item in
            Text(verbatim: item.trigger)
        }
    }

    private func row(
        _ id: String,
        _ title: String,
        _ detail: String,
        _ symbol: String
    ) -> some View {
        let active = library.installed.contains(id)
        let action =
            active
            ? (de ? "Entfernen" : "Remove") : (de ? "Installieren" : "Install")
        return VStack(alignment: .leading, spacing: 9) {
            Label {
                Text(verbatim: title).font(.headline)
            } icon: {
                Image(systemName: symbol).foregroundStyle(
                    model.selectedTheme.accent
                )
            }
            Text(verbatim: detail).font(.subheadline).foregroundStyle(
                .secondary
            )
            .fixedSize(horizontal: false, vertical: true)
            HStack {
                if active {
                    Label(
                        de ? "Aktiv" : "Active",
                        systemImage: "checkmark.circle.fill"
                    )
                    .font(.caption).foregroundStyle(.green)
                }
                Spacer()
                Button {
                    library.toggle(id)
                } label: {
                    Label(
                        action,
                        systemImage: active
                            ? "minus.circle" : "plus.circle.fill"
                    )
                    .foregroundStyle(
                        active ? Color.red : model.selectedTheme.accent
                    )
                }
                .accessibilityLabel(action + " " + title)
                .buttonStyle(.bordered)
                .tint(active ? .red : model.selectedTheme.accent)
            }
        }
        .padding(.vertical, 5)
    }
}

private struct ExtensionCreator: View {
    let model: EditorModel
    let de: Bool
    let saved: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var language: String
    @State private var trigger = ""
    @State private var code = ""
    private let library = ExtensionLibrary.shared

    init(model: EditorModel, de: Bool, saved: @escaping () -> Void) {
        self.model = model
        self.de = de
        self.saved = saved
        _language = State(initialValue: model.selectedLanguage.id)
    }

    private var duplicate: Bool {
        (library.custom + EditorExtension.allCases.flatMap(\.snippets)).contains
        {
            $0.language == language && $0.trigger == trigger
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Picker(model.appStrings.language, selection: $language) {
                    ForEach(model.languageStore.languages, id: \.id) { item in
                        Text(verbatim: item.name).tag(item.id)
                    }
                }
                Section {
                    TextField(
                        de ? "Kürzel, z. B. xhello" : "Shortcut, e.g. xhello",
                        text: $trigger
                    )
                    if duplicate {
                        Text(
                            de
                                ? "Kürzel bereits vergeben"
                                : "Shortcut already in use"
                        ).foregroundStyle(.red)
                    }
                } footer: {
                    Text(
                        de
                            ? "Bis zu 32 Buchstaben, Ziffern oder Unterstriche."
                            : "Up to 32 letters, digits or underscores."
                    )
                }
                Section("Code") {
                    TextEditor(text: $code)
                        .font(.system(.body, design: .monospaced))
                        .frame(minHeight: 180)
                    Text(
                        verbatim: de
                            ? "Tab-Platzhalter: ${1:Name} · Cursor: ${0}"
                            : "Tab stop: ${1:Name} · Cursor: ${0}"
                    )
                    .font(.caption).foregroundStyle(.secondary)
                }
            }
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .navigationTitle("Snippet")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(model.appStrings.cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(de ? "Installieren" : "Install") {
                        library.add(
                            language: language,
                            trigger: trigger,
                            code: code
                        )
                        saved()
                        dismiss()
                    }
                    .disabled(
                        duplicate || trigger.isEmpty || trigger.count > 32
                            || !trigger.allSatisfy {
                                $0.isLetter || $0.isNumber || $0 == "_"
                            }
                            || code.trimmingCharacters(
                                in: .whitespacesAndNewlines
                            ).isEmpty
                    )
                }
            }
        }
    }
}
