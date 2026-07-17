import AppKit
import SwiftUI

struct EntryEditorView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let entry: PathEntry?
    var draft: AppStore.EntryDraft? = nil

    @State private var name = ""
    @State private var path = ""
    @State private var kind: PathKind = .project
    @State private var tagsText = ""
    @State private var notes = ""

    private var isEditing: Bool { entry != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(store.localization.text(isEditing ? "dialog.edit.entry" : "dialog.add.entry"))
                .font(.title3.weight(.semibold))

            labeled(store.localization.text("field.name")) {
                TextField("", text: $name)
                    .textFieldStyle(.roundedBorder)
            }

            labeled(store.localization.text("field.kind")) {
                Picker("", selection: $kind) {
                    ForEach(PathKind.allCases) { item in
                        Text(store.localization.text(item.displayKey)).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            labeled(store.localization.text("field.path")) {
                HStack {
                    TextField("", text: $path)
                        .textFieldStyle(.roundedBorder)
                    Button(store.localization.text("action.choose.folder")) {
                        chooseFolder()
                    }
                }
            }

            labeled(store.localization.text("field.tags")) {
                TextField("", text: $tagsText)
                    .textFieldStyle(.roundedBorder)
            }

            labeled(store.localization.text("field.notes")) {
                TextEditor(text: $notes)
                    .font(.body)
                    .frame(minHeight: 80)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(Color.secondary.opacity(0.25))
                    )
            }

            HStack {
                Spacer()
                Button(store.localization.text("action.cancel")) {
                    store.clearPendingDraft()
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                Button(store.localization.text("action.save")) { save() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(24)
        .frame(width: 500)
        .onAppear {
            if let entry {
                name = entry.name
                path = entry.path
                kind = entry.kind
                tagsText = entry.tags.joined(separator: ", ")
                notes = entry.notes
            } else if let draft {
                name = draft.name
                path = draft.path
                kind = draft.kind
            } else if let selected = store.data.selectedTag,
                      let kindFromTag = PathKind(rawValue: selected) {
                kind = kindFromTag
            }
        }
    }

    private func labeled<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
            content()
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            path = url.path
            if name.isEmpty {
                name = url.lastPathComponent
            }
        }
    }

    private func save() {
        let tags = tagsText
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && $0 != PathKind.project.rawValue && $0 != PathKind.workspace.rawValue }

        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)

        if var existing = entry {
            existing.name = cleanName
            existing.path = path
            existing.kind = kind
            existing.tags = tags
            existing.notes = notes
            store.updateEntry(existing)
        } else {
            store.addEntry(
                PathEntry(
                    name: cleanName,
                    path: path,
                    kind: kind,
                    tags: tags,
                    notes: notes
                )
            )
        }
        store.clearPendingDraft()
        dismiss()
    }
}
