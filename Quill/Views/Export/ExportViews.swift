import SwiftUI
import SwiftData
import UniformTypeIdentifiers

// MARK: - UTType for .quill

extension UTType {
    static let quillBundle = UTType(exportedAs: "com.quill.campaign", conformingTo: .package)
}

// MARK: - Export View

struct ExportCampaignView: View {
    let campaign: Campaign
    @Environment(\.dismiss) private var dismiss
    @State private var isExporting = false
    @State private var exportResult: ExportResult?

    enum ExportResult {
        case success(URL)
        case failure(String)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 48))
                    .foregroundStyle(.accent)

                Text("Export \(campaign.name)")
                    .font(.title2.weight(.semibold))

                VStack(alignment: .leading, spacing: 8) {
                    LabeledContent("Entities", value: "\(campaign.allEntityInstances.count)")
                    LabeledContent("Events", value: "\(campaign.allEvents.count)")
                    LabeledContent("Clocks", value: "\(campaign.allClocks.count)")
                    LabeledContent("Trait Groups", value: "\(campaign.allTraitGroups.count)")
                    LabeledContent("Entity Types", value: "\(campaign.allEntityTypes.count)")
                    LabeledContent("Mechanics", value: "\(campaign.allMechanics.count)")
                }
                .padding()
                .frame(maxWidth: 300)
                .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 12))

                Text("Exports as a .quill bundle containing all campaign data in human-readable JSON.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 300)

                if isExporting {
                    ProgressView("Exporting...")
                }

                if let result = exportResult {
                    switch result {
                    case .success:
                        Label("Export saved", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    case .failure(let error):
                        Label(error, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.red)
                            .font(.caption)
                    }
                }

                Spacer()

                Button {
                    exportCampaign()
                } label: {
                    Label("Export", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.borderedProminent)
                .disabled(isExporting)
                .padding(.horizontal)
            }
            .padding()
            .navigationTitle("Export")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 400, minHeight: 400)
        #endif
    }

    private func exportCampaign() {
        isExporting = true
        do {
            let tempDir = FileManager.default.temporaryDirectory
            let url = try QuillBundle.exportCampaign(campaign, to: tempDir)
            exportResult = .success(url)

            // On macOS, open in Finder; on iOS, we'd use a share sheet
            #if os(macOS)
            NSWorkspace.shared.activateFileViewerSelecting([url])
            #endif
        } catch {
            exportResult = .failure(error.localizedDescription)
        }
        isExporting = false
    }
}

// MARK: - Import Button / Trigger

struct ImportCampaignButton: View {
    @Environment(\.modelContext) private var modelContext
    @State private var showingFilePicker = false
    @State private var importError: String?

    var body: some View {
        Button {
            showingFilePicker = true
        } label: {
            Label("Import Campaign", systemImage: "square.and.arrow.down")
        }
        .fileImporter(
            isPresented: $showingFilePicker,
            allowedContentTypes: [.quillBundle, .folder],
            allowsMultipleSelection: false
        ) { result in
            handleImport(result)
        }
        .alert("Import Failed", isPresented: .constant(importError != nil)) {
            Button("OK") { importError = nil }
        } message: {
            Text(importError ?? "")
        }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }

            do {
                _ = try QuillBundle.importCampaign(from: url, modelContext: modelContext)
                try modelContext.save()
            } catch {
                importError = error.localizedDescription
            }
        case .failure(let error):
            importError = error.localizedDescription
        }
    }
}
