//
//  PlaygroundView.swift
//  Khyra
//
//  Created by Tufan Cakir on 31.07.26.
//

import SwiftUI

/// A temporary project that uses the same editor workspace as saved projects.
///
/// Keeping one workspace implementation prevents Playground features and
/// toolbars from drifting away from the main editor.
struct PlaygroundView: View {
    let draft: SavedProject?
    let aiPlan: AIProjectPlan?
    let template: ProjectTemplate?

    @State private var model: EditorModel
    @State private var didLoadTemplate = false

    init(
        template: ProjectTemplate? = nil,
        aiPlan: AIProjectPlan? = nil,
        draft: SavedProject? = nil
    ) {
        self.draft = draft
        self.aiPlan = aiPlan
        self.template = template
        _model = State(initialValue: EditorModel())
    }

    var body: some View {
        EditorWorkspaceView(model: model)
            .modifier(SessionSaving(model: model, playground: true))
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                loadTemplateIfNeeded()
            }
    }

    private func loadTemplateIfNeeded() {
        guard !didLoadTemplate else { return }
        didLoadTemplate = true

        if let draft {
            model.loadProject(draft)
        } else if let aiPlan {
            model.applyAIProjectPlan(aiPlan, persist: false)
        } else if let template {
            model.createProject(template: template)
        } else {
            model.seedDocumentsIfNeeded()
        }
    }
}

#Preview {
    NavigationStack {
        PlaygroundView()
    }
}
