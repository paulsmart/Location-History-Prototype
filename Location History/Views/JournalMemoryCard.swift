//
//  JournalMemoryCard.swift
//  Location History
//
//  Created by Assistant on 8/6/25.
//

import SwiftUI
import MapKit
import CoreLocation
import SwiftData

struct JournalMemoryCard: View {
    let visit: LocationVisit
    @State private var isExpanded = false
    @State private var editingMemory = false
    @State private var tempMemory = ""
    @State private var tempMood: String?
    @Environment(\.modelContext) private var modelContext
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Map preview header with gradient overlay
            ZStack(alignment: .bottomLeading) {
                MapSnapshotView(coordinate: visit.coordinate)
                    .frame(height: 120)
                    .clipped()
                
                LinearGradient(
                    colors: [Color.clear, Color.black.opacity(0.4)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(visit.placeName)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        
                        Text(formatTimeNarrative(visit.arrivalDate))
                            .font(.system(size: 14))
                            .foregroundColor(.white.opacity(0.9))
                    }
                    
                    Spacer()
                    
                    if let mood = visit.mood {
                        Text(mood)
                            .font(.system(size: 24))
                            .padding(8)
                            .background(Circle().fill(Color.white.opacity(0.9)))
                    }
                }
                .padding(12)
            }
            
            // Content section
            VStack(alignment: .leading, spacing: 12) {
                // Duration and weather
                HStack(spacing: 16) {
                    Label(formatDurationNarrative(visit.duration), systemImage: "clock")
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                    
                    if let weather = visit.weatherCondition {
                        Label(weather, systemImage: weatherIcon(for: weather))
                            .font(.system(size: 14))
                            .foregroundColor(.secondary)
                    }
                    
                    Spacer()
                }
                
                // Memory/Note section
                if editingMemory {
                    VStack(alignment: .leading, spacing: 8) {
                        TextField("What made this visit special?", text: $tempMemory, axis: .vertical)
                            .textFieldStyle(.plain)
                            .font(.system(size: 15))
                            .lineLimit(3...6)
                        
                        HStack {
                            Button("Cancel") {
                                tempMemory = visit.userMemory ?? ""
                                editingMemory = false
                            }
                            .font(.system(size: 14))
                            .foregroundColor(.secondary)
                            
                            Spacer()
                            
                            Button("Save") {
                                saveMemory()
                            }
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.blue)
                        }
                    }
                    .padding(.vertical, 4)
                } else if let memory = visit.userMemory, !memory.isEmpty {
                    Text(memory)
                        .font(.system(size: 15))
                        .foregroundColor(.primary)
                        .lineLimit(isExpanded ? nil : 2)
                        .onTapGesture {
                            tempMemory = memory
                            editingMemory = true
                        }
                } else {
                    Button(action: {
                        tempMemory = ""
                        editingMemory = true
                    }) {
                        Text("Add a memory...")
                            .font(.system(size: 15))
                            .foregroundColor(.blue.opacity(0.8))
                    }
                }
                
                // Mood selector (if expanded or no mood set)
                if isExpanded || visit.mood == nil {
                    JournalMoodSelector(selectedMood: Binding(
                        get: { tempMood ?? visit.mood },
                        set: { newMood in
                            tempMood = newMood
                            saveMood(newMood)
                        }
                    ))
                    .padding(.vertical, 4)
                }
                
                // Companions (if any)
                if !visit.companions.isEmpty {
                    HStack {
                        Image(systemName: "person.2")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                        Text(visit.companions.joined(separator: ", "))
                            .font(.system(size: 14))
                            .foregroundColor(.secondary)
                    }
                }
            }
            .padding(16)
        }
        .background(Color(.systemBackground))
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.05), radius: 8, x: 0, y: 2)
        .onTapGesture {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                isExpanded.toggle()
            }
        }
        .onAppear {
            tempMood = visit.mood
        }
    }
    
    private func formatTimeNarrative(_ date: Date) -> String {
        let calendar = Calendar.current
        let now = Date()
        
        if calendar.isDateInToday(date) {
            let formatter = DateFormatter()
            formatter.dateFormat = "h:mm a"
            return "Today at \(formatter.string(from: date))"
        } else if calendar.isDateInYesterday(date) {
            let formatter = DateFormatter()
            formatter.dateFormat = "h:mm a"
            return "Yesterday at \(formatter.string(from: date))"
        } else if calendar.isDate(date, equalTo: now, toGranularity: .weekOfYear) {
            let formatter = DateFormatter()
            formatter.dateFormat = "EEEE 'at' h:mm a"
            return formatter.string(from: date)
        } else {
            let formatter = DateFormatter()
            formatter.dateFormat = "MMM d 'at' h:mm a"
            return formatter.string(from: date)
        }
    }
    
    private func formatDurationNarrative(_ duration: TimeInterval?) -> String {
        guard let duration = duration else {
            if visit.isActive {
                return "Still here"
            }
            return "Quick stop"
        }
        
        let minutes = Int(duration / 60)
        let hours = minutes / 60
        
        if minutes < 5 {
            return "Quick stop"
        } else if minutes < 30 {
            return "\(minutes) minutes"
        } else if hours < 1 {
            return "Half an hour"
        } else if hours == 1 {
            return "An hour"
        } else if hours < 3 {
            return "\(hours) hours"
        } else {
            return "Long visit"
        }
    }
    
    private func weatherIcon(for condition: String) -> String {
        switch condition.lowercased() {
        case let c where c.contains("sun") || c.contains("clear"):
            return "sun.max"
        case let c where c.contains("cloud"):
            return "cloud"
        case let c where c.contains("rain"):
            return "cloud.rain"
        case let c where c.contains("snow"):
            return "cloud.snow"
        case let c where c.contains("fog"):
            return "cloud.fog"
        default:
            return "cloud"
        }
    }
    
    private func saveMemory() {
        visit.userMemory = tempMemory.isEmpty ? nil : tempMemory
        editingMemory = false
        do {
            try modelContext.save()
        } catch {
            print("Failed to save memory: \(error)")
        }
    }
    
    private func saveMood(_ mood: String?) {
        visit.mood = mood
        do {
            try modelContext.save()
        } catch {
            print("Failed to save mood: \(error)")
        }
    }
}

// Simple map snapshot view
struct MapSnapshotView: View {
    let coordinate: CLLocationCoordinate2D
    
    var body: some View {
        Map(position: .constant(.region(MKCoordinateRegion(
            center: coordinate,
            span: MKCoordinateSpan(latitudeDelta: 0.003, longitudeDelta: 0.003)
        )))) {
            Annotation("", coordinate: coordinate) {
                Circle()
                    .fill(Color.blue.opacity(0.3))
                    .frame(width: 20, height: 20)
                    .overlay(
                        Circle()
                            .fill(Color.blue)
                            .frame(width: 8, height: 8)
                    )
            }
        }
        .mapStyle(.standard(elevation: .realistic))
        .mapControls {
            // No controls for snapshot
        }
        .allowsHitTesting(false)
    }
}