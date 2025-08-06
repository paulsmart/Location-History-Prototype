//
//  TimelineView.swift
//  Location History
//
//  Created by Paul Smart on 8/4/25.
//

import SwiftUI
import Combine
import SwiftData

struct TimelineView: View {
    let visits: [LocationVisit]
    @ObservedObject var trackingService: LocationTrackingService
    @Environment(\.modelContext) private var modelContext
    @State private var selectedVisit: LocationVisit?
    @State private var showingDetails = false
    @State private var searchText = ""
    @State private var showingFilters = false
    @State private var filterStartDate: Date?
    @State private var filterEndDate: Date?
    @State private var filterMinDuration: TimeInterval = 0
    @State private var filterCategories: Set<String> = []
    @State private var showingDeleteConfirmation = false
    @State private var visitToDelete: LocationVisit?
    @State private var selectedDate = Calendar.current.startOfDay(for: Date())
    @State private var scrollToDate: Date?
    @AppStorage("timelineSelectedDate") private var savedDateString = ""
    
    // Performance: Debounced search
    @State private var debouncedSearchText = ""
    @State private var searchDebounceTimer: Timer?
    
    // Performance: Cached filtered results
    @State private var cachedFilteredVisits: [LocationVisit] = []
    @State private var cachedGroupedVisits: [(Date, [LocationVisit])] = []
    
    var filteredVisits: [LocationVisit] {
        cachedFilteredVisits
    }
    
    var groupedVisits: [(Date, [LocationVisit])] {
        cachedGroupedVisits
    }
    
    var activeFilterCount: Int {
        var count = 0
        if !searchText.isEmpty { count += 1 }
        if filterStartDate != nil || filterEndDate != nil { count += 1 }
        if filterMinDuration > 0 { count += 1 }
        if !filterCategories.isEmpty { count += 1 }
        return count
    }
    
    var body: some View {
        VStack(spacing: 0) {
            // Search and filter bar
            VStack(spacing: 12) {
                HStack {
                    HStack {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(.secondary)
                        TextField("Search places...", text: $searchText)
                            .textFieldStyle(.plain)
                            .onChange(of: searchText) { newValue in
                                // Debounce search input
                                searchDebounceTimer?.invalidate()
                                searchDebounceTimer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: false) { _ in
                                    debouncedSearchText = newValue
                                }
                            }
                    }
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color(.systemGray6)))
                    
                    Button(action: { showingFilters = true }) {
                        HStack(spacing: 4) {
                            Image(systemName: "line.3.horizontal.decrease.circle")
                            if activeFilterCount > 0 {
                                Text("\(activeFilterCount)")
                                    .font(.caption)
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Color.blue))
                            }
                        }
                    }
                    .foregroundColor(activeFilterCount > 0 ? .blue : .primary)
                }
                
                if activeFilterCount > 0 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            if filterStartDate != nil || filterEndDate != nil {
                                FilterChip(
                                    title: formatDateRange(),
                                    onRemove: {
                                        filterStartDate = nil
                                        filterEndDate = nil
                                    }
                                )
                            }
                            
                            if filterMinDuration > 0 {
                                FilterChip(
                                    title: ">\(Int(filterMinDuration/60))min",
                                    onRemove: { filterMinDuration = 0 }
                                )
                            }
                            
                            ForEach(Array(filterCategories), id: \.self) { category in
                                FilterChip(
                                    title: formatCategory(category),
                                    onRemove: { filterCategories.remove(category) }
                                )
                            }
                        }
                    }
                }
            }
            .padding()
            
            // Date navigation header
            CompactDateNavigator(
                selectedDate: $selectedDate,
                visits: filteredVisits,
                onDateSelected: { date in
                    scrollToDate = date
                }
            )
            
            ScrollViewReader { proxy in
                // Use LazyVStack for better performance
                ScrollView {
                    LazyVStack(spacing: 20) {
                        // Active visit if tracking
                        if let activeVisit = trackingService.activeVisit {
                            ActiveVisitCard(visit: activeVisit)
                                .padding(.horizontal)
                        }
                    
                    // Empty state
                    if filteredVisits.isEmpty && trackingService.activeVisit == nil {
                        EmptyStateView(
                            activeFilterCount: activeFilterCount,
                            trackingService: trackingService,
                            onClearFilters: clearAllFilters
                        )
                    }
                    
                    // Historical visits - using LazyVStack for performance
                    ForEach(groupedVisits, id: \.0) { date, dayVisits in
                        VStack(alignment: .leading, spacing: 12) {
                            // Date header with ID for scrolling
                            HStack {
                                Text(date.formatted(.dateTime.weekday(.wide).month().day()))
                                    .font(.headline)
                                    .foregroundColor(.secondary)
                                
                                if Calendar.current.isDateInToday(date) {
                                    Text("Today")
                                        .font(.caption)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(Color.blue.opacity(0.2)))
                                        .foregroundColor(.blue)
                                }
                                
                                Spacer()
                                
                                Text("\(dayVisits.count) visits")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            .padding(.horizontal)
                            .id(date) // Important for ScrollViewReader
                            
                            // Visits for this day
                            ForEach(dayVisits) { visit in
                                LocationTimelineItem(visit: visit)
                                    .padding(.horizontal)
                                    .contentShape(Rectangle())
                                    .onTapGesture {
                                        selectedVisit = visit
                                        // Small delay to ensure the binding is set properly
                                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                                            showingDetails = true
                                        }
                                    }
                                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                        Button(role: .destructive) {
                                            deleteVisit(visit)
                                        } label: {
                                            Label("Delete", systemImage: "trash")
                                        }
                                    }
                            }
                        }
                        .padding(.vertical, 8)
                    }
                    }
                    .padding(.vertical)
                }
                .onChange(of: scrollToDate) { newDate in
                    if let date = newDate {
                        withAnimation(.easeInOut(duration: 0.3)) {
                            proxy.scrollTo(date, anchor: .top)
                        }
                    }
                }
                .onAppear {
                    // Restore saved date on appear
                    if !savedDateString.isEmpty,
                       let savedDate = ISO8601DateFormatter().date(from: savedDateString) {
                        selectedDate = Calendar.current.startOfDay(for: savedDate)
                    }
                    
                    // Initial filter update
                    updateFilteredVisits()
                    
                    // Scroll to selected date on appear
                    if let firstVisitDate = groupedVisits.first(where: { Calendar.current.isDate($0.0, inSameDayAs: selectedDate) })?.0 {
                        proxy.scrollTo(firstVisitDate, anchor: .top)
                    }
                }
                .onChange(of: selectedDate) { newDate in
                    // Save selected date when it changes
                    savedDateString = ISO8601DateFormatter().string(from: newDate)
                }
            }
        }
        .sheet(isPresented: $showingDetails) {
            if let visit = selectedVisit {
                VisitDetailView(visit: visit, configuration: trackingService.configuration)
            }
        }
        .sheet(isPresented: $showingFilters) {
            FilterView(
                startDate: $filterStartDate,
                endDate: $filterEndDate,
                minDuration: $filterMinDuration,
                categories: $filterCategories,
                availableCategories: getAllCategories()
            )
        }
        // Update filters when any filter changes
        .onChange(of: debouncedSearchText) { _ in updateFilteredVisits() }
        .onChange(of: filterStartDate) { _ in updateFilteredVisits() }
        .onChange(of: filterEndDate) { _ in updateFilteredVisits() }
        .onChange(of: filterMinDuration) { _ in updateFilteredVisits() }
        .onChange(of: filterCategories) { _ in updateFilteredVisits() }
        .onChange(of: visits) { _ in updateFilteredVisits() }
    }
    
    private func updateFilteredVisits() {
        // Perform filtering on background queue for performance
        Task.detached(priority: .userInitiated) {
            let filtered = self.visits.filter { visit in
                // Text search
                if !self.debouncedSearchText.isEmpty {
                    let searchLower = self.debouncedSearchText.lowercased()
                    let matchesName = visit.placeName.lowercased().contains(searchLower)
                    let matchesAddress = visit.address?.lowercased().contains(searchLower) ?? false
                    let matchesCategory = visit.placeCategory?.lowercased().contains(searchLower) ?? false
                    
                    if !matchesName && !matchesAddress && !matchesCategory {
                        return false
                    }
                }
                
                // Date filter
                if let startDate = self.filterStartDate {
                    if visit.arrivalDate < startDate {
                        return false
                    }
                }
                
                if let endDate = self.filterEndDate {
                    if visit.arrivalDate > endDate {
                        return false
                    }
                }
                
                // Duration filter
                if self.filterMinDuration > 0 {
                    if let duration = visit.duration, duration < self.filterMinDuration {
                        return false
                    }
                }
                
                // Category filter
                if !self.filterCategories.isEmpty {
                    if let category = visit.placeCategory {
                        if !self.filterCategories.contains(category) {
                            return false
                        }
                    } else {
                        return false
                    }
                }
                
                return true
            }
            
            let grouped = Dictionary(grouping: filtered) { visit in
                Calendar.current.startOfDay(for: visit.arrivalDate)
            }
            let sortedGroups = grouped.sorted { $0.key > $1.key }
            
            await MainActor.run {
                self.cachedFilteredVisits = filtered
                self.cachedGroupedVisits = sortedGroups
            }
        }
    }
    
    private func clearAllFilters() {
        searchText = ""
        debouncedSearchText = ""
        filterStartDate = nil
        filterEndDate = nil
        filterMinDuration = 0
        filterCategories.removeAll()
    }
    
    private func formatDateRange() -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        
        if let start = filterStartDate, let end = filterEndDate {
            return "\(formatter.string(from: start)) - \(formatter.string(from: end))"
        } else if let start = filterStartDate {
            return "After \(formatter.string(from: start))"
        } else if let end = filterEndDate {
            return "Before \(formatter.string(from: end))"
        }
        return ""
    }
    
    private func formatCategory(_ category: String) -> String {
        category
            .replacingOccurrences(of: "MKPOICategory", with: "")
            .replacingOccurrences(of: "_", with: " ")
            .capitalized
    }
    
    private func getAllCategories() -> [String] {
        let categories = visits.compactMap { $0.placeCategory }
        return Array(Set(categories)).sorted()
    }
    
    private func deleteVisit(_ visit: LocationVisit) {
        // If this is the active visit, clear it from tracking service
        if trackingService.activeVisit?.id == visit.id {
            trackingService.activeVisit = nil
        }
        
        // Delete from model context
        modelContext.delete(visit)
        
        // Save changes
        do {
            try modelContext.save()
        } catch {
            print("Failed to delete visit: \(error)")
        }
    }
}

// MARK: - Empty State View
struct EmptyStateView: View {
    let activeFilterCount: Int
    let trackingService: LocationTrackingService
    let onClearFilters: () -> Void
    
    var body: some View {
        VStack(spacing: 16) {
            if activeFilterCount > 0 {
                // No results with filters
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 60))
                    .foregroundColor(.gray)
                
                Text("No Matching Visits")
                    .font(.title2)
                    .fontWeight(.semibold)
                
                Text("Try adjusting your filters to see more results.")
                    .font(.body)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
                
                Button("Clear Filters", action: onClearFilters)
                    .buttonStyle(.bordered)
                    .padding(.top)
            } else {
                // No visits at all
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 60))
                    .foregroundColor(.gray)
                
                Text("No Location History Yet")
                    .font(.title2)
                    .fontWeight(.semibold)
                
                Text("Start tracking to build your location history. Visit locations for at least \(Int(trackingService.configuration.minimumVisitDuration / 60)) minutes to record them.")
                    .font(.body)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
                
                if trackingService.isTracking {
                    HStack {
                        ProgressView()
                            .scaleEffect(0.8)
                        Text("Currently tracking...")
                            .font(.caption)
                            .foregroundColor(.blue)
                    }
                    .padding(.top)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
    }
}

// MARK: - Timeline Item
struct LocationTimelineItem: View {
    let visit: LocationVisit
    
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            // Visual indicator
            VStack(spacing: 4) {
                Circle()
                    .fill(visit.confidence.color)
                    .frame(width: 12, height: 12)
                    .overlay(
                        Circle()
                            .stroke(visit.confidence.color.opacity(0.3), lineWidth: 8)
                            .scaleEffect(visit.isActive ? 1.5 : 1.0)
                            .animation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true), value: visit.isActive)
                    )
                
                Rectangle()
                    .fill(Color.secondary.opacity(0.3))
                    .frame(width: 2)
                    .opacity(visit.isActive ? 0 : 1)
            }
            
            // Use the new comprehensive location info view
            LocationInfoView(visit: visit)
            
            Spacer()
        }
        .padding(.vertical, 8)
    }
    
    private func formatDuration(_ duration: TimeInterval) -> String {
        let hours = Int(duration) / 3600
        let minutes = (Int(duration) % 3600) / 60
        
        if hours > 0 {
            return "\(hours)h \(minutes)m"
        } else {
            return "\(minutes)m"
        }
    }
}

// MARK: - Active Visit Card
struct ActiveVisitCard: View {
    let visit: LocationVisit
    @State private var elapsedTime = TimeInterval(0)
    
    // Reduced timer frequency for performance
    let timer = Timer.publish(every: 5, on: .main, in: .common).autoconnect()
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Currently at")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    
                    Text(visit.placeName)
                        .font(.headline)
                }
                
                Spacer()
                
                // Live duration
                Text(formatDuration(elapsedTime))
                    .font(.title3)
                    .monospacedDigit()
                    .foregroundColor(.blue)
            }
            
            HStack {
                Label("Arrived \(visit.arrivalDate.formatted(date: .omitted, time: .shortened))", 
                      systemImage: "arrow.down.circle")
                    .font(.caption)
                    .foregroundColor(.secondary)
                
                Spacer()
                
                // Accuracy indicator
                HStack(spacing: 4) {
                    Circle()
                        .fill(Color.green)
                        .frame(width: 8, height: 8)
                    Text("±\(Int(visit.horizontalAccuracy))m")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.green.opacity(0.1))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.green, lineWidth: 2)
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
        let hours = Int(duration) / 3600
        let minutes = (Int(duration) % 3600) / 60
        let seconds = Int(duration) % 60
        
        if hours > 0 {
            return String(format: "%02d:%02d:%02d", hours, minutes, seconds)
        } else {
            return String(format: "%02d:%02d", minutes, seconds)
        }
    }
}

// MARK: - Filter Chip
struct FilterChip: View {
    let title: String
    let onRemove: () -> Void
    
    var body: some View {
        HStack(spacing: 4) {
            Text(title)
                .font(.caption)
            Button(action: onRemove) {
                Image(systemName: "xmark.circle.fill")
                    .font(.caption)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill(Color.blue.opacity(0.1)))
        .foregroundColor(.blue)
    }
}

// MARK: - Filter View
struct FilterView: View {
    @Binding var startDate: Date?
    @Binding var endDate: Date?
    @Binding var minDuration: TimeInterval
    @Binding var categories: Set<String>
    let availableCategories: [String]
    @Environment(\.dismiss) private var dismiss
    
    @State private var showStartDatePicker = false
    @State private var showEndDatePicker = false
    @State private var tempStartDate = Date()
    @State private var tempEndDate = Date()
    
    var body: some View {
        NavigationStack {
            Form {
                // Date Range Section
                Section("Date Range") {
                    HStack {
                        Text("Start Date")
                        Spacer()
                        if let date = startDate {
                            Text(date.formatted(date: .abbreviated, time: .omitted))
                                .foregroundColor(.blue)
                        } else {
                            Text("Any")
                                .foregroundColor(.secondary)
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        tempStartDate = startDate ?? Date()
                        showStartDatePicker = true
                    }
                    
                    HStack {
                        Text("End Date")
                        Spacer()
                        if let date = endDate {
                            Text(date.formatted(date: .abbreviated, time: .omitted))
                                .foregroundColor(.blue)
                        } else {
                            Text("Any")
                                .foregroundColor(.secondary)
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        tempEndDate = endDate ?? Date()
                        showEndDatePicker = true
                    }
                    
                    if startDate != nil || endDate != nil {
                        Button("Clear Date Range") {
                            startDate = nil
                            endDate = nil
                        }
                        .foregroundColor(.red)
                    }
                }
                
                // Duration Section
                Section("Minimum Duration") {
                    Picker("Duration", selection: $minDuration) {
                        Text("Any").tag(TimeInterval(0))
                        Text("5 minutes").tag(TimeInterval(300))
                        Text("15 minutes").tag(TimeInterval(900))
                        Text("30 minutes").tag(TimeInterval(1800))
                        Text("1 hour").tag(TimeInterval(3600))
                        Text("2 hours").tag(TimeInterval(7200))
                    }
                }
                
                // Categories Section
                if !availableCategories.isEmpty {
                    Section("Categories") {
                        ForEach(availableCategories, id: \.self) { category in
                            HStack {
                                Text(formatCategory(category))
                                Spacer()
                                if categories.contains(category) {
                                    Image(systemName: "checkmark")
                                        .foregroundColor(.blue)
                                }
                            }
                            .contentShape(Rectangle())
                            .onTapGesture {
                                if categories.contains(category) {
                                    categories.remove(category)
                                } else {
                                    categories.insert(category)
                                }
                            }
                        }
                        
                        if !categories.isEmpty {
                            Button("Clear Categories") {
                                categories.removeAll()
                            }
                            .foregroundColor(.red)
                        }
                    }
                }
                
                // Clear All Section
                if startDate != nil || endDate != nil || minDuration > 0 || !categories.isEmpty {
                    Section {
                        Button("Clear All Filters") {
                            startDate = nil
                            endDate = nil
                            minDuration = 0
                            categories.removeAll()
                            dismiss()
                        }
                        .foregroundColor(.red)
                    }
                }
            }
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
        .sheet(isPresented: $showStartDatePicker) {
            DatePickerSheet(
                date: $tempStartDate,
                onSave: { startDate = tempStartDate }
            )
        }
        .sheet(isPresented: $showEndDatePicker) {
            DatePickerSheet(
                date: $tempEndDate,
                onSave: { endDate = tempEndDate }
            )
        }
    }
    
    private func formatCategory(_ category: String) -> String {
        category
            .replacingOccurrences(of: "MKPOICategory", with: "")
            .replacingOccurrences(of: "_", with: " ")
            .capitalized
    }
}

// MARK: - Date Picker Sheet
struct DatePickerSheet: View {
    @Binding var date: Date
    let onSave: () -> Void
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationStack {
            DatePicker(
                "Select Date",
                selection: $date,
                displayedComponents: .date
            )
            .datePickerStyle(.graphical)
            .padding()
            .navigationTitle("Select Date")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Save") {
                        onSave()
                        dismiss()
                    }
                }
            }
        }
    }
}