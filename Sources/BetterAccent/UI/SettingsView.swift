import SwiftUI

struct SettingsView: View {
    @ObservedObject private var preferences = Preferences.shared
    @ObservedObject private var tableStore = AccentTableStore.shared

    private let presets = PresetLoader.listAvailable()

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Languages").font(.headline)
                Text("Add a language's accents to your table. Once added, they're yours to keep — this only ever adds, it won't remove anything.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                ForEach(presets) { preset in
                    HStack {
                        Text(preset.name)
                        Spacer()
                        if tableStore.table.fullyContains(preset: preset) {
                            Label("Added", systemImage: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                                .font(.caption)
                        } else {
                            Button("Add") {
                                tableStore.merge(preset: preset)
                            }
                        }
                    }
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text("Trigger Method").font(.headline)

                Picker("", selection: $preferences.triggerMode) {
                    ForEach(TriggerMode.allCases) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                Text(preferences.triggerMode.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if preferences.triggerMode == .timing {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Fallback delay")
                                .font(.subheadline)
                            Spacer()
                            Text("\(Int(preferences.fallbackHoldDuration * 1000)) ms")
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Slider(
                            value: $preferences.fallbackHoldDuration,
                            in: 0.03...1.0,
                            minimumValueLabel: Text("30ms").font(.caption2).foregroundStyle(.secondary),
                            maximumValueLabel: Text("1s").font(.caption2).foregroundStyle(.secondary)
                        ) {
                            Text("Fallback delay")
                        }
                    }
                    .padding(.top, 4)

                    Button("Open Keyboard Settings…") {
                        PermissionsChecker.openKeyboardSettings()
                    }
                    .font(.caption)
                }
            }

            Spacer()
        }
        .padding(24)
        .frame(width: 460, height: 400)
    }
}
