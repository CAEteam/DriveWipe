import SwiftUI

/// Final check before erasing: a summary, the estimated time, and a checkbox
/// that must be ticked before Erase is enabled.
struct ConfirmEraseView: View {
    let drive: Drive
    let options: EraseOptions
    let onCancel: () -> Void
    let onErase: () -> Void

    @State private var confirmed = false

    private var estimate: String {
        EraseEstimate.label(options.security, size: drive.disk.mediaSize, speed: drive.speedEstimate)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .symbolRenderingMode(.multicolor)
                    .font(.system(size: 34))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Erase “\(drive.displayName)”?")
                        .font(.headline)
                    Text("Everything on this \(drive.capacityText) \(drive.modelText) will be permanently erased.")
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            GroupBox {
                VStack(spacing: 6) {
                    LabeledContent("New name", value: options.volumeName)
                    LabeledContent("Format", value: options.format.title)
                    LabeledContent("Security", value: options.security.title)
                    LabeledContent("Estimated time", value: estimate)
                }
                .padding(4)
            }

            Toggle(isOn: $confirmed) {
                Text("Erase everything on “\(drive.displayName)” (\(drive.capacityText)). This can't be undone.")
                    .fixedSize(horizontal: false, vertical: true)
            }
            .toggleStyle(.checkbox)

            HStack {
                Spacer()
                Button("Cancel", role: .cancel, action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button("Erase", role: .destructive, action: onErase)
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .disabled(!confirmed)
            }
            .controlSize(.large)
        }
        .padding(24)
        .frame(width: 460)
    }
}
