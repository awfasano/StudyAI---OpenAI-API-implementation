import Foundation
import PDFKit
import CoreGraphics
import ImageIO
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

enum StudySourceImportError: LocalizedError, Equatable {
    case imageFileTooLarge
    case unreadableImage
    case imageDimensionsTooLarge
    case imageEncodingFailed
    case unreadableFile
    case photoUnavailable
    case textFileTooLarge
    case invalidTextEncoding
    case emptyText
    case textTooLong
    case tooManyFiles, pdfTooLarge, unreadablePDF

    var errorDescription: String? {
        switch self {
        case .tooManyFiles: return "Choose up to 12 text files or PDF text pages in one set."
        case .pdfTooLarge: return "Choose a PDF smaller than 10 MB."
        case .unreadablePDF: return "Use an unlocked PDF with 1–12 pages. For longer documents, export the pages you need first."
        case .imageFileTooLarge:
            return "This picture is larger than 25 MB. Choose a smaller copy or a screenshot of the page."
        case .unreadableImage:
            return "This file could not be read as a picture. Try a JPEG, PNG, or HEIC image."
        case .imageDimensionsTooLarge:
            return "This picture has too many pixels to prepare safely. Choose a smaller copy or a screenshot of the page."
        case .imageEncodingFailed:
            return "This picture could not be prepared within the upload limit. Try a smaller picture."
        case .unreadableFile:
            return "This file could not be opened. Make sure it is downloaded, then choose it again."
        case .photoUnavailable:
            return "One of the selected pictures could not be loaded. Check your connection and try again."
        case .textFileTooLarge:
            return "This text file is larger than 48 KB. Choose a shorter text file or paste the section you want to study."
        case .invalidTextEncoding:
            return "This file is not readable UTF-8 text. Export it as a plain text file or paste its text instead."
        case .emptyText:
            return "This text file is empty. Choose a file with some study material."
        case .textTooLong:
            return "This text file is longer than 12,000 characters. Choose a shorter file or paste the section you want to study."
        }
    }
}

/// Import functions are synchronous so their caller can perform all disk and
/// image work on a background task. No source metadata is copied into the JPEG.
enum StudySourceImageEncoder {
    static let maximumInputBytes = 25_000_000
    static let maximumJPEGBytes = 1_000_000
    static let maximumLongEdge = 2_048
    // Compressed byte size alone does not protect against enormous raster files.
    static let maximumSourcePixels = 100_000_000

    static func prepare(url: URL) throws -> StudySourceImage {
        let data = try StudySourceFileReader.readScoped(
            url: url, maximumBytes: maximumInputBytes, sizeError: .imageFileTooLarge
        )
        return try prepare(data: data, displayName: url.lastPathComponent)
    }

    static func prepare(data: Data, displayName: String) throws -> StudySourceImage {
        guard data.count <= maximumInputBytes else { throw StudySourceImportError.imageFileTooLarge }
        guard !data.isEmpty,
              let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              CGImageSourceGetCount(source) > 0,
              let sourceType = CGImageSourceGetType(source),
              UTType(sourceType as String)?.conforms(to: .image) == true,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue,
              let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue,
              width.isFinite, height.isFinite, width > 0, height > 0 else {
            throw StudySourceImportError.unreadableImage
        }
        guard width * height <= Double(maximumSourcePixels) else {
            throw StudySourceImportError.imageDimensionsTooLarge
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maximumLongEdge,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let upright = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              upright.width > 0, upright.height > 0 else {
            throw StudySourceImportError.unreadableImage
        }

        let originalLongEdge = max(upright.width, upright.height)
        var targetLongEdge = min(originalLongEdge, maximumLongEdge)
        while targetLongEdge > 0 {
            let scale = Double(targetLongEdge) / Double(originalLongEdge)
            let targetWidth = max(1, Int((Double(upright.width) * scale).rounded()))
            let targetHeight = max(1, Int((Double(upright.height) * scale).rounded()))
            let cleanImage = try renderOpaque(upright, width: targetWidth, height: targetHeight)
            for quality in [0.88, 0.76, 0.64, 0.52] {
                if let jpeg = encodeJPEG(cleanImage, quality: quality), jpeg.count <= maximumJPEGBytes {
                    return StudySourceImage(
                        jpegData: jpeg, pixelWidth: targetWidth, pixelHeight: targetHeight,
                        displayName: cleanDisplayName(displayName)
                    )
                }
            }
            // Retry from the original thumbnail, avoiding repeated resampling.
            // Readability is preferable to progressively extreme JPEG compression.
            guard targetLongEdge > 512 else { break }
            targetLongEdge = max(512, Int(Double(targetLongEdge) * 0.8))
        }
        throw StudySourceImportError.imageEncodingFailed
    }

    private static func cleanDisplayName(_ name: String) -> String {
        let filename = (name as NSString).lastPathComponent.trimmingCharacters(in: .whitespacesAndNewlines)
        return filename.isEmpty ? "Study picture" : String(filename.prefix(120))
    }

    private static func renderOpaque(_ image: CGImage, width: Int, height: Int) throws -> CGImage {
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: width, height: height,
                                      bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
            throw StudySourceImportError.imageEncodingFailed
        }
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(bounds)
        context.interpolationQuality = .high
        context.draw(image, in: bounds)
        guard let rendered = context.makeImage() else { throw StudySourceImportError.imageEncodingFailed }
        return rendered
    }

    private static func encodeJPEG(_ image: CGImage, quality: Double) -> Data? {
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        // Add a newly rendered CGImage, not the original source or its metadata.
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return output as Data
    }
}

enum SourceTextImporter {
    static let maximumBytes = 48_000
    static let maximumCharacters = 12_000

    static func read(url: URL) throws -> String {
        let data = try StudySourceFileReader.readScoped(
            url: url, maximumBytes: maximumBytes, sizeError: .textFileTooLarge
        )
        guard let text = String(data: data, encoding: .utf8), !text.unicodeScalars.contains(where: { $0.value == 0 }) else {
            throw StudySourceImportError.invalidTextEncoding
        }
        guard text.count <= maximumCharacters else { throw StudySourceImportError.textTooLong }
        let blankCharacters = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\u{FEFF}"))
        guard !text.trimmingCharacters(in: blankCharacters).isEmpty else { throw StudySourceImportError.emptyText }
        // Preserve whitespace, line breaks, and every accepted character exactly.
        return text
    }
}

private enum StudySourceFileReader {
    static func readScoped(url: URL, maximumBytes: Int, sizeError: StudySourceImportError) throws -> Data {
        guard url.isFileURL else { throw StudySourceImportError.unreadableFile }
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        var result: Result<Data, Error>?
        var coordinationError: NSError?
        NSFileCoordinator(filePresenter: nil).coordinate(readingItemAt: url, options: [], error: &coordinationError) { coordinatedURL in
            result = Result { try readCurrentFile(url: coordinatedURL, maximumBytes: maximumBytes, sizeError: sizeError) }
        }
        guard let result else { throw StudySourceImportError.unreadableFile }
        return try result.get()
    }

    /// Read at most limit + 1 bytes, including when a file grows after its size
    /// is inspected. Used inside the item-provider callback before its URL expires.
    static func readCurrentFile(url: URL, maximumBytes: Int, sizeError: StudySourceImportError) throws -> Data {
        do {
            guard url.isFileURL else { throw StudySourceImportError.unreadableFile }
            let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            guard values.isRegularFile == true else { throw StudySourceImportError.unreadableFile }
            if let size = values.fileSize, size > maximumBytes { throw sizeError }
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            var data = Data()
            while data.count <= maximumBytes {
                let count = min(64 * 1_024, maximumBytes + 1 - data.count)
                guard let chunk = try handle.read(upToCount: count), !chunk.isEmpty else { break }
                data.append(chunk)
                if data.count > maximumBytes { throw sizeError }
            }
            return data
        } catch let error as StudySourceImportError {
            throw error
        } catch {
            throw StudySourceImportError.unreadableFile
        }
    }
}

// MARK: - Photo picker

/// PHPicker grants access only to selected pictures and needs no full-library
/// authorization. The presenting SwiftUI view controls dismissal on completion.
struct StudySourcePhotoPicker: UIViewControllerRepresentable {
    let selectionLimit: Int
    let onComplete: (Result<[StudySourceImage], Error>) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(capacity: min(max(selectionLimit, 0), 3), onComplete: onComplete)
    }

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var configuration = PHPickerConfiguration()
        configuration.filter = .images
        // PHPicker's zero means unlimited, so never pass zero to the system.
        configuration.selectionLimit = min(max(selectionLimit, 1), 3)
        configuration.selection = .ordered
        configuration.preferredAssetRepresentationMode = .current
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = context.coordinator
        if selectionLimit <= 0 {
            DispatchQueue.main.async { context.coordinator.completeIfNoCapacity() }
        }
        return picker
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        private let capacity: Int
        private let onComplete: (Result<[StudySourceImage], Error>) -> Void
        private let processingQueue = DispatchQueue(label: "com.studyai.source-picture-import", qos: .userInitiated)
        private var isLoading = false
        private var hasCompleted = false
        private var providers: [NSItemProvider] = []
        private var prepared: [StudySourceImage] = []
        private var nextIndex = 0

        init(capacity: Int, onComplete: @escaping (Result<[StudySourceImage], Error>) -> Void) {
            self.capacity = capacity
            self.onComplete = onComplete
        }

        func completeIfNoCapacity() {
            if capacity == 0 { complete(.success([])) }
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            guard !hasCompleted else { return }
            guard !results.isEmpty, capacity > 0 else { complete(.success([])); return }
            guard !isLoading else { return }
            isLoading = true
            providers = Array(results.prefix(capacity)).map(\.itemProvider)
            loadNext()
        }

        private func loadNext() {
            guard !hasCompleted else { return }
            guard providers.indices.contains(nextIndex) else { complete(.success(prepared)); return }
            let provider = providers[nextIndex]
            guard let type = provider.registeredTypeIdentifiers.first(where: { UTType($0)?.conforms(to: .image) == true }) else {
                complete(.failure(StudySourceImportError.unreadableImage))
                return
            }
            let name = provider.suggestedName ?? "Study picture \(nextIndex + 1)"
            let queue = processingQueue
            provider.loadFileRepresentation(forTypeIdentifier: type) { [weak self] url, error in
                // Apple deletes this temporary representation when the callback
                // returns. Own its bounded bytes here; never enqueue the URL.
                let data: Result<Data, Error> = Result {
                    guard error == nil, let url else { throw StudySourceImportError.photoUnavailable }
                    return try StudySourceFileReader.readCurrentFile(
                        url: url, maximumBytes: StudySourceImageEncoder.maximumInputBytes, sizeError: .imageFileTooLarge
                    )
                }
                queue.async {
                    let result = data.flatMap { bytes in
                        Result { try StudySourceImageEncoder.prepare(data: bytes, displayName: name) }
                    }
                    DispatchQueue.main.async { [weak self] in
                        guard let self, !self.hasCompleted else { return }
                        switch result {
                        case .success(let image):
                            self.prepared.append(image)
                            self.nextIndex += 1
                            self.loadNext()
                        case .failure(let error):
                            self.complete(.failure(error))
                        }
                    }
                }
            }
        }

        private func complete(_ result: Result<[StudySourceImage], Error>) {
            guard !hasCompleted else { return }
            hasCompleted = true
            isLoading = false
            providers = []
            prepared = []
            onComplete(result)
        }
    }
}

// MARK: - Multiple note files and PDF pages

struct ImportedStudyMaterials {
    var documents: [StudySourceText] = []
    var images: [StudySourceImage] = []
}

enum SourceMaterialImporter {
    static func read(urls: [URL]) throws -> ImportedStudyMaterials {
        guard urls.count <= 12 else { throw StudySourceImportError.tooManyFiles }
        var result = ImportedStudyMaterials()
        for url in urls {
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            let type = try url.resourceValues(forKeys: [.contentTypeKey]).contentType
            if type?.conforms(to: .image) == true {
                result.images.append(try StudySourceImageEncoder.prepare(url: url))
            } else if type?.conforms(to: .pdf) == true {
                let pdf = try readPDF(url: url)
                result.documents += pdf.documents
                result.images += pdf.images
            } else {
                result.documents.append(StudySourceText(displayName: url.lastPathComponent, text: try SourceTextImporter.read(url: url)))
            }
            try validate(result)
        }
        return result
    }

    static func validate(_ materials: ImportedStudyMaterials) throws {
        guard materials.documents.count <= 12 else { throw StudySourceImportError.tooManyFiles }
        guard materials.images.count <= SourceStudyLimits.maxImages else { throw SourceStudyError.tooManyImages }
        let text = materials.documents.map(\.text).joined(separator: "\n\n")
        guard text.count <= SourceStudyLimits.textChars, text.utf8.count <= SourceStudyLimits.textBytes else { throw SourceStudyError.sourceTooLong }
    }

    private static func readPDF(url: URL) throws -> ImportedStudyMaterials {
        let data = try StudySourceFileReader.readScoped(url: url, maximumBytes: 10_000_000, sizeError: .pdfTooLarge)
        guard let document = PDFDocument(data: data), !document.isLocked, (1...12).contains(document.pageCount) else { throw StudySourceImportError.unreadablePDF }
        var result = ImportedStudyMaterials()
        for index in 0..<document.pageCount {
            guard let page = document.page(at: index) else { throw StudySourceImportError.unreadablePDF }
            if let text = page.string, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                result.documents.append(StudySourceText(displayName: url.lastPathComponent, text: text, pageNumber: index + 1))
            } else {
                guard result.images.count < SourceStudyLimits.maxImages else { throw SourceStudyError.tooManyImages }
                let bounds = page.bounds(for: .mediaBox)
                guard bounds.width.isFinite, bounds.height.isFinite, bounds.width > 0, bounds.height > 0 else { throw StudySourceImportError.unreadablePDF }
                let scale = 2_048 / max(bounds.width, bounds.height)
                let preview = page.thumbnail(of: CGSize(width: bounds.width * scale, height: bounds.height * scale), for: .mediaBox)
                guard let data = preview.pngData() else { throw StudySourceImportError.unreadablePDF }
                var image = try StudySourceImageEncoder.prepare(data: data, displayName: "\(url.lastPathComponent) · page \(index + 1)")
                image.pageNumber = index + 1
                result.images.append(image)
            }
            try validate(result)
        }
        return result
    }
}
