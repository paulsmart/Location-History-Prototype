//
//  DataMigrationView.swift
//  Location History
//
//  Created by Assistant on 12/19/24.
//

import SwiftUI
import SwiftData

struct DataMigrationView: View {
    @StateObject private var migrationService = DataMigrationService()
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                // Header
                VStack(spacing: 12) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 48))
                        .foregroundColor(.blue)
                    
                    Text("Update All Past Data")
                        .font(.title2.bold())
                    
                    Text("Apply all recent improvements to your existing location history")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }
                .padding(.top, 20)
                
                // What will be updated
                VStack(alignment: .leading, spacing: 12) {
                    Text("This will:")
                        .font(.headline)
                    
                    FeatureRow(icon: "house.fill", text: "Fix 'Set as Home/Work' naming issues", color: .blue)
                    FeatureRow(icon: "location.fill", text: "Remove 'United States' from addresses", color: .orange)
                    FeatureRow(icon: "mappin.circle.fill", text: "Complete partial addresses", color: .green)
                    FeatureRow(icon: "building.2.fill", text: "Convert street addresses to place names", color: .purple)
                    FeatureRow(icon: "tag.fill", text: "Add missing place categories", color: .red)
                }
                .padding()
                .background(RoundedRectangle(cornerRadius: 12).fill(Color(.systemGray6)))
                
                // Progress section
                if migrationService.isProcessing {
                    VStack(spacing: 12) {
                        ProgressView(value: migrationService.progress)
                            .progressViewStyle(.linear)
                        
                        Text(migrationService.statusMessage)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                    }
                    .padding()
                }
                
                // Results
                if !migrationService.resultsMessage.isEmpty {
                    ScrollView {
                        Text(migrationService.resultsMessage)
                            .font(.system(.body, design: .monospaced))
                            .padding()
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 8).fill(Color(.systemGray6)))
                    }
                    .frame(maxHeight: 200)
                    .padding(.horizontal)
                }
                
                Spacer()
                
                // Action buttons
                VStack(spacing: 12) {
                    if !migrationService.isProcessing {
                        Button(action: {
                            Task {
                                await migrationService.performComprehensiveMigration()
                            }
                        }) {
                            Label("Start Update", systemImage: "play.fill")
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(Color.blue)
                                .foregroundColor(.white)
                                .cornerRadius(10)
                        }
                        .disabled(!migrationService.resultsMessage.isEmpty)
                        
                        Button(action: {
                            migrationService.resetMigrationFlags()
                        }) {
                            Label("Reset Migration Flags", systemImage: "arrow.counterclockwise")
                                .font(.caption)
                                .foregroundColor(.orange)
                        }
                    }
                }
                .padding()
            }
            .navigationTitle("Data Migration")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .disabled(migrationService.isProcessing)
                }
            }
        }
        .onAppear {
            migrationService.setModelContext(modelContext)
        }
    }
}

struct FeatureRow: View {
    let icon: String
    let text: String
    let color: Color
    
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 20))
                .foregroundColor(color)
                .frame(width: 30)
            
            Text(text)
                .font(.subheadline)
                .foregroundColor(.primary)
            
            Spacer()
        }
    }
}