import SwiftUI
import Charts

/// Weekly review: how much you watched, how much of it matched your interests, and what to do next week.
struct ReviewView: View {
    @Environment(AppModel.self) private var model
    @State private var weekOffset = 0
    @State private var reflection = ""

    private var weekDate: Date {
        Calendar.current.date(byAdding: .weekOfYear, value: weekOffset, to: Date()) ?? Date()
    }

    private var weekKey: String { WeeklyReview.weekKey(containing: weekDate) }

    var body: some View {
        let review = model.review(containing: weekDate)
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                header(review)
                stats(review)
                chart(review)
                if !review.folderTotals.isEmpty { breakdown("By shelf", totals: review.folderTotals, total: review.totalSeconds) }
                if !review.interestTotals.isEmpty { breakdown("By interest", totals: review.interestTotals, total: review.totalSeconds) }
                suggestions(review)
                reflectionBox
            }
            .padding(.horizontal, 44)
            .padding(.vertical, 36)
            .frame(maxWidth: 920, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .onAppear { reflection = model.viewing.data.reflections[weekKey] ?? "" }
        .onChange(of: weekOffset) { _, _ in
            reflection = model.viewing.data.reflections[weekKey] ?? ""
        }
        .onChange(of: reflection) { _, text in
            model.viewing.setReflection(text, forWeek: weekKey)
        }
    }

    private func header(_ review: WeeklyReview) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Weekly review")
                    .font(.caption.weight(.semibold))
                    .textCase(.uppercase)
                    .foregroundStyle(.secondary)
                Text(weekTitle(review.weekStart))
                    .font(Theme.titleFont(34))
            }
            Spacer()
            Button { weekOffset -= 1 } label: { Image(systemName: "chevron.left") }
                .help("Previous week")
            Button { weekOffset += 1 } label: { Image(systemName: "chevron.right") }
                .disabled(weekOffset >= 0)
                .help("Next week")
            if weekOffset != 0 {
                Button("This week") { weekOffset = 0 }
            }
        }
        .buttonStyle(.glass)
    }

    private func stats(_ review: WeeklyReview) -> some View {
        HStack(spacing: 16) {
            StatTile(title: "Watched", value: formatMinutes(review.totalSeconds), detail: "all shelves and search")
            StatTile(title: "On your interests", value: "\(Int(review.interestCoverage * 100))%", detail: "of watch time", tint: Theme.accent)
            StatTile(title: "Active days", value: "\(review.activeDays)", detail: review.activeDays == 1 ? "day" : "days")
        }
    }

    private func chart(_ review: WeeklyReview) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Each day").font(.headline)
            Chart(review.days) { day in
                BarMark(x: .value("Day", day.day, unit: .day), y: .value("Minutes", day.seconds / 60))
                    .foregroundStyle(Theme.accent)
                    .cornerRadius(4)
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .day)) { _ in
                    AxisValueLabel(format: .dateTime.weekday(.abbreviated))
                }
            }
            .chartYAxisLabel("minutes")
            .frame(height: 200)
        }
        .padding(20)
        .background(.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    /// Bars for one breakdown. Used for shelves and for interests, so both read the same way.
    private func breakdown(_ title: String, totals: [FolderTotal], total: Int) -> some View {
        let maxSeconds = max(1, totals.map(\.seconds).max() ?? 1)
        return VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            ForEach(totals) { item in
                HStack(spacing: 12) {
                    Text(item.name).frame(width: 220, alignment: .leading).lineLimit(1)
                    GeometryReader { proxy in
                        Capsule()
                            .fill(item.name == "Unmatched" ? Color.secondary.opacity(0.4) : Theme.accent.opacity(0.7))
                            .frame(width: proxy.size.width * CGFloat(item.seconds) / CGFloat(maxSeconds))
                    }
                    .frame(height: 8)
                    Text(formatMinutes(item.seconds))
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 56, alignment: .trailing)
                    Text(total == 0 ? "" : "\(Int(Double(item.seconds) / Double(total) * 100))%")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.tertiary)
                        .frame(width: 36, alignment: .trailing)
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func suggestions(_ review: WeeklyReview) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("For next week").font(.headline)
            ForEach(review.suggestions, id: \.self) { line in
                Label(line, systemImage: "arrow.forward.circle")
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.primary)
            }
        }
    }

    private var reflectionBox: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("What did you take away?").font(.headline)
            TextEditor(text: $reflection)
                .font(.system(.body, design: .serif))
                .scrollContentBackground(.hidden)
                .frame(minHeight: 110)
                .padding(12)
                .glassEffect(.regular, in: .rect(cornerRadius: 14))
        }
    }

    private func weekTitle(_ start: Date) -> String {
        "Week of " + start.formatted(.dateTime.day().month(.wide))
    }
}

struct StatTile: View {
    let title: String
    let value: String
    let detail: String
    var tint: Color = .primary

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption.weight(.semibold)).textCase(.uppercase).foregroundStyle(.secondary)
            Text(value).font(.system(size: 28, weight: .semibold, design: .rounded)).foregroundStyle(tint).monospacedDigit()
            Text(detail).font(.caption).foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
