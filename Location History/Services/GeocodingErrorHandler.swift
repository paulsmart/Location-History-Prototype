//
//  GeocodingErrorHandler.swift
//  Location History
//
//  Created by Assistant on 8/4/25.
//

import Foundation
import CoreLocation

struct GeocodingErrorHandler {
    static func handleError(_ error: Error, for coordinate: CLLocationCoordinate2D) -> String {
        if let clError = error as? CLError {
            switch clError.code {
            case .locationUnknown:
                return "Location unknown - GPS signal may be weak"
            case .denied:
                return "Location access denied - check Settings"
            case .network:
                return "Network error - check internet connection"
            case .headingFailure:
                return "Heading failure"
            case .regionMonitoringDenied:
                return "Region monitoring denied"
            case .regionMonitoringFailure:
                return "Region monitoring failure"
            case .regionMonitoringSetupDelayed:
                return "Region monitoring setup delayed"
            case .regionMonitoringResponseDelayed:
                return "Region monitoring response delayed"
            case .geocodeFoundNoResult:
                return "No geocoding results found for \(coordinate.latitude), \(coordinate.longitude). This location may not have address data available."
            case .geocodeFoundPartialResult:
                return "Only partial geocoding results found"
            case .geocodeCanceled:
                return "Geocoding was canceled"
            case .deferredFailed:
                return "Deferred location update failed"
            case .deferredNotUpdatingLocation:
                return "Deferred mode is not updating location"
            case .deferredAccuracyTooLow:
                return "Deferred mode accuracy too low"
            case .deferredDistanceFiltered:
                return "Deferred mode distance filtered"
            case .deferredCanceled:
                return "Deferred mode canceled"
            case .rangingUnavailable:
                return "Ranging unavailable"
            case .rangingFailure:
                return "Ranging failure"
            case .promptDeclined:
                return "Location prompt declined"
            case .historicalLocationError:
                return "Historical location error"
            @unknown default:
                return "Unknown CLError: \(clError.code.rawValue)"
            }
        } else {
            return "Generic error: \(error.localizedDescription)"
        }
    }
    
    static func logGeocodingAttempt(coordinate: CLLocationCoordinate2D, error: Error?) {
        let timestamp = Date().formatted(date: .omitted, time: .complete)
        
        if let error = error {
            print("""
            🔴 Geocoding Failed at \(timestamp)
            Coordinate: \(coordinate.latitude), \(coordinate.longitude)
            Error: \(handleError(error, for: coordinate))
            """)
        } else {
            print("""
            🟢 Geocoding Succeeded at \(timestamp)
            Coordinate: \(coordinate.latitude), \(coordinate.longitude)
            """)
        }
    }
}

// Extension to make error handling easier
extension CLGeocoder {
    func reverseGeocodeLocationWithLogging(_ location: CLLocation) async throws -> [CLPlacemark] {
        do {
            let placemarks = try await self.reverseGeocodeLocation(location)
            GeocodingErrorHandler.logGeocodingAttempt(coordinate: location.coordinate, error: nil)
            return placemarks
        } catch {
            GeocodingErrorHandler.logGeocodingAttempt(coordinate: location.coordinate, error: error)
            throw error
        }
    }
}