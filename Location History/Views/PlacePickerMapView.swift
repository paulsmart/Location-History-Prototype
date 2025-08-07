//
//  PlacePickerMapView.swift
//  Location History
//
//  Created by Assistant on 8/7/25.
//

import SwiftUI
import MapKit
import CoreLocation

struct PlacePickerMapView: View {
    let visitLocation: CLLocationCoordinate2D
    let visitAddress: String?
    @State private var showFullScreen = false
    @State private var region: MKCoordinateRegion
    
    init(visitLocation: CLLocationCoordinate2D, visitAddress: String?) {
        self.visitLocation = visitLocation
        self.visitAddress = visitAddress
        self._region = State(initialValue: MKCoordinateRegion(
            center: visitLocation,
            span: MKCoordinateSpan(latitudeDelta: 0.002, longitudeDelta: 0.002)  // Zoom in more to see Apple Maps POIs
        ))
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Address display
            if let address = visitAddress {
                HStack {
                    Image(systemName: "location.fill")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text(address)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                }
                .padding(.horizontal)
            }
            
            ZStack(alignment: .topTrailing) {
                // Use Map with showsBuildings and showsPointsOfInterest to show Apple Maps places
                Map(coordinateRegion: $region, showsUserLocation: false, annotationItems: [visitAnnotation]) { item in
                    MapAnnotation(coordinate: item.coordinate) {
                        // Only show the visit location pin
                        Circle()
                            .fill(Color.blue.opacity(0.3))
                            .frame(width: 30, height: 30)
                            .overlay(
                                Circle()
                                    .fill(Color.blue)
                                    .frame(width: 12, height: 12)
                            )
                            .overlay(
                                Circle()
                                    .stroke(Color.white, lineWidth: 2)
                                    .frame(width: 30, height: 30)
                            )
                    }
                }
                .mapStyle(.standard(elevation: .realistic, pointsOfInterest: .all, showsTraffic: false))
                .cornerRadius(12)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color(.systemGray4), lineWidth: 0.5)
                )
                .allowsHitTesting(true)
                .disabled(false)
                
                // Expand button
                Button(action: { 
                    showFullScreen = true 
                }) {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.primary)
                        .padding(8)
                        .background(.regularMaterial)
                        .clipShape(Circle())
                }
                .padding(8)
            }
        }
        .fullScreenCover(isPresented: $showFullScreen) {
            FullScreenMapView(
                visitLocation: visitLocation,
                visitAddress: visitAddress,
                isPresented: $showFullScreen
            )
        }
    }
    
    private var visitAnnotation: MapAnnotationItem {
        MapAnnotationItem(
            id: UUID(),
            coordinate: visitLocation,
            type: .visitLocation,
            name: "Visit Location"
        )
    }
}

struct MapAnnotationItem: Identifiable {
    let id: UUID
    let coordinate: CLLocationCoordinate2D
    let type: AnnotationType
    let name: String
    
    enum AnnotationType {
        case visitLocation
        case nearbyPlace
    }
}

struct FullScreenMapView: View {
    let visitLocation: CLLocationCoordinate2D
    let visitAddress: String?
    @Binding var isPresented: Bool
    @State private var region: MKCoordinateRegion
    
    init(visitLocation: CLLocationCoordinate2D, visitAddress: String?, isPresented: Binding<Bool>) {
        self.visitLocation = visitLocation
        self.visitAddress = visitAddress
        self._isPresented = isPresented
        self._region = State(initialValue: MKCoordinateRegion(
            center: visitLocation,
            span: MKCoordinateSpan(latitudeDelta: 0.005, longitudeDelta: 0.005)
        ))
    }
    
    var body: some View {
        ZStack {
            Map(coordinateRegion: $region, showsUserLocation: false, annotationItems: [visitAnnotation]) { item in
                MapAnnotation(coordinate: item.coordinate) {
                    Circle()
                        .fill(Color.blue.opacity(0.3))
                        .frame(width: 30, height: 30)
                        .overlay(
                            Circle()
                                .fill(Color.blue)
                                .frame(width: 12, height: 12)
                        )
                        .overlay(
                            Circle()
                                .stroke(Color.white, lineWidth: 2)
                                .frame(width: 30, height: 30)
                        )
                }
            }
            .mapStyle(.standard(elevation: .realistic, pointsOfInterest: .all, showsTraffic: false))
            .ignoresSafeArea()
            
            // Top bar with address and done button
            VStack {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Location Map")
                            .font(.headline)
                            .foregroundColor(.primary)
                        
                        Spacer()
                        
                        Button("Done") {
                            isPresented = false
                        }
                        .font(.body)
                        .fontWeight(.medium)
                    }
                    
                    if let address = visitAddress {
                        HStack {
                            Image(systemName: "location.fill")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Text(address)
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .lineLimit(2)
                        }
                    }
                }
                .padding()
                .background(.regularMaterial)
                
                Spacer()
            }
        }
    }
    
    private var visitAnnotation: MapAnnotationItem {
        MapAnnotationItem(
            id: UUID(),
            coordinate: visitLocation,
            type: .visitLocation,
            name: "Visit Location"
        )
    }
}