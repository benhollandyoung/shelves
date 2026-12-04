import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model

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
                ForEach(model.interests.interests.indices, id: \.self) { i in
                    Toggle(isOn: Binding(
                        get: { model.interests.interests[i].enabled },
                        set: { model.interests.interests[i].enabled = $0 }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(model.interests.interests[i].label)
                            Text(model.interests.interests[i].keywords.joined(separator: " · "))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }
                Button("Reset to defaults") { model.interests = .seed }
            } header: {
                Text("Interests")
            } footer: {
                Text("Results that match these topics rank first. Each topic is a name and a list of keywords, stored on this Mac.")
                    .font(.caption)
            }
        }
        .formStyle(.grouped)
        .frame(width: 520, height: 640)
    }
}
