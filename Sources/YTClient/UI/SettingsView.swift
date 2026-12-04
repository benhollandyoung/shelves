import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    /// Local to this window, so the editor doesn't also open in the main window.
    @State private var editing: InterestEditTarget?

    var body: some View {
        @Bindable var model = model
        Form {
            Section {
                SecureField("YouTube Data API v3 key", text: $model.apiKey)
                Text("Free from Google Cloud Console. Enable “YouTube Data API v3”. Each search costs 100 of the 10,000 daily units. Repeat searches come from cache.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Search")
            }

            Section {
                ForEach(model.interests.interests) { interest in
                    InterestRow(interest: interest) { editing = .edit(interest.id) }
                }
                HStack {
                    Button {
                        editing = .new
                    } label: {
                        Label("New interest", systemImage: "plus")
                    }
                    Spacer()
                    Button("Reset to defaults") { model.interests = .seed }
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Interests")
            } footer: {
                Text("Results that match an interest rank first, and the weekly review breaks your time down by interest. A video matches by a keyword in its title or channel, or by its channel being on an interest’s list.")
                    .font(.caption)
            }
        }
        .formStyle(.grouped)
        .frame(width: 560, height: 680)
        .sheet(item: $editing) { target in
            InterestEditorSheet(target: target)
                .environment(model)
        }
    }
}

private struct InterestRow: View {
    let interest: Interest
    let onEdit: () -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Toggle("", isOn: Binding(
                get: { interest.enabled },
                set: { on in
                    var updated = interest
                    updated.enabled = on
                    model.interests.upsert(updated)
                }
            ))
            .labelsHidden()
            .toggleStyle(.switch)

            Button(action: onEdit) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(interest.label).foregroundStyle(.primary)
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            .buttonStyle(.plain)
            Spacer()
        }
        .contextMenu {
            Button("Edit…", action: onEdit)
            Button("Delete", role: .destructive) { model.interests.remove(interest.id) }
        }
    }

    private var detail: String {
        var parts = [interest.keywords.joined(separator: ", ")]
        if !interest.channels.isEmpty {
            parts.append("Channels: " + interest.channels.joined(separator: ", "))
        }
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

/// Create or edit an interest: its name, the keywords that match it, the channels that always count,
/// how strongly it ranks, and the search it starts from on the Desk.
struct InterestEditorSheet: View {
    let target: InterestEditTarget

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var label = ""
    @State private var keywords = ""
    @State private var starter = ""
    @State private var weight = 0.7
    @State private var channels: [String] = []
    @State private var newChannel = ""
    @State private var id = UUID().uuidString.lowercased()

    private var trimmedLabel: String { label.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(isNew ? "New interest" : "Edit interest")
                .font(Theme.titleFont(22))

            TextField("Name, e.g. Stoic philosophy", text: $label)
                .textFieldStyle(.roundedBorder)

            VStack(alignment: .leading, spacing: 4) {
                Text("Keywords").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                TextField("comma separated: stoic, marcus aurelius, epictetus", text: $keywords)
                    .textFieldStyle(.roundedBorder)
                Text("A video matches when one of these appears as a whole word in its title or channel.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Channels").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Text("Any video from these channels counts for this interest, whatever its title.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ForEach(channels, id: \.self) { channel in
                    HStack {
                        Image(systemName: "person.crop.rectangle")
                            .foregroundStyle(.secondary)
                        Text(channel)
                        Spacer()
                        Button(role: .destructive) {
                            channels.removeAll { $0 == channel }
                        } label: {
                            Image(systemName: "minus.circle")
                        }
                        .buttonStyle(.plain)
                        .help("Remove channel")
                    }
                }
                HStack {
                    TextField("Channel name, as shown under a video", text: $newChannel)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit(addChannel)
                    Button("Add", action: addChannel)
                        .disabled(newChannel.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Priority").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Slider(value: $weight, in: 0.3...1.0, step: 0.05) {
                    Text("Priority")
                } minimumValueLabel: {
                    Text("Low").font(.caption)
                } maximumValueLabel: {
                    Text("High").font(.caption)
                }
            }

            TextField("Starter search, shown on the Desk", text: $starter)
                .textFieldStyle(.roundedBorder)

            HStack {
                if !isNew {
                    Button("Delete", role: .destructive) {
                        model.interests.remove(id)
                        dismiss()
                    }
                }
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Save", action: save)
                    .buttonStyle(.glassProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(trimmedLabel.isEmpty)
            }
        }
        .padding(24)
        .frame(width: 520)
        .onAppear(perform: load)
    }

    private var isNew: Bool {
        if case .new = target { return true }
        return false
    }

    private func load() {
        guard case .edit(let existing) = target, let interest = model.interests.interests.first(where: { $0.id == existing }) else { return }
        id = interest.id
        label = interest.label
        keywords = interest.keywords.joined(separator: ", ")
        starter = interest.starterQuery
        weight = interest.weight
        channels = interest.channels
    }

    private func addChannel() {
        let name = newChannel.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, !channels.contains(where: { InterestProfile.sameChannel($0, name) }) else {
            newChannel = ""
            return
        }
        channels.append(name)
        newChannel = ""
    }

    private func save() {
        guard !trimmedLabel.isEmpty else { return }
        let interest = Interest(
            id: id,
            label: trimmedLabel,
            keywords: Interest.parseList(keywords),
            weight: weight,
            starterQuery: starter.trimmingCharacters(in: .whitespaces).isEmpty ? trimmedLabel : starter,
            enabled: model.interests.interests.first { $0.id == id }?.enabled ?? true,
            channels: channels
        )
        model.interests.upsert(interest)
        dismiss()
    }
}
