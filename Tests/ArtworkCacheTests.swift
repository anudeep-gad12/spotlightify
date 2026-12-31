import AppKit
import XCTest
@testable import Spotlightify

final class ArtworkCacheTests: XCTestCase {
    func testRetinaThumbnailsKeepCoverDetailWithoutFullSizeRows() throws {
        let url = try XCTUnwrap(URL(string: "https://example.com/art.jpg"))
        let source = try XCTUnwrap(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 300, pixelsHigh: 300, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0
        ))
        let data = try XCTUnwrap(source.representation(using: .png, properties: [:]))
        let row = ArtworkRequest(url: url, points: 38)
        let cover = ArtworkRequest(url: url, points: 132)
        XCTAssertNotEqual(row.key, cover.key)
        XCTAssertEqual(cover, ArtworkRequest(url: url, points: 92))
        let small = try XCTUnwrap(row.thumbnail(from: data))
        XCTAssertEqual(small.width, 76)
        XCTAssertEqual(small.height, 76)
        XCTAssertEqual(cover.thumbnail(from: data)?.width, 264)
        let rowBytes = small.bytesPerRow * small.height
        let sourceBytes = source.bytesPerRow * source.pixelsHigh
        print("ARTWORK sourceBytes=\(sourceBytes) rowBytes=\(rowBytes)")
        XCTAssertLessThan(rowBytes, sourceBytes / 10)
        XCTAssertNil(row.thumbnail(from: Data()))
    }
}
