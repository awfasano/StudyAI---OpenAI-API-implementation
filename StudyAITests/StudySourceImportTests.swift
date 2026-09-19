import XCTest
import UIKit
import PDFKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
@testable import StudyAI

final class StudySourceImportTests: XCTestCase {
    func testLargePNGBecomesBoundedJPEGWithAspectRatioAndNoSourceMetadata() throws {
        let source = try imageData(width: 3_200, height: 1_600, includeMetadata: true)
        let image = try StudySourceImageEncoder.prepare(data: source, displayName: "Class notes.png")

        XCTAssertEqual(image.pixelWidth, 2_048)
        XCTAssertEqual(image.pixelHeight, 1_024)
        XCTAssertLessThanOrEqual(image.jpegData.count, 1_000_000)
        XCTAssertEqual(image.displayName, "Class notes.png")
        let encoded = try XCTUnwrap(CGImageSourceCreateWithData(image.jpegData as CFData, nil))
        XCTAssertEqual(CGImageSourceGetType(encoded) as String?, UTType.jpeg.identifier)
        let properties = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(encoded, 0, nil) as? [CFString: Any])
        XCTAssertNil(properties[kCGImagePropertyGPSDictionary])
        let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any]
        XCTAssertNil(exif?[kCGImagePropertyExifUserComment])
        let tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
        XCTAssertNil(tiff?[kCGImagePropertyTIFFArtist])
        XCTAssertEqual((properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue, image.pixelWidth)
        XCTAssertEqual((properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue, image.pixelHeight)
    }

    func testExifRotationsAndMirroringAreBakedIntoUprightDimensions() throws {
        for orientation in 1...8 {
            let source = try imageData(width: 120, height: 60, type: .jpeg, orientation: orientation)
            let image = try StudySourceImageEncoder.prepare(data: source, displayName: "Rotated notes.jpg")
            let swapsAxes = (5...8).contains(orientation)
            XCTAssertEqual(image.pixelWidth, swapsAxes ? 60 : 120)
            XCTAssertEqual(image.pixelHeight, swapsAxes ? 120 : 60)
            let encoded = try XCTUnwrap(CGImageSourceCreateWithData(image.jpegData as CFData, nil))
            let properties = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(encoded, 0, nil) as? [CFString: Any])
            XCTAssertEqual((properties[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1, 1)
            if orientation == 6 {
                // Source left is red, right is blue. A 90-degree clockwise
                // orientation must produce red above blue, not merely swap labels.
                let top = try pixel(in: image.jpegData, x: 30, y: 20)
                let bottom = try pixel(in: image.jpegData, x: 30, y: 100)
                XCTAssertGreaterThan(top.red, 200)
                XCTAssertLessThan(top.blue, 50)
                XCTAssertGreaterThan(bottom.blue, 200)
                XCTAssertLessThan(bottom.red, 50)
            }
        }
    }

    func testTransparentPixelsAreCompositedOntoWhite() throws {
        let source = try imageData(width: 40, height: 20, transparent: true)
        let image = try StudySourceImageEncoder.prepare(data: source, displayName: "Transparent.png")
        let sample = try pixel(in: image.jpegData, x: 20, y: 10)
        XCTAssertGreaterThan(sample.red, 245)
        XCTAssertGreaterThan(sample.green, 245)
        XCTAssertGreaterThan(sample.blue, 245)
    }

    func testDetailedImageAdaptsToEncodedByteLimit() throws {
        let source = try imageData(width: 2_048, height: 1_536, noise: true)
        XCTAssertLessThan(source.count, StudySourceImageEncoder.maximumInputBytes)

        let image = try StudySourceImageEncoder.prepare(data: source, displayName: "Detailed.png")

        XCTAssertGreaterThan(image.jpegData.count, 0)
        XCTAssertLessThanOrEqual(image.jpegData.count, 1_000_000)
        XCTAssertLessThanOrEqual(max(image.pixelWidth, image.pixelHeight), 2_048)
        XCTAssertGreaterThanOrEqual(max(image.pixelWidth, image.pixelHeight), 512)
        XCTAssertEqual(Double(image.pixelWidth) / Double(image.pixelHeight), 4.0 / 3.0, accuracy: 0.003)
        let encoded = try XCTUnwrap(CGImageSourceCreateWithData(image.jpegData as CFData, nil))
        XCTAssertNotNil(CGImageSourceCreateImageAtIndex(encoded, 0, nil))
    }

    func testHEICInputWhenFixtureEncodingIsSupported() throws {
        let encoders = CGImageDestinationCopyTypeIdentifiers() as? [String] ?? []
        try XCTSkipUnless(encoders.contains(UTType.heic.identifier), "This runtime cannot generate a HEIC fixture.")
        let source: Data
        do { source = try imageData(width: 120, height: 60, type: .heic) }
        catch { throw XCTSkip("The test runtime's HEIC encoder is unavailable: \(error)") }
        let image = try StudySourceImageEncoder.prepare(data: source, displayName: "Notes.heic")
        XCTAssertEqual(image.pixelWidth, 120)
        XCTAssertEqual(image.pixelHeight, 60)
        let encoded = try XCTUnwrap(CGImageSourceCreateWithData(image.jpegData as CFData, nil))
        XCTAssertEqual(CGImageSourceGetType(encoded) as String?, UTType.jpeg.identifier)
    }

    func testEmptyNonimageAndOversizedImageBytesAreRejected() throws {
        for invalid in [Data(), Data("These are text notes, not an image.".utf8), Data([0xFF, 0xD8, 0x00])] {
            XCTAssertThrowsError(try StudySourceImageEncoder.prepare(data: invalid, displayName: "Invalid.jpg")) { error in
                XCTAssertEqual(error as? StudySourceImportError, .unreadableImage)
            }
        }
        let oversized = Data(repeating: 0, count: StudySourceImageEncoder.maximumInputBytes + 1)
        XCTAssertThrowsError(try StudySourceImageEncoder.prepare(data: oversized, displayName: "Too large.jpg")) { error in
            XCTAssertEqual(error as? StudySourceImportError, .imageFileTooLarge)
        }
    }

    func testFileImportKeepsOriginalUntouchedAndUsesOnlyFilename() throws {
        let original = try imageData(width: 80, height: 40)
        try withFile(data: original, name: "Biology notes.png") { url in
            let image = try StudySourceImageEncoder.prepare(url: url)
            XCTAssertEqual(image.displayName, "Biology notes.png")
            XCTAssertEqual(image.pixelWidth, 80)
            XCTAssertEqual(image.pixelHeight, 40)
            XCTAssertEqual(try Data(contentsOf: url), original)
            // A sparse oversized source is rejected using its size, before loading it.
            let handle = try FileHandle(forWritingTo: url)
            try handle.truncate(atOffset: UInt64(StudySourceImageEncoder.maximumInputBytes + 1))
            try handle.close()
            XCTAssertThrowsError(try StudySourceImageEncoder.prepare(url: url)) { error in
                XCTAssertEqual(error as? StudySourceImportError, .imageFileTooLarge)
            }
        }
    }

    func testTextAtCharacterLimitPreservesWhitespaceAndLineBreaksExactly() throws {
        let text = "\n" + String(repeating: "a", count: 11_998) + "\n"
        XCTAssertEqual(text.count, 12_000)
        try withFile(data: Data(text.utf8)) { url in
            XCTAssertEqual(try SourceTextImporter.read(url: url), text)
        }
        // Character limits match the request model's Swift Character semantics.
        let combiningText = String(repeating: "e\u{301}", count: 12_000)
        try withFile(data: Data(combiningText.utf8)) { url in
            XCTAssertEqual(try SourceTextImporter.read(url: url), combiningText)
        }
    }

    func testTextAtUTF8ByteLimitSucceedsAndEitherExcessLimitFails() throws {
        let exactBytes = String(repeating: "🧠", count: 12_000)
        XCTAssertEqual(exactBytes.utf8.count, 48_000)
        try withFile(data: Data(exactBytes.utf8)) { url in
            XCTAssertEqual(try SourceTextImporter.read(url: url), exactBytes)
        }
        try withFile(data: Data((exactBytes + "a").utf8)) { url in
            XCTAssertThrowsError(try SourceTextImporter.read(url: url)) { error in
                XCTAssertEqual(error as? StudySourceImportError, .textFileTooLarge)
            }
        }
        try withFile(data: Data(String(repeating: "a", count: 12_001).utf8)) { url in
            XCTAssertThrowsError(try SourceTextImporter.read(url: url)) { error in
                XCTAssertEqual(error as? StudySourceImportError, .textTooLong)
            }
        }
    }

    func testInvalidUTF8AndEmptyTextFailWithoutReplacementOrTruncation() throws {
        for invalid in [Data([0xC3, 0x28]), Data([0xFF, 0xFE, 0x41, 0x00]), Data([0x61, 0x00, 0x62])] {
            try withFile(data: invalid) { url in
                XCTAssertThrowsError(try SourceTextImporter.read(url: url)) { error in
                    XCTAssertEqual(error as? StudySourceImportError, .invalidTextEncoding)
                }
            }
        }
        for empty in [Data(), Data(" \r\n\t".utf8), Data("\u{FEFF} \n".utf8)] {
            try withFile(data: empty) { url in
                XCTAssertThrowsError(try SourceTextImporter.read(url: url)) { error in
                    XCTAssertEqual(error as? StudySourceImportError, .emptyText)
                }
            }
        }
    }

    func testUnavailableDirectoriesAndNonfileURLsFailReadably() throws {
        let remote = try XCTUnwrap(URL(string: "https://example.com/notes.txt"))
        XCTAssertThrowsError(try SourceTextImporter.read(url: remote)) { error in
            XCTAssertEqual(error as? StudySourceImportError, .unreadableFile)
        }
        try withFile(data: Data("Study notes".utf8)) { url in
            XCTAssertThrowsError(try SourceTextImporter.read(url: url.deletingLastPathComponent())) { error in
                XCTAssertEqual(error as? StudySourceImportError, .unreadableFile)
            }
            try FileManager.default.removeItem(at: url)
            XCTAssertThrowsError(try SourceTextImporter.read(url: url)) { error in
                XCTAssertEqual(error as? StudySourceImportError, .unreadableFile)
            }
        }
    }

    @MainActor func testMultipleTextFilesAndPDFPagesImportWithoutLosingPageNumbers() throws {
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 300, height: 400))
        let pdf = renderer.pdfData { context in
            for title in ["Biology membranes", "Biology energy"] {
                context.beginPage()
                (title as NSString).draw(at: CGPoint(x: 20, y: 20), withAttributes: [.font: UIFont.systemFont(ofSize: 18)])
            }
        }
        try withFile(data: pdf, name: "private-course.pdf") { pdfURL in
            try withFile(data: Data("Additional notes about transport.".utf8), name: "extra.txt") { textURL in
                let imported = try SourceMaterialImporter.read(urls: [pdfURL, textURL])
                XCTAssertEqual(imported.documents.count, 3)
                XCTAssertEqual(imported.documents[0].pageNumber, 1)
                XCTAssertEqual(imported.documents[1].pageNumber, 2)
                XCTAssertNil(imported.documents[2].pageNumber)
                XCTAssertTrue(imported.documents[0].text.contains("membranes"))
                XCTAssertTrue(imported.documents[1].text.contains("energy"))
                XCTAssertEqual(imported.documents[2].text, "Additional notes about transport.")
                XCTAssertTrue(imported.images.isEmpty)
                XCTAssertEqual(try Data(contentsOf: pdfURL), pdf)
            }
        }
    }

    @MainActor func testScannedPDFPageImportsAsBoundedImageWithActualPageNumber() throws {
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 300, height: 400))
        let pdf = renderer.pdfData { context in
            context.beginPage()
            UIColor.blue.setFill()
            context.cgContext.fill(CGRect(x: 30, y: 30, width: 240, height: 300))
        }
        try withFile(data: pdf, name: "diagram.pdf") { url in
            let imported = try SourceMaterialImporter.read(urls: [url])
            XCTAssertTrue(imported.documents.isEmpty)
            let image = try XCTUnwrap(imported.images.first)
            XCTAssertEqual(image.pageNumber, 1)
            XCTAssertLessThanOrEqual(image.jpegData.count, SourceStudyLimits.imageBytes)
            XCTAssertLessThanOrEqual(max(image.pixelWidth, image.pixelHeight), SourceStudyLimits.imageDimension)
            let evidence = try SourceEvidenceArchive.items(for: StudySourceDraft(images: [image]))
            XCTAssertEqual(evidence.first?.location.label, "Source picture 1, page 1")
        }
    }

    @MainActor func testLongPDFAndCombinedTextLimitsFailWithoutPartialImport() throws {
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 100, height: 100))
        let pdf = renderer.pdfData { context in
            for _ in 0..<13 { context.beginPage() }
        }
        try withFile(data: pdf, name: "long.pdf") { url in
            XCTAssertThrowsError(try SourceMaterialImporter.read(urls: [url]))
        }
        try withFile(data: Data(String(repeating: "a", count: 8_000).utf8)) { first in
            try withFile(data: Data(String(repeating: "b", count: 8_000).utf8)) { second in
                XCTAssertThrowsError(try SourceMaterialImporter.read(urls: [first, second]))
            }
        }
    }

    private func withFile<T>(data: Data, name: String = "notes.txt", perform: (URL) throws -> T) throws -> T {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent(name)
        try data.write(to: url)
        return try perform(url)
    }

    private enum FixtureError: Error { case couldNotCreateImage, couldNotEncodeImage }

    /// Every fixture is made locally from deterministic pixels, with no photos,
    /// network access, or user library permissions.
    private func imageData(width: Int, height: Int, type: UTType = .png, orientation: Int? = nil,
                           includeMetadata: Bool = false, noise: Bool = false, transparent: Bool = false) throws -> Data {
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        var state: UInt32 = 0x1234ABCD
        for row in 0..<height {
            for column in 0..<width {
                let offset = (row * width + column) * 4
                if noise {
                    state = 1_664_525 &* state &+ 1_013_904_223
                    pixels[offset] = UInt8(truncatingIfNeeded: state >> 24)
                    pixels[offset + 1] = UInt8(truncatingIfNeeded: state >> 16)
                    pixels[offset + 2] = UInt8(truncatingIfNeeded: state >> 8)
                } else {
                    pixels[offset] = column < width / 2 ? 255 : 0
                    pixels[offset + 2] = column < width / 2 ? 0 : 255
                }
                pixels[offset + 3] = transparent ? 0 : 255
            }
        }
        guard let provider = CGDataProvider(data: Data(pixels) as CFData),
              let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                                  bytesPerRow: width * 4, space: colorSpace,
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
                                  provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent) else {
            throw FixtureError.couldNotCreateImage
        }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, type.identifier as CFString, 1, nil) else {
            throw FixtureError.couldNotEncodeImage
        }
        var properties: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.95]
        if let orientation { properties[kCGImagePropertyOrientation] = orientation }
        if includeMetadata {
            properties[kCGImagePropertyGPSDictionary] = [kCGImagePropertyGPSLatitude: 42.0, kCGImagePropertyGPSLatitudeRef: "N"]
            properties[kCGImagePropertyExifDictionary] = [kCGImagePropertyExifUserComment: "Private source comment"]
            properties[kCGImagePropertyTIFFDictionary] = [kCGImagePropertyTIFFArtist: "Local Student"]
        }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw FixtureError.couldNotEncodeImage }
        return output as Data
    }

    private func pixel(in data: Data, x: Int, y: Int) throws -> (red: UInt8, green: UInt8, blue: UInt8) {
        let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
        return try pixels.withUnsafeMutableBytes { buffer in
            let context = try XCTUnwrap(CGContext(data: buffer.baseAddress, width: image.width, height: image.height,
                                                 bitsPerComponent: 8, bytesPerRow: image.width * 4, space: space,
                                                 bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            let offset = (y * image.width + x) * 4
            let bytes = buffer.bindMemory(to: UInt8.self)
            return (bytes[offset], bytes[offset + 1], bytes[offset + 2])
        }
    }
}
