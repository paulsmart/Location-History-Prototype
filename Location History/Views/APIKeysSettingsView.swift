//
//  APIKeysSettingsView.swift
//  Location History
//
//  Created by Assistant on 8/5/25.
//

import SwiftUI
import CoreLocation

struct APIKeysSettingsView: View {
    @State private var googleAPIKey = APIKeysManager.shared.googleAPIKey ?? ""
    @State private var foursquareAPIKey = APIKeysManager.shared.foursquareAPIKey ?? ""
    @State private var hereAPIKey = APIKeysManager.shared.hereAPIKey ?? ""
    @State private var mapboxAPIKey = APIKeysManager.shared.mapboxAPIKey ?? ""
    @State private var validationResults: [GeocodingService: Bool] = [:]
    @State private var isValidating = false
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationStack {
            Form {
                Section("Google Places API") {
                    SecureField("API Key", text: $googleAPIKey)
                        .textFieldStyle(.roundedBorder)
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Make sure you've enabled:")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Text("• Places API")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Text("• Geocoding API")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    
                    Link("Get API Key", destination: URL(string: "https://developers.google.com/maps/documentation/places/web-service/get-api-key")!)
                        .font(.caption)
                }
                
                Section("Foursquare API") {
                    SecureField("API Key", text: $foursquareAPIKey)
                        .textFieldStyle(.roundedBorder)
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Enter your Foursquare Service Key")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Text("• From 'Service API Keys' section")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Text("• Used for Places API access")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Text("• Format: Bearer <Service Key>")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    
                    Link("Get v3 API Key", destination: URL(string: "https://location.foursquare.com/developer/")!)
                        .font(.caption)
                }
                
                Section("HERE API") {
                    SecureField("API Key", text: $hereAPIKey)
                        .textFieldStyle(.roundedBorder)
                    
                    Link("Get API Key", destination: URL(string: "https://developer.here.com/")!)
                        .font(.caption)
                }
                
                Section("Mapbox API") {
                    SecureField("API Key", text: $mapboxAPIKey)
                        .textFieldStyle(.roundedBorder)
                    
                    Link("Get API Key", destination: URL(string: "https://account.mapbox.com/auth/signup/")!)
                        .font(.caption)
                }
                
                Section {
                    Text("API keys are stored locally on your device. Free tiers are available for all services.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                Section("Validate API Keys") {
                    Button(action: validateAPIKeys) {
                        HStack {
                            if isValidating {
                                ProgressView()
                                    .scaleEffect(0.8)
                                Text("Validating...")
                            } else {
                                Image(systemName: "checkmark.shield")
                                Text("Test All API Keys")
                            }
                        }
                    }
                    .disabled(isValidating)
                    
                    if !validationResults.isEmpty {
                        ForEach(GeocodingService.allCases, id: \.self) { service in
                            if let result = validationResults[service] {
                                HStack {
                                    Image(systemName: service.icon)
                                        .foregroundColor(Color(hex: service.color) ?? Color.gray)
                                    Text(service.rawValue)
                                    Spacer()
                                    Image(systemName: result ? "checkmark.circle.fill" : "xmark.circle.fill")
                                        .foregroundColor(result ? .green : .red)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("API Keys")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Save") {
                        saveAPIKeys()
                        dismiss()
                    }
                }
            }
        }
    }
    
    private func saveAPIKeys() {
        print("=== Saving API Keys ===")
        
        // Save or clear Google key
        if !googleAPIKey.isEmpty {
            print("Saving Google key: \(String(googleAPIKey.prefix(10)))... (length: \(googleAPIKey.count))")
            APIKeysManager.shared.setAPIKey(googleAPIKey, for: .google)
        } else {
            print("Clearing Google key")
            UserDefaults.standard.removeObject(forKey: "googlePlacesAPIKey")
        }
        
        // Save or clear Foursquare key
        if !foursquareAPIKey.isEmpty {
            print("Saving Foursquare key: \(String(foursquareAPIKey.prefix(10)))... (length: \(foursquareAPIKey.count))")
            APIKeysManager.shared.setAPIKey(foursquareAPIKey, for: .foursquare)
        } else {
            print("Clearing Foursquare key")
            UserDefaults.standard.removeObject(forKey: "foursquareAPIKey")
        }
        
        // Save or clear HERE key
        if !hereAPIKey.isEmpty {
            print("Saving HERE key: \(String(hereAPIKey.prefix(10)))... (length: \(hereAPIKey.count))")
            APIKeysManager.shared.setAPIKey(hereAPIKey, for: .here)
        } else {
            print("Clearing HERE key")
            UserDefaults.standard.removeObject(forKey: "hereAPIKey")
        }
        
        // Save or clear Mapbox key
        if !mapboxAPIKey.isEmpty {
            print("Saving Mapbox key: \(String(mapboxAPIKey.prefix(10)))... (length: \(mapboxAPIKey.count))")
            APIKeysManager.shared.setAPIKey(mapboxAPIKey, for: .mapbox)
        } else {
            print("Clearing Mapbox key")
            UserDefaults.standard.removeObject(forKey: "mapboxAPIKey")
        }
        
        // Force sync
        UserDefaults.standard.synchronize()
        
        // Verify what's actually saved
        print("\n=== Verification after save ===")
        print("Google key saved: \(APIKeysManager.shared.googleAPIKey != nil) - Value: \(APIKeysManager.shared.googleAPIKey?.prefix(10) ?? "nil")")
        print("Foursquare key saved: \(APIKeysManager.shared.foursquareAPIKey != nil) - Value: \(APIKeysManager.shared.foursquareAPIKey?.prefix(10) ?? "nil")")
        print("HERE key saved: \(APIKeysManager.shared.hereAPIKey != nil) - Value: \(APIKeysManager.shared.hereAPIKey?.prefix(10) ?? "nil")")
        print("Mapbox key saved: \(APIKeysManager.shared.mapboxAPIKey != nil) - Value: \(APIKeysManager.shared.mapboxAPIKey?.prefix(10) ?? "nil")")
        print("=======================")
    }
    
    private func validateAPIKeys() {
        print("=== Starting API Key Validation ===")
        isValidating = true
        validationResults = [:]
        
        // Save current keys first
        saveAPIKeys()
        
        Task {
            // Test location: San Francisco
            let testCoordinate = CLLocationCoordinate2D(latitude: 37.7749, longitude: -122.4194)
            
            // Always mark Apple and OSM as valid (no API key needed)
            await MainActor.run {
                validationResults[.apple] = true
                validationResults[.openStreetMap] = true
            }
            
            // Test Google
            if !googleAPIKey.isEmpty {
                print("Testing Google API with key: \(String(googleAPIKey.prefix(10)))...")
                let isValid = await testGoogleAPI(apiKey: googleAPIKey, coordinate: testCoordinate)
                await MainActor.run {
                    validationResults[.google] = isValid
                    print("Google API result: \(isValid)")
                }
            } else {
                print("Google API key is empty")
            }
            
            // Test Foursquare
            if !foursquareAPIKey.isEmpty {
                print("Testing Foursquare API with key: \(String(foursquareAPIKey.prefix(15)))... (full: \(foursquareAPIKey))")
                let isValid = await testFoursquareAPI(apiKey: foursquareAPIKey, coordinate: testCoordinate)
                await MainActor.run {
                    validationResults[.foursquare] = isValid
                    print("Foursquare API result: \(isValid)")
                }
            } else {
                print("Foursquare API key is empty")
            }
            
            // Test HERE
            if !hereAPIKey.isEmpty {
                let isValid = await testHEREAPI(apiKey: hereAPIKey, coordinate: testCoordinate)
                await MainActor.run {
                    validationResults[.here] = isValid
                }
            }
            
            // Test Mapbox
            if !mapboxAPIKey.isEmpty {
                let isValid = await testMapboxAPI(apiKey: mapboxAPIKey, coordinate: testCoordinate)
                await MainActor.run {
                    validationResults[.mapbox] = isValid
                }
            }
            
            await MainActor.run {
                isValidating = false
                print("=== API Key Validation Complete ===")
                print("Results: \(validationResults)")
            }
        }
    }
    
    private func testGoogleAPI(apiKey: String, coordinate: CLLocationCoordinate2D) async -> Bool {
        // Test Places API (New)
        let url = URL(string: "https://places.googleapis.com/v1/places:searchNearby")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue(apiKey, forHTTPHeaderField: "X-Goog-Api-Key")
        request.setValue("places.id,places.displayName", forHTTPHeaderField: "X-Goog-FieldMask")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        let body: [String: Any] = [
            "locationRestriction": [
                "circle": [
                    "center": [
                        "latitude": coordinate.latitude,
                        "longitude": coordinate.longitude
                    ],
                    "radius": 100.0
                ]
            ],
            "maxResultCount": 1
        ]
        
        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            let (data, response) = try await URLSession.shared.data(for: request)
            
            if let httpResponse = response as? HTTPURLResponse {
                print("Google Places (New) validation status: \(httpResponse.statusCode)")
                if httpResponse.statusCode == 200 {
                    if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                        print("Google Places (New) response: \(json)")
                        // Places API (New) returns places array directly
                        return json["places"] != nil || (json["places"] as? [[String: Any]])?.isEmpty == true
                    }
                } else {
                    print("Google Places API error: \(httpResponse.statusCode)")
                    print("Response: \(String(data: data, encoding: .utf8) ?? "Unable to decode")")
                }
            }
        } catch {
            print("Google validation error: \(error)")
        }
        return false
    }
    
    private func testFoursquareAPI(apiKey: String, coordinate: CLLocationCoordinate2D) async -> Bool {
        let url = URL(string: "https://places-api.foursquare.com/places/search")!
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "ll", value: "\(coordinate.latitude),\(coordinate.longitude)"),
            URLQueryItem(name: "radius", value: "100"),
            URLQueryItem(name: "limit", value: "1")
        ]
        
        print("Foursquare URL: \(components.url!)")
        var request = URLRequest(url: components.url!)
        // Foursquare Places API uses Bearer token with Service Key
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("2025-06-17", forHTTPHeaderField: "X-Places-Api-Version")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        print("Foursquare Authorization header: Bearer \(apiKey)")
        
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            if let httpResponse = response as? HTTPURLResponse {
                print("Foursquare validation status: \(httpResponse.statusCode)")
                if httpResponse.statusCode != 200 {
                    print("Foursquare error: \(String(data: data, encoding: .utf8) ?? "Unknown")")
                }
                return httpResponse.statusCode == 200
            }
        } catch {
            print("Foursquare validation error: \(error)")
        }
        return false
    }
    
    private func testHEREAPI(apiKey: String, coordinate: CLLocationCoordinate2D) async -> Bool {
        let url = URL(string: "https://discover.search.hereapi.com/v1/discover")!
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "at", value: "\(coordinate.latitude),\(coordinate.longitude)"),
            URLQueryItem(name: "q", value: "restaurant"),
            URLQueryItem(name: "limit", value: "1"),
            URLQueryItem(name: "apiKey", value: apiKey)
        ]
        
        do {
            let (_, response) = try await URLSession.shared.data(from: components.url!)
            if let httpResponse = response as? HTTPURLResponse {
                print("HERE validation status: \(httpResponse.statusCode)")
                return httpResponse.statusCode == 200
            }
        } catch {
            print("HERE validation error: \(error)")
        }
        return false
    }
    
    private func testMapboxAPI(apiKey: String, coordinate: CLLocationCoordinate2D) async -> Bool {
        let url = URL(string: "https://api.mapbox.com/geocoding/v5/mapbox.places/\(coordinate.longitude),\(coordinate.latitude).json")!
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "access_token", value: apiKey),
            URLQueryItem(name: "limit", value: "1")
        ]
        
        do {
            let (_, response) = try await URLSession.shared.data(from: components.url!)
            if let httpResponse = response as? HTTPURLResponse {
                print("Mapbox validation status: \(httpResponse.statusCode)")
                return httpResponse.statusCode == 200
            }
        } catch {
            print("Mapbox validation error: \(error)")
        }
        return false
    }
}