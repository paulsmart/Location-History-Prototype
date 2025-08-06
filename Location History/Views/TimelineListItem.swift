//
//  TimelineListItem.swift
//  Location History
//
//  Created by Assistant on 8/6/25.
//

import SwiftUI

struct TimelineListItem: View {
    let visit: LocationVisit
    var isActive: Bool = false
    let onMenuTap: () -> Void
    let onConfirmPlace: () -> Void
    let onEditPlace: () -> Void
    
    private var isHome: Bool {
        visit.placeName.lowercased().contains("home")
    }
    
    private var needsConfirmation: Bool {
        visit.confidence == .low && !visit.hasCustomName
    }
    
    private var placeNameDisplay: String {
        if needsConfirmation {
            return "Visited \(visit.placeName)?"
        } else {
            return visit.placeName + (isHome ? " ()" : "")
        }
    }
    
    private var timeDisplay: String {
        if isActive {
            let formatter = DateFormatter()
            formatter.dateFormat = "h:mm a"
            return "Arrived at \(formatter.string(from: visit.arrivalDate))"
        } else if let departure = visit.departureDate {
            let formatter = DateFormatter()
            formatter.dateFormat = "h:mm a"
            return "\(formatter.string(from: visit.arrivalDate)) – \(formatter.string(from: departure))"
        } else {
            let formatter = DateFormatter()
            formatter.dateFormat = "h:mm a"
            return "Left at \(formatter.string(from: visit.arrivalDate))"
        }
    }
    
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            // Icon
            ZStack {
                Circle()
                    .fill(isHome ? Color.blue.opacity(0.2) : Color.gray.opacity(0.1))
                    .frame(width: 40, height: 40)
                
                Image(systemName: isHome ? "house.fill" : "mappin.circle.fill")
                    .font(.system(size: isHome ? 18 : 20))
                    .foregroundColor(isHome ? .blue : .gray)
            }
            
            // Content
            VStack(alignment: .leading, spacing: 4) {
                // Place name
                Text(placeNameDisplay)
                    .font(.system(size: 16))
                    .foregroundColor(.primary)
                
                // Address if available and not home
                if !isHome, let address = visit.address {
                    Text(address)
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                
                // Time range
                Text(timeDisplay)
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
                
                // Confirmation buttons if needed
                if needsConfirmation {
                    HStack(spacing: 12) {
                        Button(action: onConfirmPlace) {
                            HStack(spacing: 4) {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 12, weight: .medium))
                                Text("Yes")
                                    .font(.system(size: 14, weight: .medium))
                            }
                            .foregroundColor(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 6)
                            .background(Color.teal)
                            .cornerRadius(14)
                        }
                        
                        Button(action: onEditPlace) {
                            HStack(spacing: 4) {
                                Image(systemName: "pencil")
                                    .font(.system(size: 12, weight: .medium))
                                Text("Edit")
                                    .font(.system(size: 14, weight: .medium))
                            }
                            .foregroundColor(.teal)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 6)
                            .background(Color.teal.opacity(0.1))
                            .cornerRadius(14)
                        }
                    }
                    .padding(.top, 4)
                }
            }
            
            Spacer()
            
            // Menu button
            Button(action: onMenuTap) {
                Image(systemName: "ellipsis")
                    .font(.system(size: 16))
                    .foregroundColor(.secondary)
                    .frame(width: 24, height: 24)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }
}