//
//  PlaceResolutionTestView.swift
//  Location History
//
//  Created by Assistant on 8/4/25.
//

import SwiftUI
import CoreLocation
import MapKit
import Combine

struct PlaceResolutionTestView: View {
    @State private var testResults: [TestResult] = []
    @State private var isTestingCustomLocation = false
    @State private var customLatitude = "42.984442"
    @State private var customLongitude = "-70.947242"
    @State private var isTesting = false
    @StateObject private var locationManager = TestLocationManager()
    
    struct TestResult: Identifiable {
        let id = UUID()
        let coordinate: CLLocationCoordinate2D
        let resolverName: String
        let result: String
        let success: Bool
        let duration: TimeInterval
    }
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    // Current location test
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Test Current Location")
                            .font(.headline)
                        
                        if let location = locationManager.currentLocation {
                            Text("Current: \(location.coordinate.latitude), \(location.coordinate.longitude)")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        
                        Button(action: testCurrentLocation) {
                            Label("Test Current Location", systemImage: "location.circle.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(locationManager.currentLocation == nil || isTesting)
                    }
                    .padding()
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color(.systemGray6)))
                    
                    // Custom location test
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Test Custom Location")
                            .font(.headline)
                        
                        HStack {
                            TextField("Latitude", text: $customLatitude)
                                .textFieldStyle(.roundedBorder)
                                .keyboardType(.decimalPad)
                            
                            TextField("Longitude", text: $customLongitude)
                                .textFieldStyle(.roundedBorder)
                                .keyboardType(.decimalPad)
                        }
                        
                        Button(action: testCustomLocation) {
                            Label("Test Custom Location", systemImage: "mappin.circle.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .disabled(customLatitude.isEmpty || customLongitude.isEmpty || isTesting)
                    }
                    .padding()
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color(.systemGray6)))
                    
                    // Test results
                    if !testResults.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Test Results")
                                .font(.headline)
                            
                            ForEach(testResults) { result in
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Image(systemName: result.success ? "checkmark.circle.fill" : "xmark.circle.fill")
                                            .foregroundColor(result.success ? .green : .red)
                                        
                                        Text(result.resolverName)
                                            .font(.subheadline)
                                            .fontWeight(.medium)
                                        
                                        Spacer()
                                        
                                        Text("\(Int(result.duration * 1000))ms")
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                    
                                    Text(result.result)
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                    
                                    Text("Coords: \(result.coordinate.latitude), \(result.coordinate.longitude)")
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                }
                                .padding()
                                .background(RoundedRectangle(cornerRadius: 8).fill(Color(.systemGray6)))
                            }
                        }
                        .padding()
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color(.systemGray6)))
                    }
                    
                    if isTesting {
                        ProgressView("Testing place resolution...")
                            .padding()
                    }
                }
                .padding()
            }
            .navigationTitle("Place Resolution Test")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Clear") {
                        testResults.removeAll()
                    }
                    .disabled(testResults.isEmpty)
                }
            }
        }
        .onAppear {
            locationManager.requestLocation()
        }
    }
    
    private func testCurrentLocation() {
        guard let location = locationManager.currentLocation else { return }
        testCoordinate(location.coordinate)
    }
    
    private func testCustomLocation() {
        guard let lat = Double(customLatitude),
              let lon = Double(customLongitude) else { return }
        
        let coordinate = CLLocationCoordinate2D(latitude: lat, longitude: lon)
        testCoordinate(coordinate)
    }
    
    private func testCoordinate(_ coordinate: CLLocationCoordinate2D) {
        isTesting = true
        testResults.removeAll()
        
        Task {
            // Test each resolver independently
            let resolvers: [(String, PlaceResolving)] = [
                ("Simple Debug", SimpleDebugResolver()),
                ("Residential", ResidentialAddressResolver()),
                ("Enhanced Resolver", EnhancedPlaceResolver()),
                ("MapKit POI", MapKitPlaceResolver()),
                ("Modern Geocoder", ModernGeocoder()),
                ("Offline Resolver", OfflinePlaceResolver())
            ]
            
            for (name, resolver) in resolvers {
                let start = Date()
                if let place = try? await resolver.resolvePlace(for: coordinate) {
                    let duration = Date().timeIntervalSince(start)
                    let result = """
                    Name: \(place.name)
                    Category: \(place.category ?? "None")
                    Address: \(place.address ?? "No address")
                    Method: \(place.resolutionMethod)
                    Confidence: \(place.confidence.label)
                    """
                    
                    await MainActor.run {
                        testResults.append(TestResult(
                            coordinate: coordinate,
                            resolverName: name,
                            result: result,
                            success: true,
                            duration: duration
                        ))
                    }
                } else {
                    let duration = Date().timeIntervalSince(start)
                    await MainActor.run {
                        testResults.append(TestResult(
                            coordinate: coordinate,
                            resolverName: name,
                            result: "Failed to resolve place",
                            success: false,
                            duration: duration
                        ))
                    }
                }
            }
            
            await MainActor.run {
                isTesting = false
            }
        }
    }
}

// Test location manager
class TestLocationManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var currentLocation: CLLocation?
    private let locationManager = CLLocationManager()
    
    override init() {
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBest
    }
    
    func requestLocation() {
        locationManager.requestWhenInUseAuthorization()
        locationManager.requestLocation()
    }
    
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        currentLocation = locations.last
    }
    
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        print("Location error: \(error)")
    }
}