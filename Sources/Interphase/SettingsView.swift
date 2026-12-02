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
                duration("Focus", value: setting(\.focusMinutes))
                Divider().frame(height: 75)
                duration("Short break", value: setting(\.shortBreakMinutes))
                Divider().frame(height: 75)
                duration("Long break", value: setting(\.longBreakMinutes))
            }
            .padding(.bottom, 19)

            Divider()

            preference("Auto-start next interval", isOn: setting(\.autoStartNext))

            Divider()

            preference("Menu bar countdown", isOn: $state.showCountdown)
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
        VStack(spacing: 0) {
            row("Daily focus goal", height: 42) {
                Stepper(
                    "\(state.dailyGoalSessions) \(state.dailyGoalSessions == 1 ? "session" : "sessions")",
                    value: $state.dailyGoalSessions, in: 1...24
                )
                .accessibilityLabel("Daily focus goal")
            }
            Divider()
            preference("Confetti on goal completion", isOn: $state.goalConfetti)
        }
    }

    private func duration(_ title: String, value: Binding<Int>) -> some View {
        let minutes = value.wrappedValue
        return VStack(spacing: 6) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            Text(minutes, format: .number.precision(.integerLength(2...)))
                .font(.system(size: 43, weight: .light))
                .monospacedDigit()
                .tracking(-1.5)
                .accessibilityLabel("\(minutes) minutes")

            HStack(spacing: 5) {
                adjustment(
                    "minus", label: "Decrease \(title.lowercased()) duration",
                    disabled: minutes <= TimerSettings.minuteRange.lowerBound
                ) { value.wrappedValue -= 1 }

                Text("min")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)

                adjustment(
                    "plus", label: "Increase \(title.lowercased()) duration",
                    disabled: minutes >= TimerSettings.minuteRange.upperBound
                ) { value.wrappedValue += 1 }
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    private func adjustment(
        _ symbol: String, label: String, disabled: Bool, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .semibold))
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .foregroundStyle(.secondary)
        .disabled(disabled)
        .help(label)
        .accessibilityLabel(label)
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
