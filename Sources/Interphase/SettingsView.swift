import AppKit
import InterphaseCore
import KeyboardShortcuts
import SwiftUI

struct SettingsView: View {
    private enum Pane: String, CaseIterable {
        case timer = "Timer"
        case sound = "Sound"
        case keys = "Keys"
        case beta = "Beta"
    }

    @Bindable var state: InterphaseState
    @State private var pane: Pane = .timer

    var body: some View {
        VStack(spacing: 32) {
            Picker("Settings section", selection: $pane) {
                ForEach(Pane.allCases, id: \.self) { pane in
                    Text(pane.rawValue).tag(pane)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.large)
            .frame(width: 294)

            Group {
                switch pane {
                case .timer: timerSettings
                case .sound: soundSettings
                case .keys: shortcutSettings
                case .beta: betaSettings
                }
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 34)
        .padding(.top, 26)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var timerSettings: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                DurationEditor(title: "Focus", minutes: setting(\.focusMinutes))
                Divider().frame(height: 75)
                DurationEditor(title: "Short break", minutes: setting(\.shortBreakMinutes))
                Divider().frame(height: 75)
                DurationEditor(title: "Long break", minutes: setting(\.longBreakMinutes))
            }
            .padding(.bottom, 19)

            Divider()

            preference("Auto-start next interval", isOn: setting(\.autoStartNext))

            Divider()

            preference("Menu bar countdown", isOn: $state.showCountdown)

            Divider()

            row("Glass clarity", height: 42) {
                Slider(value: $state.timerGlassClarity, in: 0...1, step: 0.25) {
                    Text("Glass clarity")
                } tick: { SliderTick($0) }
                .labelsHidden()
                .controlSize(.small)
                .tint(.gray)
                .frame(width: 142)
                .help("Adjust how much of the background shows through the timer")
                .accessibilityValue(state.timerGlassClarity.formatted(.percent.precision(.fractionLength(0))))
            }
        }
    }

    private var soundSettings: some View {
        VStack(spacing: 0) {
            sound("Focus ends", selection: $state.focusChime)
            Divider()
            sound("Break ends", selection: $state.breakChime)
        }
    }

    private var shortcutSettings: some View {
        VStack(spacing: 0) {
            shortcut("Start / Pause", name: .toggleTimer)
            Divider()
            shortcut("Show Timer", name: .showTimer)
            Divider()
            shortcut("Show Activity", name: .showActivity)
        }
    }

    private var betaSettings: some View {
        let goal = state.dailyGoalSessions
        let goalLabel = goal == 0 ? "Off" : "\(goal.formatted()) \(goal == 1 ? "session" : "sessions")"
        return VStack(spacing: 0) {
            row("Daily focus goal", height: 42) {
                Stepper(goalLabel, value: $state.dailyGoalSessions, in: InterphaseState.dailyGoalRange)
                    .accessibilityLabel("Daily focus goal")
                    .accessibilityValue(goalLabel)
            }
            Divider()
            preference("Confetti on goal completion", isOn: $state.goalConfetti)
                .disabled(state.dailyGoalSessions == 0)
        }
    }

    private func preference(_ title: String, isOn: Binding<Bool>) -> some View {
        row(title, height: 42) {
            Toggle(title, isOn: isOn)
                .toggleStyle(.switch)
                .labelsHidden()
                .tint(.gray)
                .accessibilityLabel(title)
        }
    }

    private func sound(_ title: String, selection: Binding<Chime>) -> some View {
        row(title) {
            Picker(title, selection: selection) {
                ForEach(Chime.allCases) { chime in Text(chime.rawValue).tag(chime) }
            }
            .labelsHidden()
            .accessibilityLabel(title)
            .frame(width: 95)

            Button {
                state.play(selection.wrappedValue)
            } label: {
                Image(systemName: "speaker.wave.2")
                    .font(.system(size: 12))
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .disabled(selection.wrappedValue == .off)
            .help("Preview sound")
            .accessibilityLabel("Preview \(title.lowercased()) sound")
        }
    }

    private func shortcut(_ title: String, name: KeyboardShortcuts.Name) -> some View {
        row(title) {
            KeyboardShortcuts.Recorder(for: name)
                .frame(width: 126)
                .accessibilityLabel(title)
        }
    }

    private func row<Control: View>(
        _ title: String, height: CGFloat = 56, @ViewBuilder control: () -> Control
    ) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 13))
                .accessibilityHidden(true)
            Spacer()
            control()
        }
        .frame(height: height)
    }

    private func setting<Value>(_ keyPath: WritableKeyPath<TimerSettings, Value>) -> Binding<Value> {
        Binding(
            get: { state.engine.settings[keyPath: keyPath] },
            set: { state.changeSettings(keyPath, to: $0) }
        )
    }
}

private struct DurationEditor: View {
    let title: String
    @Binding var minutes: Int
    @Environment(\.appearsActive) private var appearsActive
    @State private var draft: String?
    @FocusState private var isEditing: Bool

    private var validDraft: Int? {
        guard let digits = draft?.trimmingCharacters(in: .whitespacesAndNewlines), !digits.isEmpty,
              digits.unicodeScalars.allSatisfy(CharacterSet.decimalDigits.contains),
              let value = try? Int(digits, format: .number, lenient: false),
              TimerSettings.minuteRange.contains(value) else { return nil }
        return value
    }

    var body: some View {
        VStack(spacing: 6) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            TextField("\(title) minutes", text: Binding(
                get: { draft ?? minutes.formatted(.number.precision(.integerLength(2...))) },
                set: { draft = $0 }
            ))
            .textFieldStyle(.plain)
            .font(.system(size: 43, weight: .light))
            .monospacedDigit()
            .multilineTextAlignment(.center)
            .padding(.horizontal, 3)
            .frame(width: 100, height: 52)
            .background(.primary.opacity(isEditing ? 0.07 : 0), in: .rect(cornerRadius: 8))
            .focused($isEditing)
            .help("Enter \(title.lowercased()) minutes (1–120)")
            .onSubmit {
                commit()
                isEditing = false
            }
            .onChange(of: isEditing) { _, focused in
                if focused {
                    DispatchQueue.main.async {
                        if isEditing, let editor = NSApp.keyWindow?.firstResponder as? NSTextView,
                           editor.isFieldEditor {
                            editor.selectAll(nil)
                        }
                    }
                } else {
                    commit()
                }
            }
            .onExitCommand {
                draft = nil
                isEditing = false
            }
            .onChange(of: appearsActive) { _, active in
                if !active, isEditing {
                    commit()
                    isEditing = false
                }
            }
            .onDisappear(perform: commit)

            HStack(spacing: 5) {
                adjustment("minus", label: "Decrease \(title.lowercased()) duration", by: -1)
                Text("min")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                adjustment("plus", label: "Increase \(title.lowercased()) duration", by: 1)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    private func commit() {
        if let validDraft, validDraft != minutes { minutes = validDraft }
        draft = nil
    }

    private func adjustment(_ symbol: String, label: String, by amount: Int) -> some View {
        Button {
            let adjusted = (validDraft ?? minutes) + amount
            draft = nil
            isEditing = false
            if TimerSettings.minuteRange.contains(adjusted) { minutes = adjusted }
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .semibold))
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .foregroundStyle(.secondary)
        .disabled(!TimerSettings.minuteRange.contains((validDraft ?? minutes) + amount))
        .help(label)
        .accessibilityLabel(label)
    }
}
