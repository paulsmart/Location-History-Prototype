//
//  TimelineTransportRow.swift
//  Location History
//
//  Created by Assistant on 8/6/25.
//

import SwiftUI

struct TimelineTransportRow: View {
    let transport: TransportSegment
    
    private var distanceDisplay: String {
        let meters = transport.distance
        if meters < 1000 {
            return String(format: "%.0f ft", meters * 3.28084) // Convert to feet for short distances
        } else {
            let miles = meters / 1609.34
            return String(format: "%.1f mi", miles)
        }
    }
    
    private var durationDisplay: String {
        let minutes = Int(transport.duration / 60)
        if minutes < 60 {
            return "\(minutes) min"
        } else {
            let hours = minutes / 60
            let remainingMinutes = minutes % 60
            if remainingMinutes == 0 {
                return "\(hours) hr"
            } else {
                return "\(hours) hr \(remainingMinutes) min"
            }
        }
    }
    
    private var timeRangeDisplay: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        return "\(formatter.string(from: transport.startTime)) – \(formatter.string(from: transport.endTime))"
    }
    
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            // Icon
            ZStack {
                Circle()
                    .fill(Color.gray.opacity(0.1))
                    .frame(width: 40, height: 40)
                
                Image(systemName: transport.mode.icon)
                    .font(.system(size: 18))
                    .foregroundColor(.gray)
            }
            
            // Content
            VStack(alignment: .leading, spacing: 4) {
                // Transport mode
                Text(transport.mode.label)
                    .font(.system(size: 16))
                    .foregroundColor(.primary)
                
                // Distance and duration
                HStack(spacing: 4) {
                    Text(distanceDisplay)
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                    
                    Text("•")
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                    
                    Text(durationDisplay)
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                }
                
                // Time range
                Text(timeRangeDisplay)
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            // Menu button (for consistency, though may not have actions)
            Button(action: {}) {
                Image(systemName: "ellipsis")
                    .font(.system(size: 16))
                    .foregroundColor(.secondary)
                    .frame(width: 24, height: 24)
            }
            .disabled(true)
            .opacity(0.3)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }
}