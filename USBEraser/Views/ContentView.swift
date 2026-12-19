import SwiftUI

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
            } else if let drive = model.selectedDrive {
                DriveDetailView(drive: drive)
            } else {
                ContentUnavailableView {
                    Label("Connect a USB Drive", systemImage: "externaldrive.badge.plus")
                } description: {
                    Text("Plug in the USB drive you want to erase. Internal disks are never shown.")
                }
            }
        }
        .frame(minWidth: 480, minHeight: 560)
        .navigationTitle("USB Eraser")
        .toolbar {
            ToolbarItem(placement: .principal) {
                if !model.drives.isEmpty {
                    DrivePicker()
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    model.refresh()
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .help("Look for drives again")
                .disabled(model.isBusy)
            }
        }
        .sheet(isPresented: $model.isConfirmingErase) {
            if let drive = model.selectedDrive {
                ConfirmEraseView(drive: drive, options: model.options) {
                    model.isConfirmingErase = false
                } onErase: {
                    model.confirmErase(of: drive)
                }
            }
        }
        .sheet(item: $model.job) { job in
            EraseProgressView(job: job)
                .interactiveDismissDisabled()
        }
        .alert(item: $model.alert) { alert in
            Alert(title: Text(alert.title), message: Text(alert.message))
        }
        .onChange(of: model.drives) {
            // Keep the selection valid when drives come and go.
            if !model.drives.contains(where: { $0.id == model.selectedID }) {
                model.selectedID = model.drives.first?.id
            }
        }
    }
}

private struct DrivePicker: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Picker("Drive", selection: Binding(
            get: { model.selectedDrive?.id ?? "" },
            set: { model.selectedID = $0 }
        )) {
            ForEach(model.drives) { drive in
                Label("\(drive.displayName) — \(drive.capacityText)", systemImage: "externaldrive")
                    .tag(drive.id)
            }
        }
        .pickerStyle(.menu)
        .labelsHidden()
        .fixedSize()
        .help("Choose a USB drive")
        .disabled(model.isBusy)
    }
}

#Preview {
    ContentView()
        .environment(AppModel())
}
