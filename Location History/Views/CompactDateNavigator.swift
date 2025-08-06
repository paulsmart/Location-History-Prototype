//
//  CompactDateNavigator.swift
//  Location History
//
//  Created by Assistant on 8/6/25.
//

import SwiftUI

struct CompactDateNavigator: View {
    @Binding var selectedDate: Date
    let visits: [LocationVisit]
    let onDateSelected: (Date) -> Void
    
    @State private var showingDatePicker = false
    
    // Compute visits for selected date
    private var visitsForSelectedDate: [LocationVisit] {
        let calendar = Calendar.current
        let selectedDay = calendar.startOfDay(for: selectedDate)
        return visits.filter { visit in
            calendar.startOfDay(for: visit.arrivalDate) == selectedDay
        }
    }
    
    // Compute total duration for the day
    private var totalDuration: TimeInterval {
        visitsForSelectedDate.reduce(0) { total, visit in
            total + (visit.duration ?? 0)
        }
    }
    
    // Get all dates with visits
    private var datesWithVisits: Set<Date> {
        Set(visits.map { visit in
            Calendar.current.startOfDay(for: visit.arrivalDate)
        })
    }
    
    // Check if previous day exists with visits
    private var previousDayWithVisits: Date? {
        let calendar = Calendar.current
        var currentDay = calendar.date(byAdding: .day, value: -1, to: selectedDate) ?? selectedDate
        
        // Look back up to 30 days
        for _ in 0..<30 {
            let dayStart = calendar.startOfDay(for: currentDay)
            if datesWithVisits.contains(dayStart) {
                return dayStart
            }
            currentDay = calendar.date(byAdding: .day, value: -1, to: currentDay) ?? currentDay
        }
        return nil
    }
    
    // Check if next day exists with visits
    private var nextDayWithVisits: Date? {
        let calendar = Calendar.current
        var currentDay = calendar.date(byAdding: .day, value: 1, to: selectedDate) ?? selectedDate
        let today = calendar.startOfDay(for: Date())
        
        // Don't go beyond today
        while currentDay <= today {
            let dayStart = calendar.startOfDay(for: currentDay)
            if datesWithVisits.contains(dayStart) {
                return dayStart
            }
            currentDay = calendar.date(byAdding: .day, value: 1, to: currentDay) ?? currentDay
        }
        return nil
    }
    
    var body: some View {
        VStack(spacing: 8) {
            // Navigation controls
            HStack {
                // Previous day button
                Button(action: navigateToPreviousDay) {
                    Image(systemName: "chevron.left")
                        .font(.title3)
                        .fontWeight(.medium)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .disabled(previousDayWithVisits == nil)
                .opacity(previousDayWithVisits == nil ? 0.3 : 1.0)
                
                Spacer()
                
                // Date display (tappable)
                Button(action: { showingDatePicker = true }) {
                    VStack(spacing: 2) {
                        HStack(spacing: 4) {
                            Text(selectedDate.formatted(.dateTime.weekday(.wide).month().day().year()))
                                .font(.headline)
                            Image(systemName: "chevron.down.circle.fill")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        
                        if !visitsForSelectedDate.isEmpty {
                            Text("\(visitsForSelectedDate.count) visits • \(formatDuration(totalDuration))")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        } else {
                            Text("No visits")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }
                .foregroundColor(.primary)
                
                Spacer()
                
                // Next day button
                Button(action: navigateToNextDay) {
                    Image(systemName: "chevron.right")
                        .font(.title3)
                        .fontWeight(.medium)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .disabled(nextDayWithVisits == nil)
                .opacity(nextDayWithVisits == nil ? 0.3 : 1.0)
            }
            .padding(.horizontal)
            
            // Today button (shown when not on today)
            if !Calendar.current.isDateInToday(selectedDate) {
                Button(action: navigateToToday) {
                    Label("Today", systemImage: "arrow.uturn.forward")
                        .font(.caption)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Color.blue.opacity(0.1)))
                        .foregroundColor(.blue)
                }
            }
        }
        .padding(.vertical, 8)
        .background(.regularMaterial)
        .sheet(isPresented: $showingDatePicker) {
            JournalDatePickerSheet(
                selectedDate: $selectedDate,
                datesWithVisits: datesWithVisits,
                onDateSelected: { date in
                    selectedDate = date
                    onDateSelected(date)
                }
            )
        }
    }
    
    private func navigateToPreviousDay() {
        if let previousDay = previousDayWithVisits {
            withAnimation(.easeInOut(duration: 0.3)) {
                selectedDate = previousDay
                onDateSelected(previousDay)
            }
            
            // Haptic feedback
            let impactFeedback = UIImpactFeedbackGenerator(style: .light)
            impactFeedback.impactOccurred()
        }
    }
    
    private func navigateToNextDay() {
        if let nextDay = nextDayWithVisits {
            withAnimation(.easeInOut(duration: 0.3)) {
                selectedDate = nextDay
                onDateSelected(nextDay)
            }
            
            // Haptic feedback
            let impactFeedback = UIImpactFeedbackGenerator(style: .light)
            impactFeedback.impactOccurred()
        }
    }
    
    private func navigateToToday() {
        let today = Calendar.current.startOfDay(for: Date())
        withAnimation(.easeInOut(duration: 0.3)) {
            selectedDate = today
            onDateSelected(today)
        }
        
        // Haptic feedback
        let impactFeedback = UIImpactFeedbackGenerator(style: .medium)
        impactFeedback.impactOccurred()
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

// MARK: - Journal Date Picker Sheet
struct JournalDatePickerSheet: View {
    @Binding var selectedDate: Date
    let datesWithVisits: Set<Date>
    let onDateSelected: (Date) -> Void
    @Environment(\.dismiss) private var dismiss
    
    @State private var tempDate: Date
    
    init(selectedDate: Binding<Date>, datesWithVisits: Set<Date>, onDateSelected: @escaping (Date) -> Void) {
        self._selectedDate = selectedDate
        self.datesWithVisits = datesWithVisits
        self.onDateSelected = onDateSelected
        self._tempDate = State(initialValue: selectedDate.wrappedValue)
    }
    
    var body: some View {
        NavigationStack {
            VStack {
                // Calendar picker
                DatePicker(
                    "Select Date",
                    selection: $tempDate,
                    in: ...Date(), // Can't select future dates
                    displayedComponents: .date
                )
                .datePickerStyle(.graphical)
                .padding()
                
                // Show if selected date has visits
                if datesWithVisits.contains(Calendar.current.startOfDay(for: tempDate)) {
                    Label("Has visits", systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundColor(.green)
                        .padding(.bottom)
                } else {
                    Label("No visits on this date", systemImage: "xmark.circle")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .padding(.bottom)
                }
                
                Spacer()
            }
            .navigationTitle("Select Date")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        selectedDate = tempDate
                        onDateSelected(tempDate)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }
}

#Preview {
    CompactDateNavigator(
        selectedDate: .constant(Date()),
        visits: [],
        onDateSelected: { _ in }
    )
}