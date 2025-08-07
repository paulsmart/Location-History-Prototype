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
    let nearbyPlaces: [PlacePickerSheet.PlaceOption]
    @Binding var selectedPlace: PlacePickerSheet.PlaceOption?
    @State private var showFullScreen = false
    @State private var region: MKCoordinateRegion
    @FocusState private var isMapFocused: Bool
    
    init(visitLocation: CLLocationCoordinate2D, nearbyPlaces: [PlacePickerSheet.PlaceOption], selectedPlace: Binding<PlacePickerSheet.PlaceOption?>) {
        self.visitLocation = visitLocation
        self.nearbyPlaces = nearbyPlaces
        self._selectedPlace = selectedPlace
        self._region = State(initialValue: MKCoordinateRegion(
            center: visitLocation,
            span: MKCoordinateSpan(latitudeDelta: 0.005, longitudeDelta: 0.005)
        ))
    }
    
    var body: some View {
        ZStack(alignment: .topTrailing) {
            Map(coordinateRegion: $region, showsUserLocation: false, annotationItems: allAnnotations) { item in
                MapAnnotation(coordinate: item.coordinate) {
                    PlaceMapPin(
                        annotation: item,
                        isSelected: selectedPlace?.id == item.id
                    )
                }
            }
            .frame(height: 180)
            .cornerRadius(12)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color(.systemGray4), lineWidth: 0.5)
            )
            .allowsHitTesting(true) // Ensure map is interactive but controlled
            .disabled(false) // Map should be enabled
            
            // Expand button
            Button(action: { 
                print("🗺️ Expand button tapped - showing fullscreen map")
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
        .onChange(of: selectedPlace) { _, newValue in
            if let place = newValue {
                withAnimation(.easeInOut(duration: 0.3)) {
                    region.center = place.coordinate
                }
            }
        }
        .onChange(of: showFullScreen) { _, newValue in
            print("🗺️ showFullScreen changed to: \(newValue)")
            if newValue {
                print("🗺️ Stack trace: \(Thread.callStackSymbols.prefix(10).joined(separator: "\n"))")
            }
        }
        .fullScreenCover(isPresented: $showFullScreen, onDismiss: {
            print("🗺️ Full screen map dismissed")
        }) {
            FullScreenMapView(
                visitLocation: visitLocation,
                nearbyPlaces: nearbyPlaces,
                selectedPlace: $selectedPlace,
                isPresented: $showFullScreen
            )
        }
    }
    
    private var allAnnotations: [MapAnnotationItem] {
        var annotations: [MapAnnotationItem] = []
        
        // Add visit location
        annotations.append(MapAnnotationItem(
            id: UUID(),
            coordinate: visitLocation,
            type: .visitLocation,
            name: "Current Visit",
            place: nil
        ))
        
        // Add nearby places
        for place in nearbyPlaces {
            annotations.append(MapAnnotationItem(
                id: place.id,
                coordinate: place.coordinate,
                type: .nearbyPlace,
                name: place.name,
                place: place
            ))
        }
        
        return annotations
    }
}

struct MapAnnotationItem: Identifiable {
    let id: UUID
    let coordinate: CLLocationCoordinate2D
    let type: AnnotationType
    let name: String
    let place: PlacePickerSheet.PlaceOption?
    
    enum AnnotationType {
        case visitLocation
        case nearbyPlace
    }
}

struct PlaceMapPin: View {
    let annotation: MapAnnotationItem
    let isSelected: Bool
    
    var body: some View {
        ZStack {
            if annotation.type == .visitLocation {
                // Current visit location - blue pulsing pin
                Circle()
                    .fill(Color.blue.opacity(0.3))
                    .frame(width: 30, height: 30)
                    .overlay(
                        Circle()
                            .fill(Color.blue)
                            .frame(width: 12, height: 12)
                    )
                    .scaleEffect(isSelected ? 1.2 : 1.0)
                    .animation(.easeInOut(duration: 0.5).repeatForever(autoreverses: true), value: true)
            } else {
                // Nearby place pin
                Image(systemName: isSelected ? "mappin.circle.fill" : "mappin.circle")
                    .font(.system(size: isSelected ? 24 : 20))
                    .foregroundColor(isSelected ? .red : .gray)
                    .background(
                        Circle()
                            .fill(Color.white)
                            .frame(width: isSelected ? 20 : 16, height: isSelected ? 20 : 16)
                    )
                    .scaleEffect(isSelected ? 1.2 : 1.0)
                    .animation(.spring(response: 0.3), value: isSelected)
            }
        }
    }
}

struct FullScreenMapView: View {
    let visitLocation: CLLocationCoordinate2D
    let nearbyPlaces: [PlacePickerSheet.PlaceOption]
    @Binding var selectedPlace: PlacePickerSheet.PlaceOption?
    @Binding var isPresented: Bool
    @State private var region: MKCoordinateRegion
    
    init(visitLocation: CLLocationCoordinate2D, nearbyPlaces: [PlacePickerSheet.PlaceOption], selectedPlace: Binding<PlacePickerSheet.PlaceOption?>, isPresented: Binding<Bool>) {
        self.visitLocation = visitLocation
        self.nearbyPlaces = nearbyPlaces
        self._selectedPlace = selectedPlace
        self._isPresented = isPresented
        self._region = State(initialValue: MKCoordinateRegion(
            center: visitLocation,
            span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)
        ))
    }
    
    var body: some View {
        ZStack {
            Map(coordinateRegion: $region, showsUserLocation: false, annotationItems: allAnnotations) { item in
                MapAnnotation(coordinate: item.coordinate) {
                    PlaceMapPin(
                        annotation: item,
                        isSelected: selectedPlace?.id == item.id
                    )
                }
            }
            .ignoresSafeArea()
            
            // Top bar with title and done button
            VStack {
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
                .padding()
                .background(.regularMaterial)
                
                Spacer()
            }
            
            // Selected place info card
            if let selected = selectedPlace {
                VStack {
                    Spacer()
                    PlaceInfoCard(place: selected)
                        .padding()
                }
            }
        }
    }
    
    private var allAnnotations: [MapAnnotationItem] {
        var annotations: [MapAnnotationItem] = []
        
        // Add visit location
        annotations.append(MapAnnotationItem(
            id: UUID(),
            coordinate: visitLocation,
            type: .visitLocation,
            name: "Current Visit",
            place: nil
        ))
        
        // Add nearby places
        for place in nearbyPlaces {
            annotations.append(MapAnnotationItem(
                id: place.id,
                coordinate: place.coordinate,
                type: .nearbyPlace,
                name: place.name,
                place: place
            ))
        }
        
        return annotations
    }
}

struct PlaceInfoCard: View {
    let place: PlacePickerSheet.PlaceOption
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: place.icon)
                    .font(.system(size: 20))
                    .foregroundColor(.blue)
                
                Text(place.name)
                    .font(.headline)
                
                Spacer()
            }
            
            Text(place.subtitle)
                .font(.caption)
                .foregroundColor(.secondary)
            
            HStack {
                Image(systemName: "location.fill")
                    .font(.caption)
                    .foregroundColor(.secondary)
                
                Text(formatDistance(place.distance))
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding()
        .background(.regularMaterial)
        .cornerRadius(12)
    }
    
    private func formatDistance(_ distance: Double) -> String {
        if distance < 1 {
            return "Here"
        } else if distance < 100 {
            return "\(Int(distance))m away"
        } else if distance < 1000 {
            return "\(Int(distance/10)*10)m away"
        } else {
            return String(format: "%.1fkm away", distance/1000)
        }
    }
}