import SwiftUI
import UIKit
import XCTest

@MainActor
extension XCTestCase {
    func snapshot<V: View>(
        for view: V,
        size: CGSize,
        interfaceStyle: UIUserInterfaceStyle = .light,
        contentSizeCategory: UIContentSizeCategory = .large
    ) -> UIImage {
        let colorScheme: ColorScheme = interfaceStyle == .dark ? .dark : .light
        let dynamicTypeSize = DynamicTypeSize(contentSizeCategory) ?? .large
        let wrappedView = view
            .environment(\.colorScheme, colorScheme)
            .environment(\.dynamicTypeSize, dynamicTypeSize)

        let controller = UIHostingController(rootView: wrappedView)
        controller.overrideUserInterfaceStyle = interfaceStyle
        controller.traitOverrides.userInterfaceStyle = interfaceStyle
        controller.traitOverrides.preferredContentSizeCategory = contentSizeCategory

        let container = UIViewController()
        let window: UIWindow
        if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
            window = UIWindow(windowScene: scene)
        } else {
            window = UIWindow(frame: CGRect(origin: .zero, size: size))
        }
        window.overrideUserInterfaceStyle = interfaceStyle
        window.rootViewController = container
        window.makeKeyAndVisible()

        container.addChild(controller)
        container.view.addSubview(controller.view)
        controller.view.frame = CGRect(origin: .zero, size: size)
        controller.didMove(toParent: container)

        controller.view.setNeedsLayout()
        controller.view.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.35))

        let format = UIGraphicsImageRendererFormat()
        format.scale = 2.0
        format.opaque = true

        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { _ in
            controller.view.drawHierarchy(in: controller.view.bounds, afterScreenUpdates: true)
        }

        controller.willMove(toParent: nil)
        controller.view.removeFromSuperview()
        controller.removeFromParent()
        window.isHidden = true
        window.rootViewController = nil

        return image
    }

    func assert(
        snapshot: UIImage,
        named name: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let snapshotURL = makeSnapshotURL(named: name, file: file)
        let snapshotData = makeSnapshotData(for: snapshot, file: file, line: line)

        if ProcessInfo.processInfo.environment["RECORD_SNAPSHOTS"] == "1" {
            writeSnapshot(data: snapshotData, to: snapshotURL, file: file, line: line)
            return
        }

        guard let storedSnapshotData = try? Data(contentsOf: snapshotURL) else {
            XCTFail(
                "Failed to load stored snapshot at URL: \(snapshotURL). Run with RECORD_SNAPSHOTS=1 to record.",
                file: file,
                line: line
            )
            return
        }

        if snapshotData == storedSnapshotData {
            return
        }

        guard let candidateData = snapshotData,
              let candidateImage = UIImage(data: candidateData),
              let storedImage = UIImage(data: storedSnapshotData) else {
            XCTFail("Failed to decode snapshot image at URL: \(snapshotURL)", file: file, line: line)
            return
        }

        if !imagesMatch(candidateImage, storedImage) {
            let temporarySnapshotURL = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
                .appendingPathComponent(snapshotURL.lastPathComponent)
            try? snapshotData?.write(to: temporarySnapshotURL)
            XCTFail(
                "New snapshot does not match stored snapshot. New: \(temporarySnapshotURL), Stored: \(snapshotURL)",
                file: file,
                line: line
            )
        }
    }

    private func imagesMatch(
        _ lhs: UIImage,
        _ rhs: UIImage,
        perChannelTolerance: UInt8 = 2
    ) -> Bool {
        guard let lhsCG = lhs.cgImage,
              let rhsCG = rhs.cgImage,
              lhsCG.width == rhsCG.width,
              lhsCG.height == rhsCG.height,
              let lhsPixels = rgbaBytes(for: lhsCG),
              let rhsPixels = rgbaBytes(for: rhsCG),
              lhsPixels.count == rhsPixels.count else {
            return false
        }

        for index in lhsPixels.indices {
            let delta = lhsPixels[index] >= rhsPixels[index]
                ? lhsPixels[index] - rhsPixels[index]
                : rhsPixels[index] - lhsPixels[index]
            if delta > perChannelTolerance {
                return false
            }
        }
        return true
    }

    private func rgbaBytes(for image: CGImage) -> [UInt8]? {
        let width = image.width
        let height = image.height
        let bytesPerRow = width * 4
        var bytes = [UInt8](repeating: 0, count: bytesPerRow * height)
        let targetColorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

        guard let context = CGContext(
            data: &bytes,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: targetColorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return bytes
    }

    private func writeSnapshot(data: Data?, to url: URL, file: StaticString, line: UInt) {
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try data?.write(to: url)
        } catch {
            XCTFail("Failed to record snapshot: \(error)", file: file, line: line)
        }
    }

    private func makeSnapshotURL(named name: String, file: StaticString) -> URL {
        let baseDirectory = URL(fileURLWithPath: String(describing: file))
            .deletingLastPathComponent()
            .appendingPathComponent("snapshots")
        let majorVersion = ProcessInfo.processInfo.operatingSystemVersion.majorVersion
        let versionedDirectory = majorVersion >= 27
            ? baseDirectory.appendingPathComponent("ios27")
            : baseDirectory
        return versionedDirectory.appendingPathComponent("\(name).png")
    }

    private func makeSnapshotData(for snapshot: UIImage, file: StaticString, line: UInt) -> Data? {
        guard let data = snapshot.pngData() else {
            XCTFail("Failed to generate PNG data from snapshot", file: file, line: line)
            return nil
        }
        return data
    }
}
