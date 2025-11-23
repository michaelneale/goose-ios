# Image Support and Working Directory Features Strategy for Goose iOS

**Date:** 2025-01-22  
**Status:** Planning

## Executive Summary

This document outlines the strategy for implementing two key features in the Goose iOS app:
1. **Image Support**: Allow users to send images to goosed and display images from assistant responses
2. **Working Directory Autocomplete**: Provide smart suggestions for working directory selection

## Current State Analysis

### Goosed API Image Capabilities

Based on analysis of the main goose codebase, the goosed API **already supports images**:

**Message Content Types** (from `crates/goose/src/conversation/message.rs`):
```rust
pub enum MessageContent {
    Text(TextContent),
    Image(ImageContent),        // ✅ Already supported!
    ToolRequest(ToolRequest),
    ToolResponse(ToolResponse),
    // ... other types
}
```

**Image Content Structure**:
```rust
pub struct RawImageContent {
    data: String,              // Base64-encoded image data (raw, no data URL prefix)
    mimeType: String,          // e.g., "image/png", "image/jpeg"
    _meta: Option<Metadata>,
}
```

**Important: Pure Base64 Format**
- The `data` field contains **pure base64-encoded image data**
- Do **NOT** include the data URL prefix (`data:image/png;base64,`)
- Just the raw base64 string: `iVBORw0KGgoAAAANSUhEUgAA...`
- The `mimeType` field is separate: `"image/png"`, `"image/jpeg"`, etc.

**Example from goose codebase** (`crates/goose/examples/image_tool.rs`):
```rust
let image_data = fs::read("test_image.png")?;
let base64_image = BASE64.encode(image_data);  // Just base64, no prefix!
Content::image(base64_image, "image/png")
```

**API Endpoint**: The `/reply` endpoint (in `crates/goose-server/src/routes/reply.rs`) accepts `ChatRequest` with a body limit of **50 MB** to accommodate images.

### Desktop App Image Implementation

The Goose Desktop app already implements image support:

1. **Image Input Methods**:
   - Clipboard paste (saves to temp directory)
   - Drag & drop files
   - File path references in text

2. **Processing Flow**:
   - Images are saved to temp directory: `goose-pasted-images/`
   - File paths are extracted from message text using regex
   - Images are converted to base64 before sending to API
   - Multiple images per message supported

3. **Display**:
   - Image previews shown in chat input
   - Images displayed in message history
   - Remove functionality for each image

### iOS App Current State

**Strengths**:
- ✅ Message model already supports all content types (Message.swift)
- ✅ API service handles message encoding/decoding
- ✅ SwiftUI views render messages dynamically
- ✅ Network layer can handle large payloads

**Gaps**:
- ❌ No UI for adding images
- ❌ No image content rendering in message views
- ❌ No image-to-base64 conversion utilities
- ❌ No working directory filtering/suggestion

## Strategy 1: Image Support Implementation

### Phase 1: Basic Image Input (MVP)

**Goal**: Allow users to add images from photo library and send them to goosed.

#### 1.1 Image Picker Integration

Add SwiftUI `PhotosPicker` to `ChatInputView.swift`:

```swift
import PhotosUI

// State variables
@State private var selectedImages: [PhotosPickerItem] = []
@State private var pendingImages: [PendingImage] = []

struct PendingImage: Identifiable {
    let id = UUID()
    let data: Data
    let mimeType: String
    var thumbnail: UIImage?
}

// UI - Add photo picker button next to send button
PhotosPicker(
    selection: $selectedImages,
    maxSelectionCount: 5,
    matching: .images
) {
    Image(systemName: "photo.on.rectangle")
        .foregroundColor(.blue)
}
.onChange(of: selectedImages) { newItems in
    Task {
        await loadImages(from: newItems)
    }
}
```

#### 1.2 Image Processing Utility

Create `ImageUtils.swift`:

```swift
import UIKit

struct ImageUtils {
    /// Convert image to base64 with appropriate compression
    static func imageToBase64(data: Data, mimeType: String) -> String? {
        // Compress if needed (iOS photos can be large)
        let maxSize: Int = 5 * 1024 * 1024 // 5MB max
        var imageData = data
        
        if data.count > maxSize, let image = UIImage(data: data) {
            imageData = compressImage(image, targetSize: maxSize) ?? data
        }
        
        return imageData.base64EncodedString()
    }
    
    /// Compress image to target size
    static func compressImage(_ image: UIImage, targetSize: Int) -> Data? {
        var compression: CGFloat = 0.9
        var imageData = image.jpegData(compressionQuality: compression)
        
        while let data = imageData, data.count > targetSize, compression > 0.1 {
            compression -= 0.1
            imageData = image.jpegData(compressionQuality: compression)
        }
        
        return imageData
    }
    
    /// Get MIME type from image data
    static func mimeType(from data: Data) -> String {
        var values = [UInt8](repeating: 0, count: 1)
        data.copyBytes(to: &values, count: 1)
        
        switch values[0] {
        case 0xFF: return "image/jpeg"
        case 0x89: return "image/png"
        case 0x47: return "image/gif"
        case 0x49, 0x4D: return "image/tiff"
        case 0x52 where data.count >= 12: return "image/webp"
        default: return "image/jpeg" // default fallback
        }
    }
    
    /// Create thumbnail for preview
    static func createThumbnail(from data: Data, size: CGSize = CGSize(width: 80, height: 80)) -> UIImage? {
        guard let image = UIImage(data: data) else { return nil }
        
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }
}
```

#### 1.3 Update Message Creation

Modify message creation in `ChatView.swift` to include images:

```swift
func sendMessage(_ text: String, images: [PendingImage] = []) {
    var contentArray: [MessageContent] = []
    
    // Add text if present
    if !text.isEmpty {
        contentArray.append(.text(TextContent(text: text)))
    }
    
    // Add images
    for img in images {
        if let base64 = ImageUtils.imageToBase64(data: img.data, mimeType: img.mimeType) {
            contentArray.append(.image(ImageContent(
                data: base64,
                mimeType: img.mimeType
            )))
        }
    }
    
    let message = Message(
        role: .user,
        content: contentArray,
        created: Int64(Date().timeIntervalSince1970 * 1000)
    )
    
    // Add to messages and send
    messages.append(message)
    // ... existing send logic
}
```

#### 1.4 Image Preview in Input

Add image preview UI in `ChatInputView.swift`:

```swift
// Below text editor, above send button
if !pendingImages.isEmpty {
    ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 8) {
            ForEach(pendingImages) { img in
                ZStack(alignment: .topTrailing) {
                    if let thumbnail = img.thumbnail {
                        Image(uiImage: thumbnail)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: 60, height: 60)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    
                    // Remove button
                    Button(action: { removeImage(img.id) }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.white)
                            .background(Color.black.opacity(0.6))
                            .clipShape(Circle())
                    }
                    .offset(x: 5, y: -5)
                }
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
    }
    .frame(height: 80)
}
```

### Phase 2: Image Display in Messages

#### 2.1 Update Message Content Views

Modify `SharedMessageComponents.swift` to handle image content:

```swift
// Add to ContentDisplayView
func renderContent(_ content: MessageContent) -> some View {
    Group {
        switch content {
        case .text(let textContent):
            // existing text rendering
            
        case .image(let imageContent):
            ImageContentView(imageContent: imageContent)
            
        // ... other cases
        }
    }
}

struct ImageContentView: View {
    let imageContent: ImageContent
    @State private var image: UIImage?
    @State private var isLoading = true
    
    var body: some View {
        Group {
            if let image = image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: 300)
                    .cornerRadius(8)
                    .onTapGesture {
                        // TODO: Full screen preview
                    }
            } else if isLoading {
                ProgressView()
                    .frame(width: 200, height: 200)
            } else {
                Text("Failed to load image")
                    .foregroundColor(.secondary)
            }
        }
        .onAppear {
            loadImage()
        }
    }
    
    private func loadImage() {
        // Decode base64 to image
        guard let data = Data(base64Encoded: imageContent.data) else {
            isLoading = false
            return
        }
        
        image = UIImage(data: data)
        isLoading = false
    }
}
```

#### 2.2 Handle Image Content in Message.swift

The existing `MessageContent` enum should already support image - verify and extend if needed:

```swift
// In Message.swift - ensure ImageContent is properly defined
// Should already exist from goosed API types

// Verify decoding works
enum MessageContent: Codable {
    case text(TextContent)
    case image(ImageContent)
    case toolRequest(ToolRequestContent)
    case toolResponse(ToolResponseContent)
    // ... other cases
}

struct ImageContent: Codable {
    let type = "image"
    let data: String        // base64
    let mimeType: String    // e.g. "image/png"
}
```

### Phase 3: Advanced Features

#### 3.1 Camera Support

Add camera capture option:

```swift
// Add to ChatInputView
@State private var showingCamera = false

// Camera button
Button(action: { showingCamera = true }) {
    Image(systemName: "camera")
}
.sheet(isPresented: $showingCamera) {
    ImagePicker(sourceType: .camera) { image in
        addCameraImage(image)
    }
}
```

#### 3.2 Image from Files App

Add document picker for selecting images from Files:

```swift
import UniformTypeIdentifiers

@State private var showingDocumentPicker = false

// Document picker button
Button(action: { showingDocumentPicker = true }) {
    Image(systemName: "folder")
}
.sheet(isPresented: $showingDocumentPicker) {
    DocumentPicker(contentTypes: [.image]) { urls in
        loadImagesFromUrls(urls)
    }
}
```

#### 3.3 Image Paste from Clipboard

Add clipboard monitoring:

```swift
// Check clipboard on text field focus
.onAppear {
    if UIPasteboard.general.hasImages {
        // Show option to paste image
    }
}
```

## Strategy 2: Working Directory Autocomplete

### Current Implementation

In `GooseAPIService.swift`, working directory is used when starting an agent:

```swift
func startAgent(workingDir: String? = nil) async throws -> (sessionId: String, messages: [Message]) {
    // ...
    let effectiveWorkingDir = workingDir ?? "."
    let body: [String: Any] = ["working_dir": effectiveWorkingDir]
    // ...
}
```

**Key Insight**: The `ChatSession` model already includes `workingDir: String?`, and the `/sessions` API returns all sessions with their working directories! This means we can extract working directories directly from existing session data without needing local storage.

### Phase 0: Extract from Existing Sessions (Simplest Approach!)

#### 0.1 Fetch Working Directories from Sessions

The API already provides this data - we just need to extract and display it:

```swift
// In GooseAPIService.swift - already exists!
func fetchSessions() async -> Result<[ChatSession], Error> {
    // Returns sessions including workingDir field
}

// New helper function to extract unique working directories
func fetchWorkingDirectories() async -> [String] {
    let result = await fetchSessions()
    
    guard case .success(let sessions) = result else {
        return []
    }
    
    // Extract unique, non-nil working directories
    let directories = sessions
        .compactMap { $0.workingDir }
        .filter { !$0.isEmpty && $0 != "." }
    
    // Get unique directories and sort by frequency
    let directoryCounts = Dictionary(grouping: directories, by: { $0 })
        .mapValues { $0.count }
    
    return directoryCounts
        .sorted { $0.value > $1.value } // Most used first
        .map { $0.key }
}
```

#### 0.2 Simple Suggestion Bubbles UI

Create a lightweight component for working directory suggestions:

```swift
// WorkingDirectorySuggestions.swift
import SwiftUI

struct WorkingDirectorySuggestions: View {
    let directories: [String]
    let onSelect: (String) -> Void
    
    var body: some View {
        if !directories.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Recent working directories")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .padding(.horizontal)
                
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(directories.prefix(10), id: \.self) { dir in
                            DirectoryBubble(path: dir) {
                                onSelect(dir)
                            }
                        }
                    }
                    .padding(.horizontal)
                }
                .frame(height: 36)
            }
        }
    }
}

struct DirectoryBubble: View {
    let path: String
    let onTap: () -> Void
    
    var displayName: String {
        // Show just the last component for cleaner UI
        (path as NSString).lastPathComponent
    }
    
    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 4) {
                Image(systemName: "folder.fill")
                    .font(.system(size: 12))
                
                Text(displayName)
                    .font(.system(size: 13, weight: .medium))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
                Capsule()
                    .fill(Color.blue.opacity(0.1))
            )
            .overlay(
                Capsule()
                    .stroke(Color.blue.opacity(0.3), lineWidth: 1)
            )
        }
        .buttonStyle(PlainButtonStyle())
    }
}

// Preview
struct WorkingDirectorySuggestions_Previews: PreviewProvider {
    static var previews: some View {
        WorkingDirectorySuggestions(
            directories: [
                "/Users/test/Documents/code/goose-ios",
                "/Users/test/Documents/code/goose",
                "/Users/test/projects/demo",
                "/Users/test/Desktop/work"
            ],
            onSelect: { dir in
                print("Selected: \(dir)")
            }
        )
        .padding()
    }
}
```

#### 0.3 Integration into Welcome/New Session View

Add suggestions to the session creation flow:

```swift
// In WelcomeView.swift or wherever new sessions are started
struct NewSessionSection: View {
    @State private var workingDirectory = ""
    @State private var suggestedDirectories: [String] = []
    @State private var isLoadingDirectories = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Manual input field
            VStack(alignment: .leading, spacing: 4) {
                Text("Working Directory")
                    .font(.caption)
                    .foregroundColor(.secondary)
                
                TextField("Enter path or select below", text: $workingDirectory)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
            }
            
            // Suggestion bubbles from existing sessions
            WorkingDirectorySuggestions(
                directories: suggestedDirectories,
                onSelect: { dir in
                    workingDirectory = dir
                }
            )
            
            // Start button
            Button(action: startNewSession) {
                Text("Start Session")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(workingDirectory.isEmpty)
        }
        .padding()
        .onAppear {
            loadDirectorySuggestions()
        }
    }
    
    private func loadDirectorySuggestions() {
        isLoadingDirectories = true
        Task {
            suggestedDirectories = await GooseAPIService.shared.fetchWorkingDirectories()
            isLoadingDirectories = false
        }
    }
    
    private func startNewSession() {
        Task {
            do {
                let (sessionId, _) = try await GooseAPIService.shared.startAgent(
                    workingDir: workingDirectory.isEmpty ? nil : workingDirectory
                )
                // Navigate to chat view...
            } catch {
                print("Failed to start session: \(error)")
            }
        }
    }
}
```

#### 0.4 Showing Working Directory in Session Cards

Enhance existing session cards to show the working directory:

```swift
// In SessionsCard.swift or similar
struct SessionCardEnhanced: View {
    let session: ChatSession
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Existing session info...
            Text(session.description)
                .font(.headline)
            
            // Add working directory display
            if let workingDir = session.workingDir, !workingDir.isEmpty {
                HStack(spacing: 4) {
                    Image(systemName: "folder.fill")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    
                    Text(workingDir)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            
            // Message count, timestamps, etc...
        }
        .padding()
    }
}
```

### Phase 1: Recent Directories Storage (Optional Enhancement)

#### 1.1 Create WorkingDirectoryManager

Create `WorkingDirectoryManager.swift`:

```swift
import Foundation

class WorkingDirectoryManager: ObservableObject {
    static let shared = WorkingDirectoryManager()
    
    @Published var recentDirectories: [WorkingDirectory] = []
    @Published var favoriteDirectories: [WorkingDirectory] = []
    
    private let recentKey = "recent_working_directories"
    private let favoriteKey = "favorite_working_directories"
    private let maxRecent = 10
    
    struct WorkingDirectory: Codable, Identifiable, Equatable {
        let id = UUID()
        let path: String
        let displayName: String
        let lastUsed: Date
        var frequency: Int // usage count
        
        enum CodingKeys: String, CodingKey {
            case path, displayName, lastUsed, frequency
        }
    }
    
    init() {
        loadDirectories()
    }
    
    /// Add a directory to recent list
    func recordDirectory(_ path: String) {
        let displayName = (path as NSString).lastPathComponent
        
        // Check if already exists
        if let index = recentDirectories.firstIndex(where: { $0.path == path }) {
            // Update existing
            var dir = recentDirectories[index]
            dir.lastUsed = Date()
            dir.frequency += 1
            recentDirectories.remove(at: index)
            recentDirectories.insert(dir, at: 0)
        } else {
            // Add new
            let dir = WorkingDirectory(
                path: path,
                displayName: displayName,
                lastUsed: Date(),
                frequency: 1
            )
            recentDirectories.insert(dir, at: 0)
        }
        
        // Keep only max recent
        if recentDirectories.count > maxRecent {
            recentDirectories = Array(recentDirectories.prefix(maxRecent))
        }
        
        saveDirectories()
    }
    
    /// Get suggestions based on query
    func suggestions(for query: String) -> [WorkingDirectory] {
        let allDirs = favoriteDirectories + recentDirectories
        
        if query.isEmpty {
            // Return sorted by frequency and recency
            return allDirs.sorted { dir1, dir2 in
                if dir1.frequency == dir2.frequency {
                    return dir1.lastUsed > dir2.lastUsed
                }
                return dir1.frequency > dir2.frequency
            }
        }
        
        // Filter by query
        return allDirs.filter { dir in
            dir.path.lowercased().contains(query.lowercased()) ||
            dir.displayName.lowercased().contains(query.lowercased())
        }.sorted { dir1, dir2 in
            // Prioritize matches in display name
            let query = query.lowercased()
            let name1Matches = dir1.displayName.lowercased().contains(query)
            let name2Matches = dir2.displayName.lowercased().contains(query)
            
            if name1Matches != name2Matches {
                return name1Matches
            }
            
            return dir1.frequency > dir2.frequency
        }
    }
    
    /// Toggle favorite status
    func toggleFavorite(_ path: String) {
        if let index = favoriteDirectories.firstIndex(where: { $0.path == path }) {
            favoriteDirectories.remove(at: index)
        } else if let dir = recentDirectories.first(where: { $0.path == path }) {
            favoriteDirectories.append(dir)
        }
        saveDirectories()
    }
    
    private func loadDirectories() {
        if let data = UserDefaults.standard.data(forKey: recentKey),
           let decoded = try? JSONDecoder().decode([WorkingDirectory].self, from: data) {
            recentDirectories = decoded
        }
        
        if let data = UserDefaults.standard.data(forKey: favoriteKey),
           let decoded = try? JSONDecoder().decode([WorkingDirectory].self, from: data) {
            favoriteDirectories = decoded
        }
    }
    
    private func saveDirectories() {
        if let encoded = try? JSONEncoder().encode(recentDirectories) {
            UserDefaults.standard.set(encoded, forKey: recentKey)
        }
        
        if let encoded = try? JSONEncoder().encode(favoriteDirectories) {
            UserDefaults.standard.set(encoded, forKey: favoriteKey)
        }
    }
}
```

### Phase 2: Directory Picker with Autocomplete

#### 2.1 Create WorkingDirectoryPicker View

Create `WorkingDirectoryPicker.swift`:

```swift
import SwiftUI

struct WorkingDirectoryPicker: View {
    @StateObject private var manager = WorkingDirectoryManager.shared
    @Binding var selectedPath: String
    @State private var searchQuery = ""
    @State private var showingFilePicker = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Search field
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.secondary)
                
                TextField("Search or enter path...", text: $searchQuery)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
                
                Button(action: { showingFilePicker = true }) {
                    Image(systemName: "folder")
                }
            }
            .padding()
            
            Divider()
            
            // Suggestions list
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    let suggestions = manager.suggestions(for: searchQuery)
                    
                    if suggestions.isEmpty && !searchQuery.isEmpty {
                        Text("No matching directories")
                            .foregroundColor(.secondary)
                            .padding()
                    } else {
                        ForEach(suggestions) { dir in
                            DirectoryRow(
                                directory: dir,
                                isSelected: dir.path == selectedPath,
                                onSelect: {
                                    selectedPath = dir.path
                                    manager.recordDirectory(dir.path)
                                },
                                onToggleFavorite: {
                                    manager.toggleFavorite(dir.path)
                                }
                            )
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $showingFilePicker) {
            // TODO: Implement file picker for directory selection
            // iOS doesn't have native directory picker, might need workaround
        }
    }
}

struct DirectoryRow: View {
    let directory: WorkingDirectoryManager.WorkingDirectory
    let isSelected: Bool
    let onSelect: () -> Void
    let onToggleFavorite: () -> Void
    
    var body: some View {
        Button(action: onSelect) {
            HStack {
                Image(systemName: "folder.fill")
                    .foregroundColor(.blue)
                
                VStack(alignment: .leading) {
                    Text(directory.displayName)
                        .font(.headline)
                    
                    Text(directory.path)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                
                Spacer()
                
                if directory.frequency > 1 {
                    Text("\(directory.frequency)x")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                Button(action: onToggleFavorite) {
                    Image(systemName: "star.fill")
                        .foregroundColor(isFavorite ? .yellow : .gray)
                }
            }
            .padding()
            .background(isSelected ? Color.blue.opacity(0.1) : Color.clear)
        }
        .buttonStyle(PlainButtonStyle())
    }
    
    private var isFavorite: Bool {
        WorkingDirectoryManager.shared.favoriteDirectories.contains { $0.path == directory.path }
    }
}
```

#### 2.2 Integrate into New Session Flow

Update `WelcomeView.swift` or wherever sessions are created:

```swift
struct NewSessionView: View {
    @State private var workingDirectory = ""
    @State private var showingDirectoryPicker = false
    
    var body: some View {
        VStack {
            // Working directory section
            Button(action: { showingDirectoryPicker = true }) {
                HStack {
                    Text("Working Directory")
                    Spacer()
                    Text(workingDirectory.isEmpty ? "Select..." : workingDirectory)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
            .sheet(isPresented: $showingDirectoryPicker) {
                WorkingDirectoryPicker(selectedPath: $workingDirectory)
            }
            
            // Start session button
            Button("Start Session") {
                startSession(workingDir: workingDirectory)
            }
        }
    }
    
    private func startSession(workingDir: String) {
        // Record directory usage
        if !workingDir.isEmpty {
            WorkingDirectoryManager.shared.recordDirectory(workingDir)
        }
        
        // Create session with working directory
        // ... existing session creation logic
    }
}
```

### Phase 3: Smart Suggestions

#### 3.1 Git Repository Detection

Enhance suggestions to detect and prioritize git repositories:

```swift
extension WorkingDirectoryManager {
    /// Check if path is a git repository
    func isGitRepository(_ path: String) -> Bool {
        let gitPath = (path as NSString).appendingPathComponent(".git")
        return FileManager.default.fileExists(atPath: gitPath)
    }
    
    /// Get git repository name
    func gitRepositoryName(_ path: String) -> String? {
        // Read from .git/config or use path name
        // Implementation depends on whether we can access .git/config
        return nil
    }
}
```

#### 3.2 Common Paths

Add common development paths:

```swift
extension WorkingDirectoryManager {
    var commonPaths: [String] {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return [
            "\(home)/Documents",
            "\(home)/Documents/code",
            "\(home)/Desktop",
            "\(home)/Downloads"
        ].filter { FileManager.default.fileExists(atPath: $0) }
    }
}
```

## Implementation Priority

### Must Have (MVP) - Start Here! 🚀
1. ✅ **Working Directory Suggestion Bubbles** (Phase 0 - Simplest!)
   - Uses existing session data from API
   - No local storage needed
   - Just extract, count, and display
   - Can be done in ~2 hours
2. ✅ **Image Input from Photo Library** (Phase 1.1-1.3)
3. ✅ **Image Display in Messages** (Phase 2.1-2.2)

### Should Have - Quick Wins
1. 🔄 **Show Working Dir in Session Cards** (Phase 0.4)
2. 🔄 **Camera Capture** (Phase 3.1 of Images)
3. 🔄 **Image Paste from Clipboard** (Phase 3.3 of Images)

### Nice to Have - Future Enhancements
1. 📋 **Local Directory Storage & Favorites** (Phase 1-2 of Working Dir)
   - Only if Phase 0 isn't sufficient
   - Adds client-side caching and favorites
2. 📋 **Full Screen Image Preview**
3. 📋 **Image from Files App** (Phase 3.2)
4. 📋 **Git Repository Detection** (Phase 3.1 of Working Dir)
5. 📋 **Image Editing/Annotation**

### Implementation Order Recommendation:
1. **Day 1**: Working directory bubbles (Phase 0) - Quick win!
2. **Day 2-3**: Image input UI (Photo library)
3. **Day 4-5**: Image display in messages
4. **Week 2**: Camera support, polish, testing

## Technical Considerations

### Image Support

**Performance**:
- Compress images before encoding to base64 (target: < 5MB per image)
- Lazy load images in message history
- Cache decoded images in memory
- Consider progressive loading for large images

**Storage**:
- Images are not stored locally (sent as base64 to goosed)
- Goosed stores them in session data
- iOS memory limits may constrain number of images in view

**UX**:
- Show upload progress for large images
- Limit number of images per message (suggest: 5)
- Provide visual feedback for image processing
- Handle orientation properly (EXIF data)

### Working Directory

**iOS Limitations**:
- Apps are sandboxed - cannot access arbitrary file system paths
- No native directory picker in iOS
- Paths would need to be entered manually or selected from predefined list
- **Alternative**: Use symbolic names or shortcuts instead of actual paths

**Potential Solutions**:
1. **Text input with suggestions** (most practical)
2. **Predefined bookmarks** (user-managed list)
3. **URL/shortcut system** (bookmark-style access)
4. **Rely on goosed server's working directory** (simplest)

**Recommended Approach**:
- Use text input with autocomplete for working directory
- Focus on recent/favorite directories that user types
- Show common patterns (~/Documents, ~/code, etc.)
- Don't try to browse iOS filesystem (won't work due to sandboxing)

## API Compatibility

### Image Messages

The API is already compatible - just need to send proper format:

```json
{
  "messages": [
    {
      "role": "user",
      "content": [
        {
          "type": "text",
          "text": "What's in this image?"
        },
        {
          "type": "image",
          "data": "base64EncodedImageData...",
          "mimeType": "image/jpeg"
        }
      ],
      "created": 1234567890,
      "metadata": {
        "userVisible": true,
        "agentVisible": true
      }
    }
  ],
  "session_id": "session-id-here"
}
```

### Working Directory

Already supported via `startAgent` endpoint:

```json
POST /agent/start
{
  "working_dir": "/path/to/directory"
}
```

## Testing Plan

### Image Support Testing

1. **Unit Tests**:
   - Base64 encoding/decoding
   - Image compression logic
   - MIME type detection

2. **Integration Tests**:
   - Send message with single image
   - Send message with multiple images
   - Send message with text + images
   - Receive message with images from assistant

3. **UI Tests**:
   - Select image from photo library
   - Display image preview in input
   - Remove image from pending list
   - Display image in message history

### Working Directory Testing

1. **Unit Tests**:
   - Directory suggestion algorithm
   - Favorite toggle logic
   - Persistence (save/load)

2. **Integration Tests**:
   - Create session with working directory
   - Verify working directory sent to API
   - Recent directory list updates

## Migration Notes

- No breaking changes to existing code
- Image support is additive (new content type)
- Working directory already exists, just adding UI
- All changes are backward compatible

## Next Steps

1. **Week 1**: Implement image input UI (Phase 1)
2. **Week 2**: Implement image display in messages (Phase 2)
3. **Week 3**: Implement working directory manager (Phase 1)
4. **Week 4**: Implement directory picker UI (Phase 2)
5. **Week 5**: Polish and testing

## References

- Goosed API: `/Users/micn/Documents/code/goose/crates/goose-server/`
- Desktop Implementation: `/Users/micn/Documents/code/goose/ui/desktop/`
- iOS Message Models: `Goose/Message.swift`
- iOS API Service: `Goose/GooseAPIService.swift`
