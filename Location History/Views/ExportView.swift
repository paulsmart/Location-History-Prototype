//
//  ExportView.swift
//  Location History
//
//  Created by Paul Smart on 8/4/25.
//

import SwiftUI
import UniformTypeIdentifiers

struct ExportView: View {
    let visits: [LocationVisit]
    @State private var exportFormat: ExportFormat = .json
    @State private var dateRange: DateRange = .all
    @State private var includeDebugData = false
    @State private var isExporting = false
    @State private var exportDocument: LocationHistoryDocument?
    @Environment(\.dismiss) private var dismiss
    
    enum ExportFormat: String, CaseIterable {
        case json = "JSON"
        case csv = "CSV"
        
        var fileExtension: String {
            switch self {
            case .json: return "json"
            case .csv: return "csv"
            }
        }
    }
    
    enum DateRange: String, CaseIterable {
        case all = "All Time"
        case lastWeek = "Last Week"
        case lastMonth = "Last Month"
        case lastYear = "Last Year"
        
        var startDate: Date? {
            let calendar = Calendar.current
            switch self {
            case .all: return nil
            case .lastWeek: return calendar.date(byAdding: .weekOfYear, value: -1, to: Date())
            case .lastMonth: return calendar.date(byAdding: .month, value: -1, to: Date())
            case .lastYear: return calendar.date(byAdding: .year, value: -1, to: Date())
            }
        }
    }
    
    var filteredVisits: [LocationVisit] {
        guard let startDate = dateRange.startDate else { return visits }
        return visits.filter { $0.arrivalDate >= startDate }
    }
    
    var body: some View {
        NavigationStack {
            Form {
                Section("Export Settings") {
                    Picker("Format", selection: $exportFormat) {
                        ForEach(ExportFormat.allCases, id: \.self) { format in
                            Text(format.rawValue).tag(format)
                        }
                    }
                    
                    Picker("Date Range", selection: $dateRange) {
                        ForEach(DateRange.allCases, id: \.self) { range in
                            Text(range.rawValue).tag(range)
                        }
                    }
                    
                    Toggle("Include Debug Data", isOn: $includeDebugData)
                }
                
                Section("Preview") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Label("\(filteredVisits.count) visits", systemImage: "mappin.circle")
                            Spacer()
                            Text(fileSizeEstimate)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        
                        if let firstVisit = filteredVisits.first,
                           let lastVisit = filteredVisits.last {
                            Text("From \(lastVisit.arrivalDate.formatted(date: .abbreviated, time: .omitted)) to \(firstVisit.arrivalDate.formatted(date: .abbreviated, time: .omitted))")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }
                
                Section {
                    Button(action: performExport) {
                        HStack {
                            Spacer()
                            Label("Export Data", systemImage: "square.and.arrow.up")
                            Spacer()
                        }
                    }
                    .disabled(filteredVisits.isEmpty)
                }
            }
            .navigationTitle("Export History")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
            }
            .fileExporter(
                isPresented: $isExporting,
                document: exportDocument,
                contentType: exportFormat == .json ? .json : .commaSeparatedText,
                defaultFilename: "location_history_\(Date().formatted(date: .numeric, time: .omitted)).\(exportFormat.fileExtension)"
            ) { result in
                switch result {
                case .success(let url):
                    print("Exported to: \(url)")
                    dismiss()
                case .failure(let error):
                    print("Export error: \(error)")
                }
            }
        }
    }
    
    private var fileSizeEstimate: String {
        let estimatedSize = filteredVisits.count * (includeDebugData ? 500 : 300)
        let formatter = ByteCountFormatter()
        return "~\(formatter.string(fromByteCount: Int64(estimatedSize)))"
    }
    
    private func performExport() {
        let data: Data
        
        switch exportFormat {
        case .json:
            data = exportAsJSON()
        case .csv:
            data = exportAsCSV()
        }
        
        exportDocument = LocationHistoryDocument(data: data)
        isExporting = true
    }
    
    private func exportAsJSON() -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        
        let exportData = LocationHistoryExport(
            exportDate: Date(),
            visitCount: filteredVisits.count,
            dateRange: dateRange.rawValue,
            includesDebugData: includeDebugData,
            visits: filteredVisits.map { visit in
                VisitExportData(
                    id: visit.id.uuidString,
                    placeName: visit.placeName,
                    category: visit.placeCategory,
                    address: visit.address,
                    latitude: visit.latitude,
                    longitude: visit.longitude,
                    arrivalDate: visit.arrivalDate,
                    departureDate: visit.departureDate,
                    duration: visit.duration,
                    horizontalAccuracy: visit.horizontalAccuracy,
                    confidence: visit.confidence.label,
                    trackingMode: includeDebugData ? visit.trackingMode : nil,
                    batteryLevel: includeDebugData ? visit.batteryLevel : nil,
                    resolutionMethod: includeDebugData ? visit.placeResolutionMethod : nil,
                    isCloudResolved: includeDebugData ? visit.isCloudResolved : nil,
                    altitude: includeDebugData ? visit.altitude : nil,
                    speed: includeDebugData ? visit.speed : nil,
                    course: includeDebugData ? visit.course : nil
                )
            }
        )
        
        return (try? encoder.encode(exportData)) ?? Data()
    }
    
    private func exportAsCSV() -> Data {
        var csv = ""
        
        // Header
        var headers = ["ID", "Place Name", "Category", "Address", "Latitude", "Longitude", 
                      "Arrival Date", "Departure Date", "Duration (minutes)", "Accuracy (m)", "Confidence"]
        
        if includeDebugData {
            headers += ["Tracking Mode", "Battery Level", "Resolution Method", "Cloud Resolved", 
                       "Altitude", "Speed", "Course"]
        }
        
        csv += headers.joined(separator: ",") + "\n"
        
        // Data rows
        for visit in filteredVisits {
            var row = [
                visit.id.uuidString,
                escapeCSV(visit.placeName),
                escapeCSV(visit.placeCategory ?? ""),
                escapeCSV(visit.address ?? ""),
                String(visit.latitude),
                String(visit.longitude),
                formatDate(visit.arrivalDate),
                formatDate(visit.departureDate),
                visit.duration.map { String(Int($0 / 60)) } ?? "",
                String(Int(visit.horizontalAccuracy)),
                visit.confidence.label
            ]
            
            if includeDebugData {
                // Break up the array construction for better type inference
                let debugData1 = [
                    visit.trackingMode,
                    visit.batteryLevel.map { String(Int($0 * 100)) } ?? "",
                    visit.placeResolutionMethod ?? ""
                ]
                
                let debugData2 = [
                    visit.isCloudResolved ? "Yes" : "No",
                    visit.altitude.map { String($0) } ?? "",
                    visit.speed.map { String($0) } ?? "",
                    visit.course.map { String($0) } ?? ""
                ]
                
                row.append(contentsOf: debugData1)
                row.append(contentsOf: debugData2)
            }
            
            csv += row.joined(separator: ",") + "\n"
        }
        
        return csv.data(using: .utf8) ?? Data()
    }
    
    private func escapeCSV(_ string: String) -> String {
        if string.contains(",") || string.contains("\"") || string.contains("\n") {
            return "\"\(string.replacingOccurrences(of: "\"", with: "\"\""))\""
        }
        return string
    }
    
    private func formatDate(_ date: Date?) -> String {
        guard let date = date else { return "" }
        let formatter = ISO8601DateFormatter()
        return formatter.string(from: date)
    }
}

// MARK: - Export Data Models
struct LocationHistoryExport: Codable {
    let exportDate: Date
    let visitCount: Int
    let dateRange: String
    let includesDebugData: Bool
    let visits: [VisitExportData]
}

struct VisitExportData: Codable {
    let id: String
    let placeName: String
    let category: String?
    let address: String?
    let latitude: Double
    let longitude: Double
    let arrivalDate: Date
    let departureDate: Date?
    let duration: TimeInterval?
    let horizontalAccuracy: Double
    let confidence: String
    
    // Debug data
    let trackingMode: String?
    let batteryLevel: Float?
    let resolutionMethod: String?
    let isCloudResolved: Bool?
    let altitude: Double?
    let speed: Double?
    let course: Double?
}

// MARK: - Document Type
struct LocationHistoryDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json, .commaSeparatedText] }
    
    var data: Data
    
    init(data: Data) {
        self.data = data
    }
    
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.data = data
    }
    
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}