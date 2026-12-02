import InterphaseCore
import SwiftUI

struct DaySessionsEditor: View {
    struct Day: Identifiable {
        let date: Date
        let sessions: [FocusSession]
        var id: Date { date }
    }

    let day: Day
    let removeSessions: (Set<UUID>) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var markedForRemoval: Set<UUID> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(day.date.formatted(date: .complete, time: .omitted))
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            List(day.sessions.sorted { $0.finishedAt < $1.finishedAt }) { session in
                sessionRow(session)
            }
            .listStyle(.bordered)
            .frame(height: min(260, max(96, CGFloat(day.sessions.count) * 34 + 14)))

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Save") {
                    removeSessions(markedForRemoval)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(markedForRemoval.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 378)
    }

    private func sessionRow(_ session: FocusSession) -> some View {
        let time = session.finishedAt.formatted(date: .omitted, time: .shortened)
        let marked = markedForRemoval.contains(session.id)

        return HStack {
            Text(time)
                .strikethrough(marked)
                .foregroundStyle(marked ? .secondary : .primary)
            Spacer()
            Text(Duration.seconds(session.durationSeconds).formatted(
                .units(allowed: [.hours, .minutes, .seconds], width: .abbreviated)
            ))
            .foregroundStyle(.secondary)
            .strikethrough(marked)
            Button {
                if marked {
                    markedForRemoval.remove(session.id)
                } else {
                    markedForRemoval.insert(session.id)
                }
            } label: {
                Image(systemName: marked ? "arrow.uturn.backward" : "minus.circle")
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.borderless)
            .help(marked ? "Keep session" : "Remove session")
            .accessibilityLabel(marked ? "Keep \(time) session" : "Remove \(time) session")
        }
    }
}
