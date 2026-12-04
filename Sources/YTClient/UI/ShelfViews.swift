import SwiftUI

/// Actions shared by every place a shelf appears: sidebar, Desk, and shelf headers.
struct ShelfMenuItems: View {
    let folder: Folder
    @Environment(AppModel.self) private var model

    var body: some View {
        Button("Edit shelf…") { model.shelfEditor = .edit(folder.id) }
        Button("New subshelf…") { model.shelfEditor = .new(parent: folder.id) }
        Divider()
        Button("Move up") { model.library.reorder(folder.id, by: -1) }
        Button("Move down") { model.library.reorder(folder.id, by: 1) }
        Divider()
        Button("Delete shelf…", role: .destructive) { model.confirmDeleteShelf = folder.id }
    }
}

/// Create or edit a shelf: name, icon, colour, and where it sits. A live spine preview sits on top.
struct ShelfEditorSheet: View {
    let target: ShelfEditTarget

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var symbol = "folder"
    @State private var color: FolderColor = .indigo
    @State private var parent: Folder.ID?

    private var editingID: Folder.ID? {
        if case .edit(let id) = target { return id }
        return nil
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespaces) }

    /// A shelf can't move into itself or its own subshelves, so those are hidden from the location picker.
    private var parentChoices: [Folder] {
        guard let editingID else { return model.library.folders }
        let blocked = model.library.descendantIDs(of: editingID).union([editingID])
        return model.library.folders.filter { !blocked.contains($0.id) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(editingID == nil ? "New shelf" : "Edit shelf")
                .font(.system(.title2, design: .serif).weight(.semibold))

            HStack(spacing: 18) {
                FolderSpine(folder: previewFolder, compact: true)
                    .scaleEffect(0.85)
                    .frame(width: 118, height: 150)
                VStack(alignment: .leading, spacing: 10) {
                    TextField("Shelf name", text: $name)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit(save)
                    colourRow
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Icon").font(.caption.weight(.semibold)).textCase(.uppercase).foregroundStyle(.secondary)
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(36), spacing: 6), count: 8), alignment: .leading, spacing: 6) {
                    ForEach(ShelfSymbols.all, id: \.self) { option in
                        Button {
                            symbol = option
                        } label: {
                            Image(systemName: option)
                                .frame(width: 32, height: 32)
                                .background(option == symbol ? color.swatch.opacity(0.25) : .clear, in: RoundedRectangle(cornerRadius: 8))
                                .overlay {
                                    if option == symbol {
                                        RoundedRectangle(cornerRadius: 8).strokeBorder(color.swatch, lineWidth: 1.5)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text(option))
                        .accessibilityAddTraits(option == symbol ? .isSelected : [])
                    }
                }
            }

            Picker("Inside", selection: $parent) {
                Text("Top level").tag(Folder.ID?.none)
                ForEach(parentChoices) { folder in
                    Text(indent(for: folder) + folder.name).tag(Folder.ID?.some(folder.id))
                }
            }

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button(editingID == nil ? "Create" : "Save", action: save)
                    .buttonStyle(.glassProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(trimmed.isEmpty)
            }
        }
        .padding(24)
        .frame(width: 480)
        .onAppear(perform: load)
    }

    private var colourRow: some View {
        HStack(spacing: 8) {
            ForEach(FolderColor.allCases, id: \.self) { option in
                Circle()
                    .fill(option.swatch)
                    .frame(width: 22, height: 22)
                    .overlay {
                        if option == color {
                            Circle().strokeBorder(.primary, lineWidth: 2).padding(-4)
                        }
                    }
                    .contentShape(Circle())
                    .onTapGesture { color = option }
                    .accessibilityLabel(Text(option.rawValue))
                    .accessibilityAddTraits(option == color ? .isSelected : [])
            }
        }
    }

    private var previewFolder: Folder {
        Folder(name: trimmed.isEmpty ? "Untitled shelf" : trimmed, symbol: symbol, color: color)
    }

    /// Nested shelves appear indented in the picker so the hierarchy is visible at a glance.
    private func indent(for folder: Folder) -> String {
        String(repeating: "    ", count: max(0, model.library.breadcrumb(to: folder.id).count - 1))
    }

    private func load() {
        switch target {
        case .new(let parentID):
            parent = parentID
        case .edit(let id):
            guard let f = model.library.folder(id) else { return }
            name = f.name
            symbol = f.symbol
            color = f.color
            parent = f.parentID
        }
    }

    private func save() {
        guard !trimmed.isEmpty else { return }
        switch target {
        case .new:
            let id = model.library.createFolder(named: trimmed, symbol: symbol, color: color, parentID: parent)
            model.route = .folder(id)
        case .edit(let id):
            model.library.edit(id) { f in
                f.name = trimmed
                f.symbol = symbol
                f.color = color
            }
            model.library.move(id, toParent: parent)
        }
        dismiss()
    }
}

/// Drop target for shelves. Two behaviours share one target:
/// - Dropping straight away places the dragged shelf just before this one (reorder).
/// - Hovering for a moment arms "nest inside" (the spine rings and says so). Dropping then makes
///   the dragged shelf a subshelf of this one. The delay stops quick passes from nesting by accident.
struct ShelfDropTarget: ViewModifier {
    let parent: Folder.ID?
    let before: Folder.ID?
    var nestInto: Folder.ID?

    @Environment(AppModel.self) private var model
    @State private var hovering = false
    @State private var armed = false
    @State private var dwell: Task<Void, Never>?

    static let dwellDelay: Duration = .milliseconds(600)

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .leading) {
                if hovering && !armed {
                    Capsule()
                        .fill(Theme.accent)
                        .frame(width: 4)
                        .offset(x: -8)
                }
            }
            .overlay {
                if armed {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Theme.accent, style: StrokeStyle(lineWidth: 2.5, dash: [7, 4]))
                        .overlay(alignment: .bottom) {
                            Label("Nest inside", systemImage: "arrow.down.right.square")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Theme.accent, in: Capsule())
                                .foregroundStyle(.white)
                                .offset(y: 12)
                        }
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
            }
            .animation(.snappy(duration: 0.2), value: armed)
            .animation(.snappy(duration: 0.15), value: hovering)
            .dropDestination(for: String.self) { items, _ in
                guard let raw = items.first, let id = UUID(uuidString: raw) else { return false }
                if armed, let nestInto {
                    return model.library.place(id, inside: nestInto, before: nil)
                }
                return model.library.place(id, inside: parent, before: before)
            } isTargeted: { isHovering in
                hovering = isHovering
                dwell?.cancel()
                guard isHovering, nestInto != nil else {
                    // Leaving: keep "armed" briefly so a drop that lands as the hover ends still nests.
                    dwell = Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(250))
                        if !Task.isCancelled { armed = false }
                    }
                    return
                }
                dwell = Task { @MainActor in
                    try? await Task.sleep(for: Self.dwellDelay)
                    if !Task.isCancelled { armed = true }
                }
            }
    }
}

extension View {
    /// Makes a shelf draggable, carrying its id.
    func draggableShelf(_ id: Folder.ID) -> some View {
        draggable(id.uuidString)
    }

    /// Accepts shelves dropped here, placing them before `before` inside `parent`.
    func shelfDropTarget(parent: Folder.ID?, before: Folder.ID?, nestInto: Folder.ID? = nil) -> some View {
        modifier(ShelfDropTarget(parent: parent, before: before, nestInto: nestInto))
    }
}
