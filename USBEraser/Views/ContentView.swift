import SwiftUI

/// Three steps side by side: 1 Drive → 2 Options → 3 Erase.
/// Steps 2 and 3 stay inactive until a drive is confirmed in step 1.
struct ContentView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        Group {
            if let error = model.monitor.loadError {
                ContentUnavailableView {
                    Label("Can't Check the Startup Disk", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(error)
                } actions: {
                    Button("Try Again") { model.refresh() }
                }
            } else {
                HStack(spacing: 0) {
                    StepPane(number: 1, title: "Drive", isActive: true) {
                        DrivePane()
                    }
                    Divider()
                    StepPane(number: 2, title: "Options", isActive: model.isDriveConfirmed,
                             inactiveHint: "Choose a drive first.") {
                        OptionsPane()
                    }
                    Divider()
                    StepPane(number: 3, title: "Erase & Eject", isActive: model.isDriveConfirmed,
                             inactiveHint: "Choose a drive first.") {
                        ErasePane()
                    }
                }
            }
        }
        .frame(minWidth: 960, minHeight: 540)
        .navigationTitle("USB Eraser")
        .sheet(isPresented: $model.isConfirmingErase) {
            if let drive = model.confirmedDrive {
                ConfirmEraseView(drive: drive, options: model.options) {
                    model.isConfirmingErase = false
                } onErase: {
                    model.confirmErase(of: drive)
                }
            }
        }
        .alert(item: $model.alert) { alert in
            Alert(title: Text(alert.title), message: Text(alert.message))
        }
        .onChange(of: model.drives) { model.drivesDidChange() }
    }
}

/// A numbered column. When inactive it is dimmed and can't be used.
struct StepPane<Content: View>: View {
    let number: Int
    let title: String
    let isActive: Bool
    var inactiveHint: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "\(number).circle.fill")
                    .font(.title2)
                    .foregroundStyle(isActive ? Color.accentColor : Color.secondary)
                Text(title)
                    .font(.title3.weight(.semibold))
                Spacer()
                if !isActive, let inactiveHint {
                    Text(inactiveHint)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 8)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            content
                .disabled(!isActive)
                .opacity(isActive ? 1 : 0.4)
                .accessibilityHidden(!isActive)
        }
        .frame(minWidth: 300, maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

#Preview {
    ContentView()
        .environment(AppModel())
}
