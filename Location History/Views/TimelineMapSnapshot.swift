//
//  TimelineMapSnapshot.swift
//  Location History
//
//  Created by Assistant on 8/6/25.
//

import SwiftUI
import MapKit

struct TimelineMapSnapshot: View {
    let visits: [LocationVisit]
    @State private var mapRegion: MKCoordinateRegion?
    @State private var snapshotImage: UIImage?
    
    var body: some View {
        ZStack {
            if let image = snapshotImage {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .clipped()
            } else {
                // Loading state
                Color(.systemGray6)
                    .overlay(
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle())
                    )
            }
            
            // Re-center button overlay (Google Maps style)
            VStack {
                Spacer()
                HStack {
                    Spacer()
                    Button(action: recenterMap) {
                        HStack(spacing: 4) {
                            Image(systemName: "location.fill")
                                .font(.system(size: 12, weight: .medium))
                            Text("Re-center")
                                .font(.system(size: 13, weight: .medium))
                        }
                        .foregroundColor(.blue)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 18)
                                .fill(Color.white)
                                .shadow(color: .black.opacity(0.15), radius: 3, x: 0, y: 1)
                        )
                    }
                    .buttonStyle(PlainButtonStyle())
                    .padding(16)
                }
            }
        }
        .onAppear {
            generateSnapshot()
        }
        .onChange(of: visits) { _ in
            generateSnapshot()
        }
    }
    
    private func generateSnapshot() {
        guard !visits.isEmpty else { return }
        
        // Calculate region to show all visits
        let coordinates = visits.map { $0.coordinate }
        let region = calculateRegion(for: coordinates)
        self.mapRegion = region
        
        // Create snapshot options
        let options = MKMapSnapshotter.Options()
        options.region = region
        options.size = CGSize(width: UIScreen.main.bounds.width, height: 240)
        options.mapType = .standard
        
        // Generate snapshot
        let snapshotter = MKMapSnapshotter(options: options)
        snapshotter.start { snapshot, error in
            guard let snapshot = snapshot, error == nil else {
                print("Failed to generate map snapshot: \(error?.localizedDescription ?? "Unknown error")")
                return
            }
            
            // Draw visit markers on the snapshot
            let image = drawMarkers(on: snapshot)
            
            DispatchQueue.main.async {
                self.snapshotImage = image
            }
        }
    }
    
    private func drawMarkers(on snapshot: MKMapSnapshotter.Snapshot) -> UIImage {
        let image = snapshot.image
        
        UIGraphicsBeginImageContextWithOptions(image.size, true, image.scale)
        image.draw(at: .zero)
        
        guard let context = UIGraphicsGetCurrentContext() else {
            return image
        }
        
        // Draw markers for each visit
        for (index, visit) in visits.enumerated() {
            let point = snapshot.point(for: visit.coordinate)
            
            // Determine marker type
            let isHome = visit.placeName.lowercased().contains("home")
            
            if isHome {
                drawHomeMarker(at: point, in: context)
            } else {
                drawPlaceMarker(at: point, in: context)
            }
        }
        
        let finalImage = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        
        return finalImage ?? image
    }
    
    private func drawHomeMarker(at point: CGPoint, in context: CGContext) {
        // Blue circle background
        context.setFillColor(UIColor.systemBlue.cgColor)
        context.fillEllipse(in: CGRect(x: point.x - 16, y: point.y - 16, width: 32, height: 32))
        
        // White home icon
        context.setFillColor(UIColor.white.cgColor)
        
        // Draw house base
        let houseRect = CGRect(x: point.x - 8, y: point.y - 2, width: 16, height: 12)
        context.fill(houseRect)
        
        // Draw roof as triangle
        let roofPath = UIBezierPath()
        roofPath.move(to: CGPoint(x: point.x, y: point.y - 10))
        roofPath.addLine(to: CGPoint(x: point.x - 10, y: point.y - 2))
        roofPath.addLine(to: CGPoint(x: point.x + 10, y: point.y - 2))
        roofPath.close()
        roofPath.fill()
        
        // Add "Home ()" label if space permits
        let homeLabel = "Home ()" as NSString
        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 12, weight: .medium),
            .foregroundColor: UIColor.darkGray
        ]
        let labelSize = homeLabel.size(withAttributes: attributes)
        let labelRect = CGRect(
            x: point.x - labelSize.width / 2,
            y: point.y + 20,
            width: labelSize.width,
            height: labelSize.height
        )
        homeLabel.draw(in: labelRect, withAttributes: attributes)
    }
    
    private func drawPlaceMarker(at point: CGPoint, in context: CGContext) {
        // Gray circle with white center (Google Maps style)
        
        // Outer gray circle
        context.setFillColor(UIColor.systemGray2.cgColor)
        context.fillEllipse(in: CGRect(x: point.x - 12, y: point.y - 12, width: 24, height: 24))
        
        // White inner circle
        context.setFillColor(UIColor.white.cgColor)
        context.fillEllipse(in: CGRect(x: point.x - 8, y: point.y - 8, width: 16, height: 16))
        
        // Small gray center dot
        context.setFillColor(UIColor.systemGray.cgColor)
        context.fillEllipse(in: CGRect(x: point.x - 3, y: point.y - 3, width: 6, height: 6))
    }
    
    private func calculateRegion(for coordinates: [CLLocationCoordinate2D]) -> MKCoordinateRegion {
        guard !coordinates.isEmpty else {
            return MKCoordinateRegion()
        }
        
        var minLat = coordinates[0].latitude
        var maxLat = coordinates[0].latitude
        var minLon = coordinates[0].longitude
        var maxLon = coordinates[0].longitude
        
        for coordinate in coordinates {
            minLat = min(minLat, coordinate.latitude)
            maxLat = max(maxLat, coordinate.latitude)
            minLon = min(minLon, coordinate.longitude)
            maxLon = max(maxLon, coordinate.longitude)
        }
        
        let center = CLLocationCoordinate2D(
            latitude: (minLat + maxLat) / 2,
            longitude: (minLon + maxLon) / 2
        )
        
        let span = MKCoordinateSpan(
            latitudeDelta: max(0.005, (maxLat - minLat) * 1.3),
            longitudeDelta: max(0.005, (maxLon - minLon) * 1.3)
        )
        
        return MKCoordinateRegion(center: center, span: span)
    }
    
    private func recenterMap() {
        generateSnapshot()
    }
}