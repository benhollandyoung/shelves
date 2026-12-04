import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    /// Local to this window, so the editor doesn't also open in the main window.
    @State private var editing: InterestEditTarget?
    @AppStorage("showGoals") private var showGoals = false
    @AppStorage("geminiModel") private var geminiModel = GeminiClient.defaultModel
    @AppStorage("explainLanguageMode") private var explainLanguageMode = ExplainLanguageMode.english
    @AppStorage("targetLanguage") private var targetLanguage = ""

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
                SecureField("Gemini API key", text: $model.geminiKey)
                TextField("Model", text: $geminiModel)
                Picker("Explain in", selection: $explainLanguageMode) {
                    ForEach(ExplainLanguageMode.allCases) { Text($0.label).tag($0) }
                }
                if explainLanguageMode == .target {
                    TextField("Language I'm learning, e.g. French", text: $targetLanguage)
                }
                Text("Used only when you choose Explain on highlighted transcript text. The highlighted words and the two lines either side are sent to Google's Gemini API. Get a key in Google AI Studio. Free-tier limits apply, and Google's terms govern the data.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Explanations")
            }

            Section {
                QuotaReadout()
            } header: {
                Text("Quota")
            } footer: {
                Text("An estimate. This app counts only its own requests, so it can miss use from other apps or keys. Google’s quota page in the Cloud Console is the source of truth.")
                    .font(.caption)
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

            Section {
                Toggle("Show weekly goals", isOn: $showGoals)
            } footer: {
                Text("Adds a Goals this week card to the Desk. Off by default.")
                    .font(.caption)
            }

            if showGoals {
                Section {
                    ForEach(model.interests.enabled) { interest in
                        GoalRow(interest: interest)
                    }
                    if model.interests.enabled.isEmpty {
                        Text("Turn on an interest to set a goal for it.")
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Weekly goals")
                } footer: {
                    Text("Minutes of watching per week for each interest. 0 means no goal.")
                        .font(.caption)
                }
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

/// Estimated quota for today. Refreshes every few seconds while Settings is open.
private struct QuotaReadout: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        TimelineView(.periodic(from: .now, by: 5)) { context in
            let used = model.quota.used(on: context.date)
            let limit = QuotaCost.dailyLimit
            VStack(alignment: .leading, spacing: 6) {
                Text("Used today (estimate): \(used.formatted()) of \(limit.formatted()) units")
                    .monospacedDigit()
                ProgressView(value: Double(min(used, limit)), total: Double(limit))
                    .tint(Theme.accent)
                Text("\(model.quota.remaining(on: context.date).formatted()) left today")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct GoalRow: View {
    let interest: Interest
    @Environment(AppModel.self) private var model

    var body: some View {
        let binding = Binding(
            get: { model.goals.minutes(for: interest.id) },
            set: { model.goals.set($0, for: interest.id) }
        )
        Stepper(value: binding, in: GoalMath.goalRange, step: GoalMath.goalStep) {
            HStack {
                Text(interest.label)
                Spacer()
                Text(binding.wrappedValue == 0 ? "No goal" : "\(GoalMath.formatMinutes(binding.wrappedValue)) a week")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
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
