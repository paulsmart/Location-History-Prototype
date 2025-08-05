//
//  ImportView.swift
//  Location History
//
//  Created by Assistant on 8/5/25.
//

import SwiftUI
import UniformTypeIdentifiers
import SwiftData

struct ImportView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @StateObject private var importer = DayOneImporter()
    @State private var showingFilePicker = false
    @State private var selectedFile: URL?
    @State private var importResult: ImportResult?
    @State private var showingError = false
    @State private var errorMessage = ""
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                if !importer.isImporting && importResult == nil {
                    // Initial state
                    VStack(spacing: 30) {
                        Image(systemName: "square.and.arrow.down.on.square")
                            .font(.system(size: 80))
                            .foregroundColor(.blue)
                        
                        VStack(spacing: 12) {
                            Text("Import Location History")
                                .font(.title2)
                                .fontWeight(.semibold)
                            
                            Text("Import your location history from Day One activity feed backup files")
                                .font(.body)
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal)
                        }
                        
                        VStack(spacing: 16) {
                            Button(action: { showingFilePicker = true }) {
                                Label("Choose File", systemImage: "doc.badge.plus")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.large)
                            
                            Text("Supported format: ActivityFeedBackup.json")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        .padding(.horizontal, 40)
                    }
                    .frame(maxHeight: .infinity)
                } else if importer.isImporting {
                    // Importing state
                    VStack(spacing: 20) {
                        ProgressView(value: importer.importProgress) {
                            Text("Importing...")
                                .font(.headline)
                        }
                        .progressViewStyle(.linear)
                        
                        VStack(spacing: 8) {
                            Text(importer.currentStatus)
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                            
                            HStack(spacing: 20) {
                                StatView(label: "Imported", value: importer.importedCount, color: .green)
                                StatView(label: "Skipped", value: importer.skippedCount, color: .orange)
                                StatView(label: "Errors", value: importer.errorCount, color: .red)
                            }
                        }
                        
                        if let error = importer.lastError {
                            Text("Last error: \(error)")
                                .font(.caption)
                                .foregroundColor(.red)
                                .padding(.horizontal)
                        }
                    }
                    .padding()
                    .frame(maxHeight: .infinity)
                } else if let result = importResult {
                    // Results state
                    VStack(spacing: 30) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 80))
                            .foregroundColor(.green)
                        
                        Text("Import Complete")
                            .font(.title2)
                            .fontWeight(.semibold)
                        
                        VStack(spacing: 16) {
                            ResultRow(label: "Total items", value: result.totalItems, color: .primary)
                            ResultRow(label: "Successfully imported", value: result.imported, color: .green)
                            ResultRow(label: "Skipped (duplicates)", value: result.skipped, color: .orange)
                            ResultRow(label: "Failed", value: result.errors, color: .red)
                        }
                        .padding()
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color(.systemGray6)))
                        
                        HStack(spacing: 16) {
                            Button("Import Another File") {
                                importResult = nil
                                showingFilePicker = true
                            }
                            .buttonStyle(.bordered)
                            
                            Button("Done") {
                                dismiss()
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                    .padding()
                    .frame(maxHeight: .infinity)
                }
            }
            .navigationTitle("Import Data")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        dismiss()
                    }
                    .disabled(importer.isImporting)
                }
            }
            .fileImporter(
                isPresented: $showingFilePicker,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let files):
                    if let file = files.first {
                        selectedFile = file
                        performImport(from: file)
                    }
                case .failure(let error):
                    errorMessage = error.localizedDescription
                    showingError = true
                }
            }
            .alert("Import Error", isPresented: $showingError) {
                Button("OK") { }
            } message: {
                Text(errorMessage)
            }
        }
    }
    
    private func performImport(from url: URL) {
        Task {
            do {
                print("Import URL: \(url)")
                print("File exists: \(FileManager.default.fileExists(atPath: url.path))")
                
                // Start accessing the security-scoped resource
                let gotAccess = url.startAccessingSecurityScopedResource()
                print("Security scoped access: \(gotAccess)")
                
                if !gotAccess {
                    // Try reading without security scope (for files in Downloads)
                    print("Trying direct file access...")
                }
                
                defer {
                    if gotAccess {
                        url.stopAccessingSecurityScopedResource()
                    }
                }
                
                // Check file size
                if let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
                   let fileSize = attributes[.size] as? Int64 {
                    print("File size: \(fileSize) bytes")
                }
                
                // Perform the import
                let result = try await importer.importFromFile(at: url, into: modelContext)
                
                await MainActor.run {
                    self.importResult = result
                }
            } catch {
                print("Import error: \(error)")
                await MainActor.run {
                    errorMessage = error.localizedDescription
                    showingError = true
                }
            }
        }
    }
}

// MARK: - Supporting Views
struct StatView: View {
    let label: String
    let value: Int
    let color: Color
    
    var body: some View {
        VStack(spacing: 4) {
            Text("\(value)")
                .font(.title2)
                .fontWeight(.semibold)
                .foregroundColor(color)
            Text(label)
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }
}

struct ResultRow: View {
    let label: String
    let value: Int
    let color: Color
    
    var body: some View {
        HStack {
            Text(label)
                .foregroundColor(.secondary)
            Spacer()
            Text("\(value)")
                .fontWeight(.medium)
                .foregroundColor(color)
        }
    }
}

// MARK: - Import Error
enum ImportError: LocalizedError {
    case fileAccessDenied
    case invalidFormat
    case noData
    case decodingError(String)
    
    var errorDescription: String? {
        switch self {
        case .fileAccessDenied:
            return "Unable to access the selected file"
        case .invalidFormat:
            return "The file format is not supported"
        case .noData:
            return "No location data found in the file"
        case .decodingError(let details):
            return "Failed to parse file: \(details)"
        }
    }
}

// MARK: - Preview
#Preview {
    ImportView()
        .modelContainer(for: LocationVisit.self)
}