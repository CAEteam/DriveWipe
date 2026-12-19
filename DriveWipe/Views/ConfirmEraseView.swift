import SwiftUI

/// Final check before erasing: the user types the drive's name.
struct ConfirmEraseView: View {
    let drive: Drive
    let options: EraseOptions
    let onCancel: () -> Void
    let onErase: () -> Void

    @State private var typedName = ""
    @FocusState private var fieldFocused: Bool

    private var nameMatches: Bool {
        typedName.trimmingCharacters(in: .whitespaces)
            .caseInsensitiveCompare(drive.displayName) == .orderedSame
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
                    Text("Everything on this \(drive.capacityText) \(drive.modelText) will be permanently erased. This can't be undone.")
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            GroupBox {
                VStack(spacing: 6) {
                    LabeledContent("New name", value: options.volumeName)
                    LabeledContent("Format", value: options.format.title)
                    LabeledContent("Security", value: options.security.title)
                }
                .padding(4)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("To confirm, type “\(drive.displayName)”.")
                    .font(.callout)
                TextField(drive.displayName, text: $typedName)
                    .textFieldStyle(.roundedBorder)
                    .focused($fieldFocused)
                    .onSubmit { if nameMatches { onErase() } }
                    .accessibilityLabel("Drive name")
            }

            HStack {
                Spacer()
                Button("Cancel", role: .cancel, action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button("Erase", role: .destructive, action: onErase)
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .disabled(!nameMatches)
            }
            .controlSize(.large)
        }
        .padding(24)
        .frame(width: 440)
        .onAppear { fieldFocused = true }
    }
}
