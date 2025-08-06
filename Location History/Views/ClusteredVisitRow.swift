//
//  ClusteredVisitRow.swift
//  Location History
//
//  Created by Assistant on 8/6/25.
//

import SwiftUI

struct ClusteredVisitRow: View {
    let cluster: VisitCluster
    @State private var isExpanded = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Main row for cluster
            HStack(alignment: .top, spacing: 12) {
                // Time column
                VStack(alignment: .trailing, spacing: 2) {
                    Text(formatTime(cluster.primaryVisit.arrivalDate))
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(.primary)
                    
                    if cluster.totalDuration > 60 {
                        Text(formatDuration(cluster.totalDuration))
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                    }
                }
                .frame(width: 65, alignment: .trailing)
                
                // Cluster information
                VStack(alignment: .leading, spacing: 4) {
                    if cluster.visits.count > 1 {
                        // Show cluster indicator
                        HStack(spacing: 6) {
                            Image(systemName: "square.stack.3d.up")
                                .font(.system(size: 14))
                                .foregroundColor(.blue)
                            
                            Text(cluster.clusterDescription)
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(.primary)
                                .lineLimit(1)
                        }
                    } else {
                        // Single visit
                        Text(cluster.primaryVisit.placeName)
                            .font(.system(size: 16))
                            .foregroundColor(.primary)
                            .lineLimit(1)
                    }
                    
                    // Show individual stops if expanded
                    if isExpanded && cluster.visits.count > 1 {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(cluster.visits) { visit in
                                HStack(spacing: 8) {
                                    Circle()
                                        .fill(Color.blue.opacity(0.3))
                                        .frame(width: 4, height: 4)
                                    
                                    Text(visit.placeName)
                                        .font(.system(size: 14))
                                        .foregroundColor(.secondary)
                                    
                                    if let duration = visit.duration, duration > 60 {
                                        Text("(\(formatShortDuration(duration)))")
                                            .font(.system(size: 12))
                                            .foregroundColor(.secondary.opacity(0.7))
                                    }
                                }
                                .padding(.leading, 20)
                            }
                        }
                        .padding(.top, 4)
                    }
                }
                
                Spacer()
                
                // Expand/collapse for clusters
                if cluster.visits.count > 1 {
                    Button(action: {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                            isExpanded.toggle()
                        }
                    }) {
                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 12))
                            .foregroundColor(.blue)
                    }
                    .buttonStyle(PlainButtonStyle())
                } else {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary.opacity(0.3))
                }
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 16)
            .contentShape(Rectangle())
        }
    }
    
    private func formatTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        return formatter.string(from: date)
    }
    
    private func formatDuration(_ duration: TimeInterval) -> String {
        let minutes = Int(duration / 60)
        let hours = minutes / 60
        
        if hours > 0 {
            let remainingMinutes = minutes % 60
            if remainingMinutes == 0 {
                return "\(hours) hr"
            } else {
                return "\(hours)h \(remainingMinutes)m"
            }
        } else {
            return "\(minutes) min"
        }
    }
    
    private func formatShortDuration(_ duration: TimeInterval) -> String {
        let minutes = Int(duration / 60)
        if minutes < 60 {
            return "\(minutes)m"
        } else {
            let hours = minutes / 60
            return "\(hours)h"
        }
    }
}