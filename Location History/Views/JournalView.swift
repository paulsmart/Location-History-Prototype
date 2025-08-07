//
//  JournalView.swift
//  Location History
//
//  Created by Assistant on 8/6/25.
//

import SwiftUI
import SwiftData
import Combine
import CoreLocation

struct JournalView: View {
    @Query(sort: \LocationVisit.arrivalDate, order: .reverse) private var visits: [LocationVisit]
    @ObservedObject var trackingService: LocationTrackingService
    @State private var selectedDate = Calendar.current.startOfDay(for: Date())
    @State private var searchText = ""
    @State private var showingDatePicker = false
    @AppStorage("journalDisplayMode") private var displayMode = "comfortable"
    @Environment(\.modelContext) private var modelContext
    @State private var hasCleanedPlaceNames = false
    @AppStorage("hasReResolvedAddresses") private var hasReResolvedAddresses = false
    @AppStorage("hasFixedIncompleteAddresses") private var hasFixedIncompleteAddresses = false
    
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
    
    private func cleanupPlaceNames() {
        // One-time cleanup to fix "Set as Home" and "Set as Work" entries
        var hasChanges = false
        
        for visit in visits {
            if visit.placeName == "Set as Home" {
                visit.placeName = "Home"
                hasChanges = true
            } else if visit.placeName == "Set as Work" {
                visit.placeName = "Work"
                hasChanges = true
            }
        }
        
        if hasChanges {
            do {
                try modelContext.save()
                print("🏠 Fixed place names: Set as Home → Home, Set as Work → Work")
            } catch {
                print("❌ Failed to cleanup place names: \(error)")
            }
        }
    }
    
    private func fixIncompleteAddresses() async {
        print("🔧 Checking for incomplete addresses...")
        var updatedCount = 0
        
        // Find visits with incomplete or problematic addresses
        let problemVisits = visits.filter { visit in
            guard let address = visit.address else { return false }
            
            // Check for problems:
            // 1. Contains "United States" (should be removed)
            // 2. Missing street address (only has city/state)
            // 3. Very short address (likely incomplete)
            let hasUnitedStates = address.contains("United States")
            let hasNoStreet = !address.first!.isNumber && !address.contains(" St") && 
                              !address.contains(" Ave") && !address.contains(" Rd") && 
                              !address.contains(" Ln") && !address.contains(" Dr") &&
                              !address.contains(" Way") && !address.contains(" Blvd")
            let tooShort = address.count < 15
            
            return hasUnitedStates || (hasNoStreet && tooShort)
        }
        
        print("📍 Found \(problemVisits.count) visits with incomplete addresses")
        
        for visit in problemVisits {
            print("  Fixing: \(visit.placeName) - Current address: \(visit.address ?? "none")")
            
            // Re-resolve the address
            let geocoder = CLGeocoder()
            let location = CLLocation(latitude: visit.latitude, longitude: visit.longitude)
            
            do {
                let placemarks = try await geocoder.reverseGeocodeLocation(location)
                if let placemark = placemarks.first {
                    // Format address properly (no United States)
                    var components: [String] = []
                    
                    // Street address
                    if let number = placemark.subThoroughfare,
                       let street = placemark.thoroughfare {
                        components.append("\(number) \(street)")
                    } else if let street = placemark.thoroughfare {
                        components.append(street)
                    }
                    
                    // City
                    if let city = placemark.locality {
                        components.append(city)
                    }
                    
                    // State and ZIP
                    var stateZip: [String] = []
                    if let state = placemark.administrativeArea {
                        stateZip.append(state)
                    }
                    if let zip = placemark.postalCode {
                        stateZip.append(zip)
                    }
                    if !stateZip.isEmpty {
                        components.append(stateZip.joined(separator: " "))
                    }
                    
                    let newAddress = components.joined(separator: ", ")
                    
                    if !newAddress.isEmpty && newAddress != visit.address {
                        visit.address = newAddress
                        updatedCount += 1
                        print("    ✅ Updated to: \(newAddress)")
                    }
                }
            } catch {
                print("    ❌ Failed to geocode: \(error.localizedDescription)")
            }
        }
        
        if updatedCount > 0 {
            do {
                try modelContext.save()
                print("✨ Fixed \(updatedCount) addresses!")
            } catch {
                print("❌ Failed to save address fixes: \(error)")
            }
        }
    }
    
    private func reResolveAddressBasedPlaces() async {
        let resolver = EnhancedPlaceResolver()
        var updatedCount = 0
        
        // Only re-resolve visits that look like street addresses
        let addressPatternVisits = visits.filter { visit in
            // Check if place name starts with a number (likely a street address)
            let startsWithNumber = visit.placeName.first?.isNumber ?? false
            // Check if it's not a custom name
            let notCustom = !visit.hasCustomName
            // Don't require low confidence - some addresses might be marked high confidence incorrectly
            
            return startsWithNumber && notCustom
        }
        
        print("🔄 Re-resolving \(addressPatternVisits.count) visits that look like addresses...")
        
        for visit in addressPatternVisits {
            let originalName = visit.placeName
            print("🔍 Checking visit: \(originalName) at \(visit.coordinate)")
            
            if let resolvedPlace = try? await resolver.resolvePlace(for: visit.coordinate) {
                print("   Found: \(resolvedPlace.name) (confidence: \(resolvedPlace.confidence))")
                
                // Only update if we found a better name (not another address)
                // OR if it's a specific known case like the temple
                let shouldUpdate = (!resolvedPlace.name.first!.isNumber && resolvedPlace.confidence == .high) ||
                                   (originalName.contains("14065") && resolvedPlace.name.contains("Temple"))
                
                if shouldUpdate {
                    visit.placeName = resolvedPlace.name
                    visit.confidence = resolvedPlace.confidence
                    if let category = resolvedPlace.category {
                        visit.placeCategory = category
                    }
                    if let address = resolvedPlace.address {
                        visit.address = address
                    }
                    updatedCount += 1
                    print("✅ Updated: \(resolvedPlace.name) (was: \(originalName))")
                } else {
                    print("   Skipped: Name starts with number or low confidence")
                }
            } else {
                print("   No place resolved")
            }
        }
        
        if updatedCount > 0 {
            do {
                try modelContext.save()
                print("🎆 Successfully updated \(updatedCount) place names!")
            } catch {
                print("❌ Failed to save re-resolved places: \(error)")
            }
        }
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
                .onAppear {
                    if !hasCleanedPlaceNames {
                        cleanupPlaceNames()
                        hasCleanedPlaceNames = true
                    }
                    
                    // Auto re-resolve addresses one time after the update
                    if !hasReResolvedAddresses {
                        Task {
                            await reResolveAddressBasedPlaces()
                            hasReResolvedAddresses = true
                        }
                    }
                    
                    // Fix incomplete addresses one time
                    if !hasFixedIncompleteAddresses {
                        Task {
                            await fixIncompleteAddresses()
                            hasFixedIncompleteAddresses = true
                        }
                    }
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
                .onAppear {
                    if !hasCleanedPlaceNames {
                        cleanupPlaceNames()
                        hasCleanedPlaceNames = true
                    }
                    
                    // Auto re-resolve addresses one time after the update
                    if !hasReResolvedAddresses {
                        Task {
                            await reResolveAddressBasedPlaces()
                            hasReResolvedAddresses = true
                        }
                    }
                    
                    // Fix incomplete addresses one time
                    if !hasFixedIncompleteAddresses {
                        Task {
                            await fixIncompleteAddresses()
                            hasFixedIncompleteAddresses = true
                        }
                    }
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
                .onAppear {
                    if !hasCleanedPlaceNames {
                        cleanupPlaceNames()
                        hasCleanedPlaceNames = true
                    }
                    
                    // Auto re-resolve addresses one time after the update
                    if !hasReResolvedAddresses {
                        Task {
                            await reResolveAddressBasedPlaces()
                            hasReResolvedAddresses = true
                        }
                    }
                    
                    // Fix incomplete addresses one time
                    if !hasFixedIncompleteAddresses {
                        Task {
                            await fixIncompleteAddresses()
                            hasFixedIncompleteAddresses = true
                        }
                    }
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