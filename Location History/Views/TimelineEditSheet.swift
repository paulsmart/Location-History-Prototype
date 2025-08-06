//
//  TimelineEditSheet.swift
//  Location History
//
//  Created by Assistant on 8/6/25.
//

import SwiftUI
import SwiftData

struct TimelineEditSheet: View {
    let visit: LocationVisit
    let onCreateJournalEntry: () -> Void
    let onDelete: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var showingDeleteConfirmation = false
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Visit info header
                VStack(spacing: 8) {
                    Text(visit.placeName)
                        .font(.headline)
                    
                    if let address = visit.address {
                        Text(address)
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                    
                    Text(formatTimeRange())
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .padding()
                
                Divider()
                
                // Action buttons
                VStack(spacing: 0) {
                    // Create Journal Entry
                    Button(action: {
                        dismiss()
                        onCreateJournalEntry()
                    }) {
                        HStack {
                            Image(systemName: "book.fill")
                                .font(.system(size: 18))
                                .foregroundColor(.blue)
                                .frame(width: 30)
                            
                            Text("Create Journal Entry")
                                .font(.system(size: 16))
                                .foregroundColor(.primary)
                            
                            Spacer()
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 16)
                    }
                    
                    Divider()
                        .padding(.leading, 60)
                    
                    // Edit Details
                    NavigationLink(destination: EditVisitDetailsView(visit: visit)) {
                        HStack {
                            Image(systemName: "pencil")
                                .font(.system(size: 18))
                                .foregroundColor(.orange)
                                .frame(width: 30)
                            
                            Text("Edit Details")
                                .font(.system(size: 16))
                                .foregroundColor(.primary)
                            
                            Spacer()
                            
                            Image(systemName: "chevron.right")
                                .font(.system(size: 14))
                                .foregroundColor(.secondary)
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 16)
                    }
                    
                    Divider()
                        .padding(.leading, 60)
                    
                    // Delete Visit
                    Button(action: {
                        showingDeleteConfirmation = true
                    }) {
                        HStack {
                            Image(systemName: "trash")
                                .font(.system(size: 18))
                                .foregroundColor(.red)
                                .frame(width: 30)
                            
                            Text("Delete Visit")
                                .font(.system(size: 16))
                                .foregroundColor(.red)
                            
                            Spacer()
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 16)
                    }
                }
                
                Spacer()
            }
            .navigationTitle("Visit Options")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.height(350)])
        .presentationDragIndicator(.visible)
        .alert("Delete Visit", isPresented: $showingDeleteConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                dismiss()
                onDelete()
            }
        } message: {
            Text("Are you sure you want to delete this visit? This action cannot be undone.")
        }
    }
    
    private func formatTimeRange() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        
        if let departure = visit.departureDate {
            return "\(formatter.string(from: visit.arrivalDate)) - \(formatter.string(from: departure))"
        } else {
            return "Arrived at \(formatter.string(from: visit.arrivalDate))"
        }
    }
}

struct EditVisitDetailsView: View {
    let visit: LocationVisit
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var placeName: String = ""
    @State private var address: String = ""
    @State private var category: String = ""
    @State private var notes: String = ""
    @State private var arrivalDate: Date = Date()
    @State private var departureDate: Date?
    @State private var showingDeleteConfirmation = false
    @State private var selectedConfidence: PlaceConfidence = .high
    
    private let categories = [
        "Home", "Work", "Restaurant", "Shopping", "Entertainment",
        "Health", "Education", "Transit", "Lodging", "Other"
    ]
    
    var body: some View {
        NavigationStack {
            Form {
                // Main Location Details
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("PLACE NAME")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        TextField("Enter place name", text: $placeName)
                            .font(.system(size: 16))
                    }
                    
                    VStack(alignment: .leading, spacing: 8) {
                        Text("ADDRESS")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        TextField("Enter address", text: $address)
                            .font(.system(size: 16))
                    }
                    
                    Picker("Category", selection: $category) {
                        Text("None").tag("")
                        ForEach(categories, id: \.self) { cat in
                            Text(cat).tag(cat)
                        }
                    }
                    
                    Picker("Confidence", selection: $selectedConfidence) {
                        Text("High").tag(PlaceConfidence.high)
                        Text("Medium").tag(PlaceConfidence.medium)
                        Text("Low").tag(PlaceConfidence.low)
                    }
                }
                
                // Time Details
                Section("Visit Time") {
                    DatePicker("Arrival", 
                              selection: $arrivalDate,
                              displayedComponents: [.date, .hourAndMinute])
                    
                    if departureDate != nil {
                        DatePicker("Departure",
                                  selection: Binding(
                                    get: { departureDate ?? Date() },
                                    set: { departureDate = $0 }
                                  ),
                                  displayedComponents: [.date, .hourAndMinute])
                        
                        Button("Remove Departure Time") {
                            departureDate = nil
                        }
                        .foregroundColor(.red)
                    } else {
                        Button("Add Departure Time") {
                            departureDate = Date()
                        }
                    }
                    
                    if let departure = departureDate {
                        let duration = departure.timeIntervalSince(arrivalDate)
                        HStack {
                            Text("Duration")
                                .foregroundColor(.secondary)
                            Spacer()
                            Text(formatDuration(duration))
                                .foregroundColor(.secondary)
                        }
                    }
                }
                
                // Notes Section
                Section("Notes") {
                    TextEditor(text: $notes)
                        .frame(minHeight: 80)
                        .font(.system(size: 15))
                }
                
                // Location Info (Read-only)
                Section("Location Information") {
                    HStack {
                        Text("Coordinates")
                        Spacer()
                        Text(String(format: "%.5f, %.5f", visit.latitude, visit.longitude))
                            .font(.system(.caption, design: .monospaced))
                            .foregroundColor(.secondary)
                    }
                    
                    if visit.horizontalAccuracy > 0 {
                        let accuracy = visit.horizontalAccuracy
                        HStack {
                            Text("Accuracy")
                            Spacer()
                            Text("±\(Int(accuracy))m")
                                .foregroundColor(.secondary)
                        }
                    }
                    
                    if let speed = visit.speed, speed > 0 {
                        HStack {
                            Text("Speed")
                            Spacer()
                            Text(String(format: "%.1f km/h", speed * 3.6))
                                .foregroundColor(.secondary)
                        }
                    }
                }
                
                // Delete Button
                Section {
                    Button(action: {
                        showingDeleteConfirmation = true
                    }) {
                        HStack {
                            Spacer()
                            Text("Delete Visit")
                                .foregroundColor(.red)
                            Spacer()
                        }
                    }
                }
            }
            .navigationTitle("Edit Visit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Save") {
                        saveChanges()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .alert("Delete Visit", isPresented: $showingDeleteConfirmation) {
                Button("Cancel", role: .cancel) {}
                Button("Delete", role: .destructive) {
                    deleteVisit()
                }
            } message: {
                Text("Are you sure you want to delete this visit? This action cannot be undone.")
            }
        }
        .onAppear {
            loadVisitData()
        }
    }
    
    private func loadVisitData() {
        placeName = visit.placeName
        address = visit.address ?? ""
        category = visit.placeCategory ?? ""
        notes = visit.notes ?? ""
        arrivalDate = visit.arrivalDate
        departureDate = visit.departureDate
        selectedConfidence = visit.confidence
    }
    
    private func saveChanges() {
        visit.placeName = placeName.isEmpty ? "Unknown Location" : placeName
        visit.address = address.isEmpty ? nil : address
        visit.placeCategory = category.isEmpty ? nil : category
        visit.notes = notes.isEmpty ? nil : notes
        visit.arrivalDate = arrivalDate
        visit.departureDate = departureDate
        visit.hasCustomName = true
        visit.confidence = selectedConfidence
        
        do {
            try modelContext.save()
        } catch {
            print("Failed to save visit changes: \(error)")
        }
    }
    
    private func deleteVisit() {
        modelContext.delete(visit)
        do {
            try modelContext.save()
        } catch {
            print("Failed to delete visit: \(error)")
        }
        dismiss()
    }
    
    private func formatDuration(_ duration: TimeInterval) -> String {
        let hours = Int(duration) / 3600
        let minutes = (Int(duration) % 3600) / 60
        
        if hours > 0 {
            return "\(hours)h \(minutes)m"
        } else {
            return "\(minutes) minutes"
        }
    }
}