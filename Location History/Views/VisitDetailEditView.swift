//
//  VisitDetailEditView.swift
//  Location History
//
//  Created by Assistant on 8/5/25.
//

import SwiftUI
import SwiftData

struct VisitDetailEditView: View {
    @Bindable var visit: LocationVisit
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    let configuration: TrackingConfiguration
    var onDelete: (() -> Void)?
    
    @Query(sort: \VisitCategory.name) private var categories: [VisitCategory]
    
    @State private var selectedCategory: VisitCategory?
    @State private var customTags: String = ""
    @State private var showingAddCategory = false
    @State private var notes: String = ""
    @State private var customLocationName: String = ""
    @State private var showingDeleteConfirmation = false
    private let locationNameManager = LocationNameManager()
    
    var suggestedTags: [String] {
        if let category = selectedCategory ?? visit.category {
            return SuggestedTags.suggestedTags(for: category.name)
        }
        return []
    }
    
    var body: some View {
        NavigationStack {
            Form {
                // Location Info
                Section("Location") {
                    HStack {
                        Label(visit.hasCustomName ? visit.placeName : (visit.originalPlaceName ?? visit.placeName), systemImage: "mappin.circle.fill")
                        Spacer()
                        if visit.isFavorite {
                            Image(systemName: "star.fill")
                                .foregroundColor(.yellow)
                        }
                    }
                    
                    if let address = visit.address {
                        Text(address)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    
                    HStack {
                        Label("Duration", systemImage: "clock")
                        Spacer()
                        Text(visit.duration?.formatted() ?? "Ongoing")
                            .foregroundColor(.secondary)
                    }
                    
                    if let activity = visit.activityType {
                        HStack {
                            Label("Activity", systemImage: ActivityType(rawValue: activity)?.icon ?? "figure.walk")
                            Spacer()
                            Text(activity)
                                .foregroundColor(.secondary)
                        }
                    }
                }
                
                // Custom Location Name
                Section("Custom Name") {
                    TextField("Give this location a name...", text: $customLocationName)
                    
                    if visit.hasCustomName {
                        HStack {
                            Text("Original: \(visit.originalPlaceName ?? "Unknown")")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Spacer()
                            Button("Revert") {
                                customLocationName = ""
                            }
                            .font(.caption)
                        }
                    }
                    
                    Text("This name will apply to all visits within \(Int(configuration.customLocationRadius))m of this location")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                
                // Category Selection
                Section("Category") {
                    Picker("Category", selection: $selectedCategory) {
                        Text("None").tag(nil as VisitCategory?)
                        
                        ForEach(categories) { category in
                            Label(category.name, systemImage: category.icon)
                                .tag(category as VisitCategory?)
                        }
                    }
                    .pickerStyle(.menu)
                    
                    Button(action: { showingAddCategory = true }) {
                        Label("Add Custom Category", systemImage: "plus.circle")
                    }
                }
                
                // Tags
                Section("Tags") {
                    // Current tags
                    if !visit.tags.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack {
                                ForEach(visit.tags, id: \.self) { tag in
                                    TagChip(tag: tag, isSelected: true) {
                                        removeTag(tag)
                                    }
                                }
                            }
                        }
                    }
                    
                    // Suggested tags
                    if !suggestedTags.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Suggested")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            
                            FlowLayout(spacing: 8) {
                                ForEach(suggestedTags, id: \.self) { tag in
                                    if !visit.tags.contains(tag) {
                                        TagChip(tag: tag, isSelected: false) {
                                            addTag(tag)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    
                    // Custom tags input
                    HStack {
                        TextField("Add custom tags...", text: $customTags)
                            .textFieldStyle(.plain)
                            .onSubmit {
                                addCustomTags()
                            }
                        
                        Button("Add", action: addCustomTags)
                            .disabled(customTags.isEmpty)
                    }
                }
                
                // Notes
                Section("Notes") {
                    TextEditor(text: $notes)
                        .frame(minHeight: 100)
                }
                
                // Actions
                Section {
                    Button(action: { toggleFavorite() }) {
                        Label(
                            visit.isFavorite ? "Remove from Favorites" : "Add to Favorites",
                            systemImage: visit.isFavorite ? "star.fill" : "star"
                        )
                        .foregroundColor(visit.isFavorite ? .yellow : .blue)
                    }
                    
                    Button(role: .destructive, action: { showingDeleteConfirmation = true }) {
                        Label("Delete Visit", systemImage: "trash")
                    }
                }
            }
            .navigationTitle("Edit Visit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Save") {
                        saveChanges()
                    }
                }
            }
            .sheet(isPresented: $showingAddCategory) {
                AddCategoryView()
            }
            .alert("Delete Visit", isPresented: $showingDeleteConfirmation) {
                Button("Cancel", role: .cancel) { }
                Button("Delete", role: .destructive) {
                    deleteVisit()
                }
            } message: {
                Text("Are you sure you want to delete this visit? This action cannot be undone.")
            }
            .onAppear {
                selectedCategory = visit.category
                notes = visit.notes ?? ""
                customLocationName = visit.hasCustomName ? visit.placeName : ""
                locationNameManager.setModelContext(modelContext)
                locationNameManager.configuration = configuration
            }
        }
    }
    
    private func addTag(_ tag: String) {
        if !visit.tags.contains(tag) {
            visit.tags.append(tag)
        }
    }
    
    private func removeTag(_ tag: String) {
        visit.tags.removeAll { $0 == tag }
    }
    
    private func addCustomTags() {
        let tags = customTags
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        
        for tag in tags {
            addTag(tag)
        }
        
        customTags = ""
    }
    
    private func toggleFavorite() {
        visit.isFavorite.toggle()
    }
    
    private func saveChanges() {
        visit.category = selectedCategory
        visit.notes = notes.isEmpty ? nil : notes
        
        // Handle custom location name
        if !customLocationName.isEmpty && customLocationName != visit.placeName {
            locationNameManager.setCustomName(customLocationName, for: visit.coordinate)
        } else if customLocationName.isEmpty && visit.hasCustomName {
            // Revert to original name
            if let customName = locationNameManager.customName(for: visit.coordinate) {
                locationNameManager.deleteCustomName(customName)
            }
        }
        
        do {
            try modelContext.save()
            dismiss()
        } catch {
            print("Failed to save changes: \(error)")
        }
    }
    
    private func deleteVisit() {
        modelContext.delete(visit)
        
        do {
            try modelContext.save()
            dismiss()
            // Call the onDelete callback to dismiss the parent view
            onDelete?()
        } catch {
            print("Failed to delete visit: \(error)")
        }
    }
}

// MARK: - Tag Chip View
struct TagChip: View {
    let tag: String
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(tag)
                    .font(.caption)
                
                if isSelected {
                    Image(systemName: "xmark.circle.fill")
                        .font(.caption2)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
                Capsule()
                    .fill(isSelected ? Color.blue : Color(.systemGray5))
            )
            .foregroundColor(isSelected ? .white : .primary)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Flow Layout
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let result = FlowResult(
            in: proposal.replacingUnspecifiedDimensions().width,
            subviews: subviews,
            spacing: spacing
        )
        return result.size
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = FlowResult(
            in: bounds.width,
            subviews: subviews,
            spacing: spacing
        )
        
        for (index, frame) in result.frames.enumerated() {
            subviews[index].place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size)
            )
        }
    }
    
    struct FlowResult {
        var size: CGSize = .zero
        var frames: [CGRect] = []
        
        init(in maxWidth: CGFloat, subviews: Subviews, spacing: CGFloat) {
            var currentX: CGFloat = 0
            var currentY: CGFloat = 0
            var lineHeight: CGFloat = 0
            
            for subview in subviews {
                let size = subview.sizeThatFits(.unspecified)
                
                if currentX + size.width > maxWidth && currentX > 0 {
                    currentX = 0
                    currentY += lineHeight + spacing
                    lineHeight = 0
                }
                
                frames.append(CGRect(origin: CGPoint(x: currentX, y: currentY), size: size))
                
                currentX += size.width + spacing
                lineHeight = max(lineHeight, size.height)
                self.size.width = max(self.size.width, currentX - spacing)
            }
            
            self.size.height = currentY + lineHeight
        }
    }
}

// MARK: - Add Category View
struct AddCategoryView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    
    @State private var name = ""
    @State private var selectedIcon = "tag.fill"
    @State private var selectedColor = Color.blue
    
    let availableIcons = [
        "tag.fill", "folder.fill", "bookmark.fill", "flag.fill",
        "star.fill", "heart.fill", "bolt.fill", "leaf.fill",
        "flame.fill", "drop.fill", "cloud.fill", "sun.max.fill"
    ]
    
    let availableColors: [Color] = [
        .blue, .purple, .pink, .red, .orange, .yellow,
        .green, .mint, .teal, .cyan, .indigo, .brown
    ]
    
    var body: some View {
        NavigationStack {
            Form {
                Section("Category Details") {
                    TextField("Name", text: $name)
                    
                    // Icon picker
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(availableIcons, id: \.self) { icon in
                                Button(action: { selectedIcon = icon }) {
                                    Image(systemName: icon)
                                        .font(.title2)
                                        .foregroundColor(selectedIcon == icon ? selectedColor : .gray)
                                        .padding(8)
                                        .background(
                                            Circle()
                                                .fill(selectedIcon == icon ? Color(.systemGray5) : Color.clear)
                                        )
                                }
                            }
                        }
                    }
                    
                    // Color picker
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(availableColors, id: \.self) { color in
                                Button(action: { selectedColor = color }) {
                                    Circle()
                                        .fill(color)
                                        .frame(width: 30, height: 30)
                                        .overlay(
                                            Circle()
                                                .stroke(Color.primary, lineWidth: selectedColor == color ? 3 : 0)
                                        )
                                }
                            }
                        }
                    }
                }
                
                // Preview
                Section("Preview") {
                    HStack {
                        Image(systemName: selectedIcon)
                            .foregroundColor(selectedColor)
                        Text(name.isEmpty ? "Category Name" : name)
                    }
                    .font(.headline)
                }
            }
            .navigationTitle("New Category")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Save") {
                        saveCategory()
                    }
                    .disabled(name.isEmpty)
                }
            }
        }
    }
    
    private func saveCategory() {
        let category = VisitCategory(
            name: name,
            icon: selectedIcon,
            color: selectedColor
        )
        
        modelContext.insert(category)
        
        do {
            try modelContext.save()
            dismiss()
        } catch {
            print("Failed to save category: \(error)")
        }
    }
}

// MARK: - Preview
#Preview {
    let container = try! ModelContainer(for: LocationVisit.self, VisitCategory.self, CustomLocationName.self)
    let visit = LocationVisit(
        latitude: 37.7749,
        longitude: -122.4194,
        horizontalAccuracy: 10,
        arrivalDate: Date()
    )
    visit.placeName = "Apple Park"
    
    return VisitDetailEditView(visit: visit, configuration: TrackingConfiguration(), onDelete: nil)
        .modelContainer(container)
}