//
//  JournalDayNavigator.swift
//  Location History
//
//  Created by Assistant on 8/6/25.
//

import SwiftUI

struct JournalDayNavigator: View {
    @Binding var selectedDate: Date
    let availableDates: [Date]
    @State private var showingDatePicker = false
    
    private var quickDates: [(String, Date)] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today)!
        
        var dates: [(String, Date)] = []
        
        // Add Today if there are visits
        if availableDates.contains(where: { calendar.isDateInToday($0) }) {
            dates.append(("Today", today))
        }
        
        // Add Yesterday if there are visits
        if availableDates.contains(where: { calendar.isDateInYesterday($0) }) {
            dates.append(("Yesterday", yesterday))
        }
        
        // Add last 5 days with visits
        for i in 2..<7 {
            if let date = calendar.date(byAdding: .day, value: -i, to: today) {
                if availableDates.contains(where: { calendar.isDate($0, inSameDayAs: date) }) {
                    let formatter = DateFormatter()
                    formatter.dateFormat = "EEEE"
                    dates.append((formatter.string(from: date), date))
                }
            }
        }
        
        return dates
    }
    
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(quickDates, id: \.1) { label, date in
                    Button(action: {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                            selectedDate = date
                        }
                    }) {
                        VStack(spacing: 4) {
                            Text(label)
                                .font(.system(size: 14, weight: isSelected(date) ? .semibold : .regular))
                            
                            if !Calendar.current.isDateInToday(date) && !Calendar.current.isDateInYesterday(date) {
                                Text(formatShortDate(date))
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                            }
                            
                            // Visit count dot
                            let visitCount = countVisits(for: date)
                            if visitCount > 0 {
                                HStack(spacing: 2) {
                                    ForEach(0..<min(visitCount, 3), id: \.self) { _ in
                                        Circle()
                                            .fill(isSelected(date) ? Color.white : Color.blue)
                                            .frame(width: 4, height: 4)
                                    }
                                    if visitCount > 3 {
                                        Text("+\(visitCount - 3)")
                                            .font(.system(size: 9))
                                            .foregroundColor(isSelected(date) ? .white : .blue)
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(
                            Capsule()
                                .fill(isSelected(date) ? Color.blue : Color.gray.opacity(0.1))
                        )
                        .foregroundColor(isSelected(date) ? .white : .primary)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
                
                // Calendar button for older dates
                Button(action: {
                    showingDatePicker = true
                }) {
                    Image(systemName: "calendar")
                        .font(.system(size: 16))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(
                            Capsule()
                                .stroke(Color.gray.opacity(0.3), lineWidth: 1)
                        )
                        .foregroundColor(.secondary)
                }
            }
            .padding(.horizontal)
        }
        .frame(height: 60)
        .background(Color(.systemBackground))
        .sheet(isPresented: $showingDatePicker) {
            NavigationStack {
                DatePicker(
                    "Select Date",
                    selection: $selectedDate,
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
                            showingDatePicker = false
                        }
                    }
                }
            }
        }
    }
    
    private func isSelected(_ date: Date) -> Bool {
        Calendar.current.isDate(selectedDate, inSameDayAs: date)
    }
    
    private func formatShortDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        return formatter.string(from: date)
    }
    
    private func countVisits(for date: Date) -> Int {
        // This would count actual visits for the date
        // For now returning a placeholder
        return availableDates.filter { 
            Calendar.current.isDate($0, inSameDayAs: date) 
        }.count
    }
}