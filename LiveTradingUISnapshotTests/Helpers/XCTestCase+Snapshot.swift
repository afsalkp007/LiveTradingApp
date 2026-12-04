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
        let previousTimeZone = NSTimeZone.default
        NSTimeZone.default = TimeZone(secondsFromGMT: 0)!
        defer { NSTimeZone.default = previousTimeZone }

        let wrappedView = view
            .environment(\.colorScheme, interfaceStyle == .dark ? .dark : .light)
            .environment(\.dynamicTypeSize, DynamicTypeSize(contentSizeCategory) ?? .large)
            .environment(\.locale, Locale(identifier: "en_US"))
            .environment(\.timeZone, TimeZone(secondsFromGMT: 0)!)
            .environment(\.calendar, Calendar(identifier: .gregorian))

        let controller = UIHostingController(rootView: wrappedView)
        controller.overrideUserInterfaceStyle = interfaceStyle
        controller.traitOverrides.userInterfaceStyle = interfaceStyle
        controller.traitOverrides.preferredContentSizeCategory = contentSizeCategory

        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let window = scene.map(UIWindow.init(windowScene:))
            ?? UIWindow(frame: CGRect(origin: .zero, size: size))
        window.overrideUserInterfaceStyle = interfaceStyle
        window.frame = CGRect(origin: .zero, size: size)
        window.rootViewController = controller
        window.makeKeyAndVisible()

        controller.view.frame = window.bounds
        controller.view.setNeedsLayout()
        controller.view.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.35))

        let format = UIGraphicsImageRendererFormat()
        format.scale = 2.0
        format.opaque = true

        let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            controller.view.drawHierarchy(in: controller.view.bounds, afterScreenUpdates: true)
        }

        window.isHidden = true
        window.rootViewController = nil
        return image
    }

    func assert(snapshot: UIImage, named name: String, file: StaticString = #filePath, line: UInt = #line) {
        let snapshotURL = makeSnapshotURL(named: name, file: file)
        let snapshotData = makeSnapshotData(for: snapshot, file: file, line: line)

        if ProcessInfo.processInfo.environment["RECORD_SNAPSHOTS"] == "1" {
            store(snapshotData, at: snapshotURL, file: file, line: line)
            return
        }

        guard let storedSnapshotData = try? Data(contentsOf: snapshotURL) else {
            XCTFail(
                "Failed to load stored snapshot at URL: \(snapshotURL). Use `record` or RECORD_SNAPSHOTS=1 to store a snapshot before asserting.",
                file: file,
                line: line
            )
            return
        }

        if snapshotData != storedSnapshotData {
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

    func record(snapshot: UIImage, named name: String, file: StaticString = #filePath, line: UInt = #line) {
        let snapshotURL = makeSnapshotURL(named: name, file: file)
        let snapshotData = makeSnapshotData(for: snapshot, file: file, line: line)
        store(snapshotData, at: snapshotURL, file: file, line: line)
        XCTFail("Record succeeded - use `assert` to compare the snapshot from now on.", file: file, line: line)
    }

    private func store(_ data: Data?, at url: URL, file: StaticString, line: UInt) {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data?.write(to: url)
        } catch {
            XCTFail("Failed to record snapshot: \(error)", file: file, line: line)
        }
    }

    private func makeSnapshotURL(named name: String, file: StaticString) -> URL {
        URL(fileURLWithPath: String(describing: file))
            .deletingLastPathComponent()
            .appendingPathComponent("snapshots")
            .appendingPathComponent("\(name).png")
    }

    private func makeSnapshotData(for snapshot: UIImage, file: StaticString, line: UInt) -> Data? {
        guard let data = snapshot.pngData() else {
            XCTFail("Failed to generate PNG data from snapshot", file: file, line: line)
            return nil
        }
        return data
    }
}
