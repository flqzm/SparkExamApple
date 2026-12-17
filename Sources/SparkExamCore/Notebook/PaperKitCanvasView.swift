import Foundation
import SwiftUI
import PencilKit
import CoreGraphics

#if canImport(PaperKit)
import PaperKit
#endif

#if os(macOS)
import AppKit

@MainActor
@Observable
public final class PaperKitCanvasBridge {
    public weak var paperVC: PaperMarkupViewController?
    public var hasUnsavedChanges: Bool = false
    public var lastSavedDate: Date?
    public var fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    public func saveMarkup() async throws {
        guard let markup = paperVC?.markup else { return }
        let data = try await markup.dataRepresentation()
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: fileURL, options: .atomic)
        hasUnsavedChanges = false
        lastSavedDate = Date()
    }

    public func extractIndexableContent() async -> String? {
        await paperVC?.markup?.indexableContent
    }

    public func insertImage(_ image: NSImage) {
        guard let vc = paperVC,
              var markup = vc.markup,
              let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return }
        let targetSize = CGSize(width: min(360, image.size.width), height: min(260, image.size.height))
        let frame = vc.suggestedFrameForInserting(contentInFrame: CGRect(origin: CGPoint(x: 80, y: 80), size: targetSize))
        markup.insertNewImage(cgImage, frame: frame)
        vc.markup = markup
        hasUnsavedChanges = true
    }

    public func insertTextbox(_ text: String) {
        guard let vc = paperVC, var markup = vc.markup else { return }
        let attr = AttributedString(text)
        let frame = vc.suggestedFrameForInserting(contentInFrame: CGRect(x: 72, y: 72, width: 320, height: 120))
        markup.insertNewTextbox(attributedText: attr, frame: frame)
        vc.markup = markup
        hasUnsavedChanges = true
    }

    public func renderSnapshotCGImage(size: CGSize = CGSize(width: 1200, height: 1600)) async -> CGImage? {
        guard let markup = paperVC?.markup else { return nil }
        let renderRect = CGRect(origin: .zero, size: size)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: Int(size.width),
            height: Int(size.height),
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fill(renderRect)
        await markup.draw(in: ctx, frame: renderRect, options: RenderingOptions())
        return ctx.makeImage()
    }

    public func renderPNGData() async -> Data? {
        guard let cgImage = await renderSnapshotCGImage() else { return nil }
        let rep = NSBitmapImageRep(cgImage: cgImage)
        return rep.representation(using: .png, properties: [:])
    }
}

public final class PaperKitHostViewController: NSViewController, @preconcurrency PaperMarkupViewController.Delegate {
    public let bridge: PaperKitCanvasBridge
    private var paperVC: PaperMarkupViewController!
    private var toolbarVC: MarkupToolbarViewController!

    public init(bridge: PaperKitCanvasBridge) {
        self.bridge = bridge
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override public func loadView() {
        self.view = NSView(frame: NSRect(x: 0, y: 0, width: 900, height: 680))
    }

    override public func viewDidLoad() {
        super.viewDidLoad()

        let initialMarkup: PaperMarkup
        if let data = try? Data(contentsOf: bridge.fileURL),
           let loaded = try? PaperMarkup(dataRepresentation: data) {
            initialMarkup = loaded
        } else {
            initialMarkup = PaperMarkup(bounds: CGRect(x: 0, y: 0, width: 1200, height: 1600))
        }

        paperVC = PaperMarkupViewController(markup: initialMarkup, supportedFeatureSet: .latest)
        paperVC.delegate = self
        paperVC.isEditable = true
        bridge.paperVC = paperVC

        addChild(paperVC)
        paperVC.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(paperVC.view)
        NSLayoutConstraint.activate([
            paperVC.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            paperVC.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            paperVC.view.topAnchor.constraint(equalTo: view.topAnchor),
            paperVC.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        toolbarVC = MarkupToolbarViewController(supportedFeatureSet: .latest)
        toolbarVC.delegate = paperVC
        addChild(toolbarVC)
        toolbarVC.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(toolbarVC.view)
        NSLayoutConstraint.activate([
            toolbarVC.view.topAnchor.constraint(equalTo: view.topAnchor, constant: 12),
            toolbarVC.view.centerXAnchor.constraint(equalTo: view.centerXAnchor)
        ])
    }

    public func setEditable(_ editable: Bool) {
        paperVC?.isEditable = editable
    }

    public func paperMarkupViewControllerDidChangeMarkup(_ paperMarkupViewController: PaperMarkupViewController) {
        bridge.hasUnsavedChanges = true
    }

    public func paperMarkupViewControllerDidChangeSelection(_ paperMarkupViewController: PaperMarkupViewController) {}

    public func paperMarkupViewControllerDidBeginDrawing(_ paperMarkupViewController: PaperMarkupViewController) {}

    public func paperMarkupViewControllerDidChangeContentVisibleFrame(_ paperMarkupViewController: PaperMarkupViewController) {}
}

public struct PaperKitCanvasView: NSViewControllerRepresentable {
    public let bridge: PaperKitCanvasBridge
    public var isEditable: Bool

    public init(bridge: PaperKitCanvasBridge, isEditable: Bool = true) {
        self.bridge = bridge
        self.isEditable = isEditable
    }

    public func makeNSViewController(context: Context) -> PaperKitHostViewController {
        PaperKitHostViewController(bridge: bridge)
    }

    public func updateNSViewController(_ nsViewController: PaperKitHostViewController, context: Context) {
        nsViewController.setEditable(isEditable)
    }
}

#elseif os(iOS)
import UIKit

@MainActor
@Observable
public final class PaperKitCanvasBridge {
    public var hasUnsavedChanges: Bool = false
    public var lastSavedDate: Date?
    public var fileURL: URL

    #if canImport(PaperKit)
    private var _paperVCBox: AnyObject?
    @available(iOS 26.0, *)
    public var paperVC: PaperMarkupViewController? {
        get { _paperVCBox as? PaperMarkupViewController }
        set { _paperVCBox = newValue }
    }
    #endif

    public weak var fallbackCanvasView: PKCanvasView?
    public var pendingImages: [UIImage] = []

    public var fallbackDrawingURL: URL {
        fileURL.deletingPathExtension().appendingPathExtension("pkdrawing")
    }

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    public func saveMarkup() async throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        #if canImport(PaperKit)
        if #available(iOS 26.0, *), let markup = paperVC?.markup {
            let data = try await markup.dataRepresentation()
            try data.write(to: fileURL, options: .atomic)
            hasUnsavedChanges = false
            lastSavedDate = Date()
            return
        }
        #endif
        if let canvas = fallbackCanvasView {
            let data = canvas.drawing.dataRepresentation()
            try data.write(to: fallbackDrawingURL, options: .atomic)
            hasUnsavedChanges = false
            lastSavedDate = Date()
        }
    }

    public func extractIndexableContent() async -> String? {
        #if canImport(PaperKit)
        if #available(iOS 26.0, *) {
            return await paperVC?.markup?.indexableContent
        }
        #endif
        return nil
    }

    public func insertImage(_ image: UIImage) {
        #if canImport(PaperKit)
        if #available(iOS 26.0, *), let vc = paperVC, var markup = vc.markup, let cgImage = image.cgImage {
            let frame = CGRect(x: 40, y: 40, width: min(300, image.size.width), height: min(240, image.size.height))
            markup.insertNewImage(cgImage, frame: frame)
            vc.markup = markup
            hasUnsavedChanges = true
            return
        }
        #endif
        pendingImages.append(image)
    }

    public func renderSnapshotCGImage(size: CGSize = CGSize(width: 1200, height: 1600)) async -> CGImage? {
        #if canImport(PaperKit)
        if #available(iOS 26.0, *), let markup = paperVC?.markup {
            let renderRect = CGRect(origin: .zero, size: size)
            let colorSpace = CGColorSpaceCreateDeviceRGB()
            guard let ctx = CGContext(
                data: nil,
                width: Int(size.width),
                height: Int(size.height),
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return nil }
            ctx.setFillColor(UIColor.white.cgColor)
            ctx.fill(renderRect)
            await markup.draw(in: ctx, frame: renderRect, options: RenderingOptions())
            return ctx.makeImage()
        }
        #endif
        if let canvas = fallbackCanvasView {
            let bounds = canvas.bounds.isEmpty ? CGRect(origin: .zero, size: CGSize(width: 800, height: 1100)) : canvas.bounds
            let img = canvas.drawing.image(from: bounds, scale: 2.0)
            return img.cgImage
        }
        return nil
    }

    public func renderPNGData() async -> Data? {
        guard let cgImage = await renderSnapshotCGImage() else { return nil }
        return UIImage(cgImage: cgImage).pngData()
    }
}

#if canImport(PaperKit)
@available(iOS 26.0, *)
public final class IOSPaperKitHostViewController: UIViewController, PaperMarkupViewController.Delegate {
    public let bridge: PaperKitCanvasBridge
    private var paperVC: PaperMarkupViewController!

    public init(bridge: PaperKitCanvasBridge) {
        self.bridge = bridge
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override public func viewDidLoad() {
        super.viewDidLoad()
        let initialMarkup: PaperMarkup
        if let data = try? Data(contentsOf: bridge.fileURL),
           let loaded = try? PaperMarkup(dataRepresentation: data) {
            initialMarkup = loaded
        } else {
            initialMarkup = PaperMarkup(bounds: CGRect(x: 0, y: 0, width: 1200, height: 1600))
        }

        paperVC = PaperMarkupViewController(markup: initialMarkup, supportedFeatureSet: .latest)
        paperVC.delegate = self
        paperVC.isEditable = true
        bridge.paperVC = paperVC

        addChild(paperVC)
        paperVC.view.frame = view.bounds
        paperVC.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(paperVC.view)
        paperVC.didMove(toParent: self)
    }

    public func setEditable(_ editable: Bool) {
        paperVC?.isEditable = editable
    }

    public func paperMarkupViewControllerDidChangeMarkup(_ paperMarkupViewController: PaperMarkupViewController) {
        bridge.hasUnsavedChanges = true
    }

    public func paperMarkupViewControllerDidChangeSelection(_ paperMarkupViewController: PaperMarkupViewController) {}

    public func paperMarkupViewControllerDidBeginDrawing(_ paperMarkupViewController: PaperMarkupViewController) {}

    public func paperMarkupViewControllerDidChangeContentVisibleFrame(_ paperMarkupViewController: PaperMarkupViewController) {}
}

@available(iOS 26.0, *)
private struct IOSPaperKitRepresentable: UIViewControllerRepresentable {
    let bridge: PaperKitCanvasBridge
    let isEditable: Bool

    func makeUIViewController(context: Context) -> IOSPaperKitHostViewController {
        IOSPaperKitHostViewController(bridge: bridge)
    }

    func updateUIViewController(_ uiViewController: IOSPaperKitHostViewController, context: Context) {
        uiViewController.setEditable(isEditable)
    }
}
#endif

private struct PencilKitFallbackCanvasView: UIViewRepresentable {
    let bridge: PaperKitCanvasBridge
    let isEditable: Bool

    func makeCoordinator() -> Coordinator { Coordinator(bridge: bridge) }

    func makeUIView(context: Context) -> PKCanvasView {
        let canvas = PKCanvasView()
        canvas.drawingPolicy = .anyInput
        canvas.backgroundColor = .systemBackground
        canvas.delegate = context.coordinator
        if let data = try? Data(contentsOf: bridge.fallbackDrawingURL),
           let drawing = try? PKDrawing(data: data) {
            canvas.drawing = drawing
        }
        bridge.fallbackCanvasView = canvas
        DispatchQueue.main.async {
            let picker = context.coordinator.toolPicker
            picker.setVisible(isEditable, forFirstResponder: canvas)
            picker.addObserver(canvas)
            if isEditable { canvas.becomeFirstResponder() }
        }
        return canvas
    }

    func updateUIView(_ uiView: PKCanvasView, context: Context) {
        uiView.isUserInteractionEnabled = isEditable
    }

    final class Coordinator: NSObject, PKCanvasViewDelegate {
        let bridge: PaperKitCanvasBridge
        let toolPicker = PKToolPicker()
        init(bridge: PaperKitCanvasBridge) { self.bridge = bridge }
        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            bridge.hasUnsavedChanges = true
        }
    }
}

public struct PaperKitCanvasView: View {
    public let bridge: PaperKitCanvasBridge
    public var isEditable: Bool

    public init(bridge: PaperKitCanvasBridge, isEditable: Bool = true) {
        self.bridge = bridge
        self.isEditable = isEditable
    }

    public var body: some View {
        #if canImport(PaperKit)
        if #available(iOS 26.0, *) {
            IOSPaperKitRepresentable(bridge: bridge, isEditable: isEditable)
        } else {
            PencilKitFallbackCanvasView(bridge: bridge, isEditable: isEditable)
        }
        #else
        PencilKitFallbackCanvasView(bridge: bridge, isEditable: isEditable)
        #endif
    }
}
#endif
