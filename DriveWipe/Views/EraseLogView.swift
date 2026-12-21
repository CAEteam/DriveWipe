import AppKit
import SwiftUI

/// The erase's log: every diskutil command and message, progress once a
/// minute, and any problems. Also saved to ~/Library/Logs/Drive Wipe/.
struct EraseLogView: View {
    let job: EraseJob
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Erase Log").font(.headline)
                Spacer()
                Text(job.drive.displayName).foregroundStyle(.secondary)
            }

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 3) {
                        ForEach(job.log) { entry in
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Text(entry.date.formatted(date: .omitted, time: .standard))
                                    .foregroundStyle(.secondary)
                                Text(entry.text)
                                    .foregroundStyle(entry.isProblem ? Color.red : Color.primary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .id(entry.id)
                        }
                    }
                    .font(.system(.callout, design: .monospaced))
                    .textSelection(.enabled)
                    .padding(10)
                }
                .background(Color(nsColor: .textBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.separator))
                .onAppear { proxy.scrollTo(job.log.last?.id, anchor: .bottom) }
                .onChange(of: job.log.count) { proxy.scrollTo(job.log.last?.id, anchor: .bottom) }
            }

            if let url = job.logFileURL {
                Text("Saved to \(url.path(percentEncoded: false).replacingOccurrences(of: NSHomeDirectory(), with: "~"))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }

            HStack {
                Button("Copy Log") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(job.logText, forType: .string)
                }
                if let url = job.logFileURL {
                    Button("Show in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    }
                }
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 640, height: 440)
    }
}
