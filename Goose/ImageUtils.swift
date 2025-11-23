import UIKit
import Foundation

struct ImageUtils {
    // MARK: - Base64 Conversion
    
    /// Convert UIImage to pure base64 string (no data URL prefix)
    /// Compresses if needed to stay under size limit
    static func imageToBase64(_ image: UIImage) -> String? {
        // Try JPEG first (smaller), fallback to PNG if JPEG fails
        guard let imageData = image.jpegData(compressionQuality: 0.9) ?? image.pngData() else {
            return nil
        }
        
        let maxSize: Int = 5 * 1024 * 1024 // 5MB max
        var finalData = imageData
        
        // Compress if needed (iOS photos can be very large)
        if imageData.count > maxSize {
            finalData = compressImage(image, targetSize: maxSize) ?? imageData
        }
        
        // Return pure base64 string (no data URL prefix!)
        return finalData.base64EncodedString()
    }
    
    /// Convert image data to pure base64 string (no data URL prefix)
    /// Compresses if needed to stay under size limit
    static func imageToBase64(data: Data, mimeType: String) -> String? {
        let maxSize: Int = 5 * 1024 * 1024 // 5MB max
        var imageData = data
        
        // Compress if needed (iOS photos can be very large)
        if data.count > maxSize, let image = UIImage(data: data) {
            imageData = compressImage(image, targetSize: maxSize) ?? data
        }
        
        // Return pure base64 string (no data URL prefix!)
        return imageData.base64EncodedString()
    }
    
    /// Get MIME type from UIImage by converting to data
    static func mimeType(from image: UIImage) -> String {
        // Try JPEG first, fallback to PNG
        if let jpegData = image.jpegData(compressionQuality: 1.0) {
            return mimeType(from: jpegData)
        } else if let pngData = image.pngData() {
            return mimeType(from: pngData)
        }
        return "image/jpeg" // Default
    }
    
    // MARK: - Image Compression
    
    /// Compress image to target size using JPEG compression
    static func compressImage(_ image: UIImage, targetSize: Int) -> Data? {
        var compression: CGFloat = 0.9
        var imageData = image.jpegData(compressionQuality: compression)
        
        // Iteratively reduce quality until we're under the target size
        while let data = imageData, data.count > targetSize, compression > 0.1 {
            compression -= 0.1
            imageData = image.jpegData(compressionQuality: compression)
        }
        
        return imageData
    }
    
    // MARK: - MIME Type Detection
    
    /// Detect MIME type from image data by examining the first byte
    static func mimeType(from data: Data) -> String {
        guard !data.isEmpty else { return "image/jpeg" }
        
        var byte: UInt8 = 0
        data.copyBytes(to: &byte, count: 1)
        
        switch byte {
        case 0xFF:
            return "image/jpeg"
        case 0x89:
            return "image/png"
        case 0x47:
            return "image/gif"
        case 0x49, 0x4D:
            return "image/tiff"
        case 0x52:
            // Check for WEBP (need more bytes)
            if data.count >= 12 {
                let webpHeader = data.subdata(in: 0..<12)
                if let headerString = String(data: webpHeader, encoding: .ascii),
                   headerString.contains("WEBP") {
                    return "image/webp"
                }
            }
            return "image/jpeg"
        default:
            return "image/jpeg" // Default fallback
        }
    }
    
    // MARK: - Thumbnail Generation
    
    /// Create a thumbnail for preview purposes
    static func createThumbnail(from data: Data, size: CGSize = CGSize(width: 80, height: 80)) -> UIImage? {
        guard let image = UIImage(data: data) else { return nil }
        
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { context in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }
    
    // MARK: - Image Validation
    
    /// Check if data is a valid image
    static func isValidImage(data: Data) -> Bool {
        return UIImage(data: data) != nil
    }
    
    /// Get human-readable size string
    static func formatFileSize(_ bytes: Int) -> String {
        let kb = Double(bytes) / 1024.0
        let mb = kb / 1024.0
        
        if mb >= 1.0 {
            return String(format: "%.1f MB", mb)
        } else {
            return String(format: "%.0f KB", kb)
        }
    }
}
