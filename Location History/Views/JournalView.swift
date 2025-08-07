//
//  JournalView.swift
//  Location History
//
//  Created by Assistant on 8/6/25.
//

import SwiftUI
import SwiftData
import Combine

struct JournalView: View {
    @Query(sort: \LocationVisit.arrivalDate, order: .reverse) private var visits: [LocationVisit]
    @ObservedObject var trackingService: LocationTrackingService
    @State private var selectedDate = Calendar.current.startOfDay(for: Date())
    @State private var searchText = ""
    @State private var showingDatePicker = false
    @AppStorage("journalDisplayMode") private var displayMode = "comfortable"
    
    private var filteredVisits: [LocationVisit] {
        visits.filter { visit in
            let calendar = Calendar.current
            let inSelectedDay = calendar.isDate(visit.arrivalDate, inSameDayAs: selectedDate)
            
            if !searchText.isEmpty {
                let searchLower = searchText.lowercased()
                let matchesPlace = visit.placeName.lowercased().contains(searchLower)
                let matchesMemory = visit.userMemory?.lowercased().contains(searchLower) ?? false
                return inSelectedDay && (matchesPlace || matchesMemory)
            }
            
            return inSelectedDay
        }
    }
    
    private var availableDates: [Date] {
        visits.map { $0.arrivalDate }
    }
    
    private func formatDateForTimeline(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) {
            return "Today"
        } else if calendar.isDateInYesterday(date) {
            return "Yesterday"
        } else {
            let formatter = DateFormatter()
            formatter.dateFormat = "EEE, MMM d, yyyy"
            return formatter.string(from: date)
        }
    }
    
    private var daySummary: String {
        let count = filteredVisits.count
        let calendar = Calendar.current
        
        if calendar.isDateInToday(selectedDate) {
            if count == 0 {
                return "No places visited today yet"
            } else if count == 1 {
                return "You visited 1 place today"
            } else {
                return "You visited \(count) places today"
            }
        } else if calendar.isDateInYesterday(selectedDate) {
            if count == 0 {
                return "No places visited yesterday"
            } else if count == 1 {
                return "You visited 1 place yesterday"
            } else {
                return "You visited \(count) places yesterday"
            }
        } else {
            let formatter = DateFormatter()
            formatter.dateFormat = "EEEE, MMMM d"
            let dateString = formatter.string(from: selectedDate)
            
            if count == 0 {
                return "No places visited on \(dateString)"
            } else if count == 1 {
                return "1 place visited on \(dateString)"
            } else {
                return "\(count) places visited on \(dateString)"
            }
        }
    }
    
    var body: some View {
        NavigationStack {
            if displayMode == "comfortable" {
                // Original comfortable view with cards
                VStack(spacing: 0) {
                    // Day navigator
                    JournalDayNavigator(
                        selectedDate: $selectedDate,
                        availableDates: availableDates
                    )
                    
                    Divider()
                    
                    ScrollView {
                    VStack(spacing: 16) {
                        // Search bar (subtle)
                        if !visits.isEmpty {
                            HStack {
                                Image(systemName: "magnifyingglass")
                                    .foregroundColor(.secondary)
                                    .font(.system(size: 14))
                                
                                TextField("Search memories...", text: $searchText)
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 15))
                            }
                            .padding(10)
                            .background(Color.gray.opacity(0.08))
                            .cornerRadius(10)
                            .padding(.horizontal)
                            .padding(.top, 12)
                        }
                        
                        // Day summary
                        Text(daySummary)
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.secondary)
                            .padding(.horizontal)
                            .padding(.top, searchText.isEmpty ? 16 : 8)
                        
                        // Active visit if tracking
                        if let activeVisit = trackingService.activeVisit,
                           Calendar.current.isDateInToday(activeVisit.arrivalDate) {
                            ActiveJournalCard(visit: activeVisit)
                                .padding(.horizontal)
                        }
                        
                        // Memory cards
                        if filteredVisits.isEmpty && !searchText.isEmpty {
                            VStack(spacing: 12) {
                                Image(systemName: "magnifyingglass")
                                    .font(.system(size: 40))
                                    .foregroundColor(.gray.opacity(0.5))
                                
                                Text("No memories match your search")
                                    .font(.system(size: 16))
                                    .foregroundColor(.secondary)
                                
                                Button("Clear Search") {
                                    searchText = ""
                                }
                                .font(.system(size: 14))
                                .foregroundColor(.blue)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 60)
                        } else if filteredVisits.isEmpty {
                            EmptyDayView(date: selectedDate, isTracking: trackingService.isTracking)
                                .padding(.vertical, 60)
                        } else {
                            ForEach(filteredVisits) { visit in
                                JournalMemoryCard(visit: visit)
                                    .padding(.horizontal)
                            }
                        }
                        
                        // Bottom padding
                        Color.clear.frame(height: 100)
                    }
                }
                }
                .navigationTitle("Journal")
                .navigationBarTitleDisplayMode(.large)
                .background(Color(UIColor.systemGroupedBackground))
                .sheet(isPresented: $showingDatePicker) {
                    JournalCalendarSheet(
                        date: $selectedDate,
                        availableDates: availableDates
                    )
                }
            } else if displayMode == "dense" {
                // Dense mode view
                VStack(spacing: 0) {
                    // Day navigator
                    JournalDayNavigator(
                        selectedDate: $selectedDate,
                        availableDates: availableDates
                    )
                    
                    Divider()
                    
                    // Dense list view
                    JournalDenseListView(
                        visits: filteredVisits,
                        trackingService: trackingService
                    )
                }
                .navigationTitle("Journal")
                .navigationBarTitleDisplayMode(.inline)
                .sheet(isPresented: $showingDatePicker) {
                    JournalCalendarSheet(
                        date: $selectedDate,
                        availableDates: availableDates
                    )
                }
            } else {
                // Timeline mode view
                VStack(spacing: 0) {
                    // Day navigator with date dropdown
                    HStack {
                        Button(action: {
                            selectedDate = Calendar.current.date(byAdding: .day, value: -1, to: selectedDate) ?? selectedDate
                        }) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 18))
                                .foregroundColor(.primary)
                        }
                        
                        Spacer()
                        
                        Button(action: {
                            showingDatePicker = true
                        }) {
                            HStack(spacing: 4) {
                                Text(formatDateForTimeline(selectedDate))
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundColor(.primary)
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                            }
                        }
                        
                        Spacer()
                        
                        Button(action: {
                            selectedDate = Calendar.current.date(byAdding: .day, value: 1, to: selectedDate) ?? selectedDate
                        }) {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 18))
                                .foregroundColor(.primary)
                        }
                        .disabled(Calendar.current.isDateInToday(selectedDate))
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(Color(.systemBackground))
                    
                    Divider()
                    
                    // Timeline view - sort chronologically (oldest first)
                    TimelineJournalView(
                        visits: filteredVisits.sorted { $0.arrivalDate < $1.arrivalDate },
                        trackingService: trackingService
                    )
                }
                .navigationTitle("Timeline")
                .navigationBarTitleDisplayMode(.inline)
                .sheet(isPresented: $showingDatePicker) {
                    JournalCalendarSheet(
                        date: $selectedDate,
                        availableDates: availableDates
                    )
                }
            }
        }
    }
}

// Active visit card for journal view
struct ActiveJournalCard: View {
    let visit: LocationVisit
    @State private var elapsedTime = TimeInterval(0)
    let timer = Timer.publish(every: 30, on: .main, in: .common).autoconnect()
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Currently at")
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                    
                    Text(visit.placeName)
                        .font(.system(size: 18, weight: .semibold))
                        .lineLimit(1)
                }
                
                Spacer()
                
                // Live indicator
                HStack(spacing: 4) {
                    Circle()
                        .fill(Color.green)
                        .frame(width: 8, height: 8)
                        .overlay(
                            Circle()
                                .stroke(Color.green.opacity(0.3), lineWidth: 8)
                                .scaleEffect(1.5)
                                .opacity(0.5)
                                .animation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true), value: elapsedTime)
                        )
                    Text("Now")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.green)
                }
            }
            
            Text("You've been here for \(formatDuration(elapsedTime))")
                .font(.system(size: 14))
                .foregroundColor(.secondary)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.green.opacity(0.08))
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(Color.green.opacity(0.3), lineWidth: 1)
                )
        )
        .onReceive(timer) { _ in
            elapsedTime = Date().timeIntervalSince(visit.arrivalDate)
        }
        .onAppear {
            elapsedTime = Date().timeIntervalSince(visit.arrivalDate)
        }
    }
    
    private func formatDuration(_ duration: TimeInterval) -> String {
        let minutes = Int(duration / 60)
        let hours = minutes / 60
        
        if minutes < 1 {
            return "just a moment"
        } else if minutes < 60 {
            return "\(minutes) minute\(minutes == 1 ? "" : "s")"
        } else if hours == 1 {
            return "an hour"
        } else {
            return "\(hours) hours"
        }
    }
}

// Empty state for days with no visits
struct EmptyDayView: View {
    let date: Date
    let isTracking: Bool
    
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "moon.stars")
                .font(.system(size: 50))
                .foregroundColor(.gray.opacity(0.3))
            
            Text(emptyMessage)
                .font(.system(size: 16))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            
            if Calendar.current.isDateInToday(date) && !isTracking {
                Text("Location tracking is paused")
                    .font(.system(size: 14))
                    .foregroundColor(.orange)
            }
        }
        .frame(maxWidth: .infinity)
    }
    
    private var emptyMessage: String {
        let calendar = Calendar.current
        
        if calendar.isDateInToday(date) {
            return "No places visited today yet.\nYour day's story will appear here."
        } else if calendar.isDateInYesterday(date) {
            return "No places were recorded yesterday."
        } else if date > Date() {
            return "This day hasn't happened yet!"
        } else {
            return "No places recorded on this day."
        }
    }
}

// Date picker sheet for calendar selection
struct JournalCalendarSheet: View {
    @Binding var date: Date
    let availableDates: [Date]
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationStack {
            DatePicker(
                "Select Date",
                selection: $date,
                in: ...Date(),
                displayedComponents: .date
            )
            .datePickerStyle(.graphical)
            .padding()
            .navigationTitle("Select Date")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }
}