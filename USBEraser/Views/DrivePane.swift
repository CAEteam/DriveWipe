import SwiftUI

/// Step 1: pick a plugged-in USB drive and confirm it.
struct DrivePane: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        VStack(alignment: .leading, spacing: 14) {
            if model.drives.isEmpty {
                Group {
                    if let ejected = model.lastEjectedName {
                        ContentUnavailableView {
                            Label("“\(ejected)” Was Ejected", systemImage: "checkmark.circle")
                        } description: {
                            Text("It's safe to unplug. Connect another USB drive to erase it.")
                        }
                    } else {
                        ContentUnavailableView {
                            Label("Connect a USB Drive", systemImage: "externaldrive.badge.plus")
                        } description: {
                            Text("Plug in the drive you want to erase. Internal disks are never shown.")
                        }
                    }
                }
                .frame(maxHeight: .infinity)
            } else {
                if let ejected = model.lastEjectedName {
                    Label(
                        "“\(ejected)” was ejected. It's safe to unplug.", systemImage: "checkmark.circle.fill"
                    )
                    .font(.callout)
                    .foregroundStyle(.green)
                }
                List(model.drives, selection: $model.selectedID) { drive in
                    DriveRow(drive: drive)
                        .tag(drive.id)
                }
                .listStyle(.bordered)
                .frame(height: min(CGFloat(model.drives.count) * 46 + 8, 150))
                .disabled(model.confirmedDriveID != nil || model.isBusy)

                if let drive = model.selectedDrive {
                    DriveInfo(drive: drive)
                }

                Spacer(minLength: 0)

                if model.confirmedDriveID != nil {
                    Label("Drive selected. Choose options, then erase.", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .font(.callout)
                }

                HStack {
                    Spacer()

                    if model.confirmedDriveID == nil {
                        Button("Use This Drive") { model.confirmSelectedDrive() }
                            .buttonStyle(.borderedProminent)
                            .keyboardShortcut(.defaultAction)
                            .disabled(!model.canConfirmDrive)
                    } else {
                        Button("Change Drive") { model.changeDrive() }
                            .disabled(model.isBusy)
                    }
                }
                .controlSize(.large)
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 20)
    }
}

private struct DriveRow: View {
    let drive: Drive

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "externaldrive.fill")
                .font(.title2)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(drive.displayName).fontWeight(.medium)
                Text("\(drive.capacityText) · \(drive.modelText)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

private struct DriveInfo: View {
    let drive: Drive

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 6) {
                row("Model", drive.modelText)
                row("Capacity", capacityText)
                row("Connection", "USB")
                row("Partition Map", drive.partitionMapText)
                row(
                    "Volumes",
                    drive.volumes.isEmpty ? "None mounted" : drive.volumes.map(\.name).joined(separator: ", ")
                )
                row("Device", drive.id)
            }
            .font(.callout)

            if let used = drive.usedBytes, drive.disk.mediaSize > 0 {
                ProgressView(
                    value: Double(min(used, drive.disk.mediaSize)), total: Double(drive.disk.mediaSize)
                )
                .accessibilityLabel("Space used")
            }

            if !drive.disk.isWritable {
                Label(
                    "This drive is read-only. Check for a lock switch on the drive.", systemImage: "lock.fill"
                )
                .font(.callout)
                .foregroundStyle(.orange)
            }
        }
    }

    private var capacityText: String {
        guard let used = drive.usedBytes else { return drive.capacityText }
        return
            "\(drive.capacityText) (\(ByteCountFormatter.string(fromByteCount: used, countStyle: .file)) used)"
    }

    private func row(_ label: String, _ value: String) -> some View {
        GridRow {
            Text(label)
                .foregroundStyle(.secondary)
                .gridColumnAlignment(.trailing)
            Text(value)
                .textSelection(.enabled)
                .lineLimit(2)
        }
    }
}
