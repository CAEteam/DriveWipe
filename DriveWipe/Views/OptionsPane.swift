import SwiftUI

/// Step 2: name, format and security level.
struct OptionsPane: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        Form {
            Section {
                TextField("Name", text: $model.options.name, prompt: Text("Untitled"))
                Picker("Format", selection: $model.options.format) {
                    ForEach(FileSystemFormat.allCases) { format in
                        Text(format.title).tag(format)
                    }
                }
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    if let problem = model.options.nameProblem {
                        Label(problem, systemImage: "exclamationmark.circle.fill")
                            .foregroundStyle(.red)
                    }
                    Text(model.options.format.summary)
                }
                .font(.callout)
                .foregroundStyle(.secondary)
            }

            Section {
                Picker("Security", selection: $model.options.security) {
                    ForEach(EraseSecurity.allCases) { security in
                        securityLabel(security).tag(security)
                    }
                }
                .pickerStyle(.radioGroup)
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    Text(model.options.security.summary)
                    if let drive = model.confirmedDrive ?? model.selectedDrive {
                        Text(estimateNote(for: drive))
                    }
                }
                .font(.callout)
                .foregroundStyle(.secondary)
            }

            Section {
                Label {
                    Text("Flash drives move data around inside themselves, so overwriting can't promise to reach every old copy. For sensitive data, also encrypt the drive when you first set it up.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } icon: {
                    Image(systemName: "info.circle")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .disabled(model.isBusy)
    }

    /// "Zero Fill (1 pass)   About 28 hours"
    private func securityLabel(_ security: EraseSecurity) -> Text {
        guard let drive = model.confirmedDrive ?? model.selectedDrive else { return Text(security.title) }
        let estimate = EraseEstimate.label(security, size: drive.disk.mediaSize, speed: drive.speedEstimate)
        return Text(security.title) + Text("   " + estimate).foregroundStyle(.secondary)
    }

    private func estimateNote(for drive: Drive) -> String {
        let speed = drive.speedEstimate
        let basis = speed.isInformed
            ? "Times assume about \(speed.speedText) for \(speed.basis)."
            : "Times are a rough guess at about \(speed.speedText), because this drive doesn't report its type."
        return basis + " The real speed shows once erasing starts."
    }
}
