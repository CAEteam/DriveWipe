import SwiftUI

struct DriveDetailView: View {
    @Environment(AppModel.self) private var model
    let drive: Drive

    var body: some View {
        @Bindable var model = model

        Form {
            Section {
                DriveHeader(drive: drive)
                LabeledContent("Capacity") {
                    CapacityView(drive: drive)
                }
                LabeledContent("Connection", value: "USB")
                LabeledContent("Partition Map", value: drive.partitionMapText)
                LabeledContent("Volumes", value: volumesText)
                if !drive.disk.isWritable {
                    Label("This drive is read-only. Check for a lock switch on the drive.", systemImage: "lock.fill")
                        .foregroundStyle(.orange)
                }
            }

            Section {
                TextField("Name", text: $model.options.name, prompt: Text("Untitled"))
                Picker("Format", selection: $model.options.format) {
                    ForEach(FileSystemFormat.allCases) { format in
                        Text(format.title).tag(format)
                    }
                }
                Picker("Security", selection: $model.options.security) {
                    ForEach(EraseSecurity.allCases) { security in
                        Text(security.title).tag(security)
                    }
                }
            } header: {
                Text("Erase Options")
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    if let problem = model.options.nameProblem {
                        Label(problem, systemImage: "exclamationmark.circle.fill")
                            .foregroundStyle(.red)
                    }
                    Text(model.options.format.summary)
                    Text(model.options.security.summary)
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
        .safeAreaInset(edge: .bottom, spacing: 0) {
            ActionBar(drive: drive)
        }
    }

    private var volumesText: String {
        drive.volumes.isEmpty ? "None mounted" : drive.volumes.map(\.name).joined(separator: ", ")
    }
}

private struct DriveHeader: View {
    let drive: Drive

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "externaldrive.fill")
                .font(.system(size: 34))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(drive.displayName)
                    .font(.title3.weight(.semibold))
                Text("\(drive.modelText) · \(drive.id)")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

private struct CapacityView: View {
    let drive: Drive

    var body: some View {
        if let used = drive.usedBytes, drive.disk.mediaSize > 0 {
            VStack(alignment: .trailing, spacing: 4) {
                Text(drive.capacityText)
                ProgressView(value: Double(min(used, drive.disk.mediaSize)), total: Double(drive.disk.mediaSize))
                    .frame(width: 160)
                Text("\(ByteCountFormatter.string(fromByteCount: used, countStyle: .file)) used")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
        } else {
            Text(drive.capacityText)
        }
    }
}

private struct ActionBar: View {
    @Environment(AppModel.self) private var model
    let drive: Drive

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            HStack {
                Button {
                    model.ejectSelected()
                } label: {
                    Label("Eject", systemImage: "eject")
                }
                .help("Eject \(drive.displayName) (⌘E)")
                .disabled(!model.canEject)

                if model.isEjecting {
                    ProgressView().controlSize(.small)
                }

                Spacer()

                Button("Erase…", role: .destructive) {
                    model.requestErase()
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .help("Erase \(drive.displayName) (⌘⌫)")
                .disabled(!model.canErase)
            }
            .controlSize(.large)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .background(.bar)
    }
}
