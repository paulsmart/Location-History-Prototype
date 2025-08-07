# TextField Sheet Bug - Solution Guide

## Problem Description
Critical bug where tapping a TextField inside a sheet causes the sheet to dismiss and re-appear with the following symptoms:
1. Search focus changed to: true
2. System gesture gate timed out  
3. Sheet disappeared
4. Sheet re-appeared

## Root Cause
This is a known SwiftUI bug in iOS 17+ where TextFields inside sheets (especially with NavigationStack) can cause sheet dismissal. The issue is related to focus state changes and system gesture handling conflicts.

## Implemented Solutions

### Solution 1: FullScreenCover (RECOMMENDED)
**File**: `/PlacePickerFullScreen.swift`
- Uses `fullScreenCover` instead of `sheet` modifier
- Separates TextField into a dedicated search view to avoid direct focus issues
- Button triggers search view instead of inline TextField

**Implementation in TimelineListItem.swift**:
```swift
.fullScreenCover(isPresented: $showingPlacePickerFullScreen) {
    PlacePickerFullScreen(visit: visit)
}
```

### Solution 2: Separate Search View
**File**: `/PlaceSearchView.swift`  
- TextField is in a separate modal view
- Delayed focus to avoid immediate keyboard appearance
- Returns search text via binding

### Alternative Solutions (in PlacePickerSheetAlternative.swift)

#### Option A: Custom Bottom Sheet
- Avoids NavigationStack entirely
- Custom drag-to-dismiss gesture
- TextField replaced with button initially

#### Option B: Delayed Focus
- TextField disabled initially
- User must tap button to enable
- Focus delayed by 0.5 seconds

#### Option C: Navigation Push
- Use NavigationLink instead of sheet
- Push view onto existing navigation stack
- Avoids modal presentation entirely

## Key Findings from Research

1. **Debug Mode Specific**: Issue is worse when running from Xcode
2. **Device Specific**: Affects physical devices more than simulators  
3. **iOS Version**: Primarily affects iOS 17.1+ 
4. **Location Dependent**: Bottom screen taps trigger issue more often

## Workarounds Applied

1. **No Direct TextField**: Search bar is a button that opens separate view
2. **Delayed Focus**: Focus state changes are delayed by 300-500ms
3. **FullScreenCover**: More stable than sheet for complex views
4. **State Management**: Careful management of @FocusState and sheet presentation

## Testing Instructions

1. Build and run the app
2. Tap the edit button on a TimelineListItem
3. The PlacePickerFullScreen should appear without dismissing
4. Tap the search button to open search view
5. TextField should work without causing sheet dismissal

## Rollback Instructions

To revert to original sheet implementation:
1. In TimelineListItem.swift, change `showingPlacePickerFullScreen` back to `showingPlacePicker`
2. Remove the fullScreenCover modifier
3. Keep only the original sheet modifier

## Notes

- This is a temporary workaround for an iOS bug
- Monitor iOS updates for official fix
- Consider filing feedback with Apple if not already done
- The fullScreenCover approach provides better UX on iPhone