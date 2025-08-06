//
//  JournalMoodSelector.swift
//  Location History
//
//  Created by Assistant on 8/6/25.
//

import SwiftUI

struct JournalMoodSelector: View {
    @Binding var selectedMood: String?
    let moods = ["😊", "😔", "😴", "💪", "❤️"]
    let moodDescriptions = [
        "😊": "Happy",
        "😔": "Sad", 
        "😴": "Tired",
        "💪": "Productive",
        "❤️": "Loved"
    ]
    
    var body: some View {
        HStack(spacing: 16) {
            ForEach(moods, id: \.self) { mood in
                Button(action: {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                        if selectedMood == mood {
                            selectedMood = nil
                        } else {
                            selectedMood = mood
                        }
                    }
                }) {
                    VStack(spacing: 4) {
                        Text(mood)
                            .font(.system(size: 28))
                            .scaleEffect(selectedMood == mood ? 1.2 : 1.0)
                        
                        if selectedMood == mood {
                            Text(moodDescriptions[mood] ?? "")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                                .transition(.scale.combined(with: .opacity))
                        }
                    }
                    .frame(width: 50, height: 50)
                    .background(
                        Circle()
                            .fill(selectedMood == mood ? 
                                  Color.blue.opacity(0.15) : 
                                  Color.gray.opacity(0.05))
                    )
                    .overlay(
                        Circle()
                            .stroke(selectedMood == mood ?
                                   Color.blue.opacity(0.5) :
                                   Color.clear, lineWidth: 2)
                    )
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
    }
}

// Compact version for inline display
struct CompactMoodDisplay: View {
    let mood: String?
    
    var body: some View {
        if let mood = mood {
            Text(mood)
                .font(.system(size: 20))
                .padding(4)
                .background(Circle().fill(Color.blue.opacity(0.1)))
        }
    }
}

#Preview {
    VStack(spacing: 40) {
        JournalMoodSelector(selectedMood: .constant("😊"))
        JournalMoodSelector(selectedMood: .constant(nil))
        CompactMoodDisplay(mood: "💪")
    }
    .padding()
}