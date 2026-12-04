import AppKit
import PickerCore
import UniformTypeIdentifiers

private let ink = tone(0x202325)
private let muted = tone(0x5D6266)
private let chrome = tone(0xF5F6F5)
private let line = tone(0xDDE1DE)
private let canvas = tone(0x1E2224)
private let accent = tone(0x185B4D)

private func tone(_ rgb: Int) -> NSColor {
    NSColor(srgbRed: CGFloat((rgb >> 16) & 255) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
            blue: CGFloat(rgb & 255) / 255, alpha: 1)
}

private func label(_ text: String = "", size: CGFloat = 13, weight: NSFont.Weight = .regular,
                   color: NSColor = ink, mono: Bool = false) -> NSTextField {
    let field = NSTextField(labelWithString: text)
    field.font = mono ? .monospacedSystemFont(ofSize: size, weight: weight)
                      : .systemFont(ofSize: size, weight: weight)
    field.textColor = color
    field.lineBreakMode = .byTruncatingTail
    return field
}

private func background(_ view: NSView, _ color: NSColor) {
    view.wantsLayer = true
    view.layer?.backgroundColor = color.cgColor
}

private func stack(_ items: [NSView], direction: NSUserInterfaceLayoutOrientation = .horizontal,
                   spacing: CGFloat = 8) -> NSStackView {
    let view = NSStackView(views: items)
    view.translatesAutoresizingMaskIntoConstraints = false
    view.orientation = direction
    view.alignment = direction == .horizontal ? .centerY : .leading
    view.spacing = spacing
    return view
}

private func button(_ symbol: String, _ name: String, title: String? = nil,
                    target: AnyObject? = nil, action: Selector? = nil) -> NSButton {
    let button = NSButton(title: title ?? "", target: target, action: action)
    button.translatesAutoresizingMaskIntoConstraints = false
    button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: name)
    button.imagePosition = title == nil ? .imageOnly : .imageLeading
    button.bezelStyle = .rounded
    button.toolTip = name
    button.setAccessibilityLabel(name)
    if title == nil { button.widthAnchor.constraint(equalToConstant: 30).isActive = true }
    return button
}

private func spacer() -> NSView {
    let view = NSView()
    view.setContentHuggingPriority(.init(1), for: .horizontal)
    return view
}

private func rule() -> NSView {
    let view = NSView()
    view.translatesAutoresizingMaskIntoConstraints = false
    background(view, line)
    view.heightAnchor.constraint(equalToConstant: 1).isActive = true
    return view
}

private func checkerboard(_ rect: CGRect, in context: CGContext, clipping dirty: CGRect, size: CGFloat) {
    let visible = rect.intersection(dirty)
    guard !visible.isEmpty, !visible.isNull else { return }
    context.saveGState()
    context.clip(to: visible)
    context.setFillColor(tone(0x454B4C).cgColor)
    context.fill(visible)
    context.setFillColor(tone(0x353B3C).cgColor)
    let rows = Int(floor((visible.minY - rect.minY) / size))..<Int(ceil((visible.maxY - rect.minY) / size))
    let columns = Int(floor((visible.minX - rect.minX) / size))..<Int(ceil((visible.maxX - rect.minX) / size))
    for row in rows {
        for column in columns where (row + column).isMultiple(of: 2) {
            context.fill(CGRect(x: rect.minX + CGFloat(column) * size, y: rect.minY + CGFloat(row) * size,
                                width: size, height: size))
        }
    }
    context.restoreGState()
}

private final class SwatchView: NSView {
    var pixel: Pixel? { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let outline = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 7, yRadius: 7)
        context.saveGState()
        outline.addClip()
        if let pixel {
            if pixel.alpha < 255 { checkerboard(bounds, in: context, clipping: dirtyRect, size: 9) }
            context.setFillColor(NSColor(srgbRed: CGFloat(pixel.red) / 255, green: CGFloat(pixel.green) / 255,
                                         blue: CGFloat(pixel.blue) / 255, alpha: CGFloat(pixel.alpha) / 255).cgColor)
        } else {
            context.setFillColor(tone(0xE9ECE9).cgColor)
        }
        context.fill(bounds)
        context.restoreGState()
        line.setStroke()
        outline.stroke()
    }
}

private class DropTargetView: NSView {
    var onDrop: ((URL) -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) { nil }

    private func file(from sender: NSDraggingInfo) -> URL? {
        (sender.draggingPasteboard.readObjects(forClasses: [NSURL.self],
                                               options: [.urlReadingFileURLsOnly: true])?.first as? URL)
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        file(from: sender) == nil ? [] : .copy
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let url = file(from: sender), let onDrop else { return false }
        onDrop(url)
        return true
    }
}

private final class CanvasView: DropTargetView {
    var picture: NSImage? { didSet { needsDisplay = true } }
    var placement: ImagePlacement? { didSet { if oldValue != placement { needsDisplay = true } } }
    var picked: PixelPoint? { didSet { needsDisplay = true } }
    var onPick: ((PixelPoint) -> Void)?
    var onStep: ((Int, Int) -> Void)?

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    init() {
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel("图片画布")
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        canvas.setFill()
        dirtyRect.fill()
        guard let picture, let placement, let context = NSGraphicsContext.current?.cgContext else { return }
        let rect = placement.rect
        checkerboard(rect, in: context, clipping: dirtyRect, size: 11)
        picture.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true,
                     hints: [.interpolation: NSImageInterpolation.none])
        context.setStrokeColor(tone(0x505858).cgColor)
        context.stroke(rect.insetBy(dx: -0.5, dy: -0.5))
        guard let picked else { return }
        let cell = placement.rect(for: picked)
        let side = max(cell.width + 2, 13)
        let marker = CGRect(x: cell.midX - side / 2, y: cell.midY - side / 2, width: side, height: side)
        context.setStrokeColor(NSColor.black.cgColor)
        context.setLineWidth(3)
        context.stroke(marker)
        context.setStrokeColor(NSColor.white.cgColor)
        context.setLineWidth(1)
        context.stroke(marker)
    }

    override func mouseDown(with event: NSEvent) {
        guard let point = placement?.pixel(at: convert(event.locationInWindow, from: nil)) else { return }
        window?.makeFirstResponder(self)
        onPick?(point)
    }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 123: onStep?(-1, 0)
        case 124: onStep?(1, 0)
        case 125: onStep?(0, 1)
        case 126: onStep?(0, -1)
        default: super.keyDown(with: event)
        }
    }

}

final class Workbench: NSViewController {
    private var emptyState: NSView?
    private let scroll = NSScrollView()
    private let preview = CanvasView()
    private let swatch = SwatchView()
    private let fileName = label("未打开图片", size: 13, weight: .medium, color: muted)
    private let fileInfo = label("", size: 11, color: muted, mono: true)
    private let status = label("", size: 12, weight: .medium, color: accent)
    private let zoomValue = label("—", size: 11, color: muted, mono: true)
    private let source = label("未选中", size: 12, weight: .semibold, color: muted)
    private let hex = label("—", size: 28, weight: .semibold, mono: true)
    private let rgb = label("—", size: 13, mono: true)
    private let alpha = label("—", size: 13, mono: true)
    private let coordinates = label("—", size: 13, mono: true)
    private let srgb = label("—", size: 13, mono: true)
    private let srgbCaption = label("转换后 sRGB", size: 11, weight: .medium, color: muted)
    private let readQueue = DispatchQueue(label: "image-pixel-picker.decode", qos: .userInitiated)
    private var generation = 0
    private var image: PixelImage?
    private var selection: PixelSample?
    private var requestedZoom: CGFloat?
    private var statusGeneration = 0
    private lazy var copyButton = button("doc.on.doc", "复制 HEX", target: self, action: #selector(copyHex))
    private lazy var copySRGBButton = button("doc.on.doc", "复制 sRGB HEX", target: self, action: #selector(copySRGB))
    private lazy var zoomInButton = button("plus", "放大", target: self, action: #selector(zoomIn))
    private lazy var zoomOutButton = button("minus", "缩小", target: self, action: #selector(zoomOut))
    private lazy var fitButton = button("arrow.up.left.and.arrow.down.right", "适应窗口", target: self,
                                       action: #selector(fitImage))
    private lazy var actualButton = button("1.magnifyingglass", "实际像素大小", target: self,
                                          action: #selector(actualSize))

    override func loadView() {
        view = NSView()
        background(view, chrome)

        let open = button("folder", "打开图片", title: "打开图片", target: self, action: #selector(openImage))
        open.setContentHuggingPriority(.required, for: .horizontal)
        zoomValue.alignment = .center
        zoomValue.widthAnchor.constraint(equalToConstant: 55).isActive = true
        fileName.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let toolbar = stack([open, fileName, spacer(), fitButton, actualButton, zoomOutButton, zoomValue, zoomInButton],
                            spacing: 8)
        toolbar.setCustomSpacing(15, after: open)

        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.documentView = preview
        scroll.hasHorizontalScroller = true
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.backgroundColor = canvas
        scroll.contentView.backgroundColor = canvas
        scroll.scrollerKnobStyle = .light
        let stage = DropTargetView(frame: .zero)
        stage.translatesAutoresizingMaskIntoConstraints = false
        stage.addSubview(scroll)
        edgePin(scroll, to: stage)
        setupEmptyState(on: stage)

        let divider = NSView()
        divider.translatesAutoresizingMaskIntoConstraints = false
        background(divider, line)
        divider.widthAnchor.constraint(equalToConstant: 1).isActive = true
        let body = stack([stage, divider, inspector()], spacing: 0)
        body.alignment = .height

        let topRule = rule()
        let bottomRule = rule()
        let footer = stack([fileInfo, spacer(), status])
        for child in [toolbar, topRule, body, bottomRule, footer] { view.addSubview(child) }
        NSLayoutConstraint.activate([
            toolbar.topAnchor.constraint(equalTo: view.topAnchor),
            toolbar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            toolbar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            toolbar.heightAnchor.constraint(equalToConstant: 52),
            topRule.topAnchor.constraint(equalTo: toolbar.bottomAnchor),
            topRule.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            topRule.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            body.topAnchor.constraint(equalTo: topRule.bottomAnchor),
            body.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            body.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bottomRule.topAnchor.constraint(equalTo: body.bottomAnchor),
            bottomRule.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bottomRule.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            footer.topAnchor.constraint(equalTo: bottomRule.bottomAnchor),
            footer.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            footer.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            footer.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            footer.heightAnchor.constraint(equalToConstant: 31)
        ])
        preview.onPick = { [weak self] in self?.pick($0) }
        preview.onStep = { [weak self] in self?.step(x: $0, y: $1) }
        let importFile: (URL) -> Void = { [weak self] in self?.load($0) }
        preview.onDrop = importFile
        stage.onDrop = importFile
        setZoomControls()
        displaySelection()
    }

    override func viewDidLayout() {
        super.viewDidLayout()
        reflow()
    }

    private func edgePin(_ child: NSView, to parent: NSView) {
        NSLayoutConstraint.activate([
            child.topAnchor.constraint(equalTo: parent.topAnchor),
            child.bottomAnchor.constraint(equalTo: parent.bottomAnchor),
            child.leadingAnchor.constraint(equalTo: parent.leadingAnchor),
            child.trailingAnchor.constraint(equalTo: parent.trailingAnchor)
        ])
    }

    private func setupEmptyState(on stage: NSView) {
        let icon = NSImageView(image: NSImage(systemSymbolName: "photo", accessibilityDescription: nil)!)
        icon.symbolConfiguration = .init(pointSize: 36, weight: .light)
        icon.contentTintColor = tone(0xA0B1AB)
        let title = label("未打开图片", size: 19, weight: .semibold, color: tone(0xEDF0EF))
        let open = button("folder", "打开图片文件", title: "打开图片…", target: self, action: #selector(openImage))
        open.appearance = NSAppearance(named: .darkAqua)
        let items = stack([icon, title, open], direction: .vertical, spacing: 12)
        items.alignment = .centerX
        items.setCustomSpacing(17, after: title)
        stage.addSubview(items)
        NSLayoutConstraint.activate([
            items.centerXAnchor.constraint(equalTo: stage.centerXAnchor),
            items.centerYAnchor.constraint(equalTo: stage.centerYAnchor),
            items.widthAnchor.constraint(equalToConstant: 175)
        ])
        emptyState = items
    }

    private func inspector() -> NSView {
        let panel = NSView()
        panel.translatesAutoresizingMaskIntoConstraints = false
        background(panel, chrome)
        panel.widthAnchor.constraint(equalToConstant: 248).isActive = true
        swatch.translatesAutoresizingMaskIntoConstraints = false
        swatch.heightAnchor.constraint(equalToConstant: 112).isActive = true
        let heading = label("像素取色", size: 18, weight: .semibold)
        let hexRow = stack([hex, spacer(), copyButton])
        let sRGBRow = stack([srgb, spacer(), copySRGBButton])
        let rows = [
            metadata("RGB", rgb), metadata("Alpha", alpha), metadata("坐标 X, Y", coordinates)
        ]
        let firstRule = rule()
        let secondRule = rule()
        let inspector = stack([heading, swatch, source, hexRow, firstRule] + rows
                              + [secondRule, srgbCaption, sRGBRow], direction: .vertical, spacing: 10)
        inspector.setCustomSpacing(15, after: heading)
        inspector.setCustomSpacing(14, after: swatch)
        inspector.setCustomSpacing(3, after: source)
        inspector.setCustomSpacing(13, after: hexRow)
        inspector.setCustomSpacing(4, after: srgbCaption)
        panel.addSubview(inspector)
        NSLayoutConstraint.activate([
            inspector.topAnchor.constraint(equalTo: panel.topAnchor, constant: 19),
            inspector.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 17),
            inspector.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -17)
        ])
        for item in [swatch, hexRow, sRGBRow, firstRule, secondRule] + rows {
            item.widthAnchor.constraint(equalTo: inspector.widthAnchor).isActive = true
        }
        return panel
    }

    private func metadata(_ name: String, _ value: NSTextField) -> NSStackView {
        stack([label(name, size: 12, color: muted), spacer(), value])
    }

    @objc func openImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        guard let window = view.window else { return }
        panel.beginSheetModal(for: window) { [weak self] response in
            if response == .OK, let url = panel.url { self?.load(url) }
        }
    }

    func load(_ url: URL) {
        _ = view
        generation += 1
        let request = generation
        showStatus("正在打开…")
        readQueue.async { [weak self] in
            let result = Result { try PixelImage(url: url) }
            DispatchQueue.main.async { [weak self] in
                guard let self, request == self.generation else { return }
                switch result {
                case .success(let image): self.show(image, named: url.lastPathComponent)
                case .failure(let error):
                    let text = (error as? PixelImageError) == .tooLarge
                        ? "图片超过 4800 万像素" : "无法打开这张图片"
                    self.showStatus(text, error: true)
                    let alert = NSAlert()
                    alert.messageText = text
                    alert.informativeText = url.lastPathComponent
                    if let window = self.view.window { alert.beginSheetModal(for: window) }
                    else { alert.runModal() }
                }
            }
        }
    }

    private func show(_ image: PixelImage, named name: String) {
        self.image = image
        selection = nil
        preview.picked = nil
        preview.picture = NSImage(cgImage: image.image, size: image.size)
        emptyState?.isHidden = true
        fileName.stringValue = name
        fileName.toolTip = name
        let frames = image.frameCount > 1 ? "   ·   第 1 帧 / \(image.frameCount)" : ""
        fileInfo.stringValue = "\(image.format)   ·   \(image.width) × \(image.height) px\(frames)"
        requestedZoom = nil
        reflow(center: CGPoint(x: 0.5, y: 0.5))
        displaySelection()
        showStatus("")
        view.window?.makeFirstResponder(preview)
    }

    private func pick(_ point: PixelPoint) {
        guard let sample = image?.sample(at: point) else { return }
        selection = sample
        preview.picked = point
        displaySelection()
        showStatus("")
    }

    private func step(x: Int, y: Int) {
        guard let point = selection?.point, let image else { return }
        let next = PixelPoint(x: min(max(0, point.x + x), image.width - 1),
                              y: min(max(0, point.y + y), image.height - 1))
        pick(next)
        if let rect = preview.placement?.rect(for: next) {
            preview.scrollToVisible(rect.insetBy(dx: -8, dy: -8))
        }
    }

    private func displaySelection() {
        swatch.pixel = selection?.sRGB
        guard let sample = selection else {
            source.stringValue = "未选中"
            source.textColor = muted
            for field in [hex, rgb, alpha, coordinates, srgb] { field.stringValue = "—" }
            copyButton.isEnabled = false
            copySRGBButton.isEnabled = false
            return
        }
        let value = sample.preferred
        source.stringValue = sample.original == nil ? "转换后 sRGB" : "原图像素"
        source.textColor = accent
        hex.stringValue = value.hex
        rgb.stringValue = value.rgb
        alpha.stringValue = "\(value.alpha) / 255"
        coordinates.stringValue = "\(sample.point.x), \(sample.point.y)"
        srgb.stringValue = sample.original == nil ? "—" : sample.sRGB.hex
        srgbCaption.textColor = sample.original == nil ? muted.withAlphaComponent(0.68) : muted
        copyButton.isEnabled = true
        copySRGBButton.isEnabled = sample.original != nil
    }

    private func showStatus(_ text: String, error: Bool = false, transient: Bool = false) {
        statusGeneration += 1
        let token = statusGeneration
        status.textColor = error ? tone(0x9B3929) : accent
        status.stringValue = text
        if transient {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.7) { [weak self] in
                guard let self, token == self.statusGeneration else { return }
                self.status.stringValue = ""
            }
        }
    }

    private func copy(_ value: String) {
        NSPasteboard.general.clearContents()
        if NSPasteboard.general.setString(value, forType: .string) {
            showStatus("已复制 \(value)", transient: true)
        }
    }

    @objc func copyHex() {
        if let value = selection?.preferred { copy(value.hex) }
    }

    @objc private func copySRGB() {
        if let sample = selection, sample.original != nil { copy(sample.sRGB.hex) }
    }

    @objc func fitImage() { setZoom(nil) }
    @objc func actualSize() { setZoom(1) }
    @objc func zoomIn() { shiftZoom(direction: 1) }
    @objc func zoomOut() { shiftZoom(direction: -1) }

    private let zoomStops: [CGFloat] = [0.0625, 0.125, 0.25, 0.5, 0.75, 1, 1.5, 2, 3, 4, 6, 8, 12, 16, 24, 32, 48, 64]

    private func shiftZoom(direction: Int) {
        guard let scale = preview.placement?.scale else { return }
        let next = direction > 0 ? zoomStops.first { $0 > scale + 0.001 }
                                 : zoomStops.last { $0 < scale - 0.001 }
        if let next { setZoom(next) }
    }

    private func setZoom(_ zoom: CGFloat?) {
        guard image != nil else { return }
        let visible = scroll.contentView.bounds
        let center = preview.picked.flatMap { preview.placement?.rect(for: $0) }
        let anchor = center.map { visible.contains(CGPoint(x: $0.midX, y: $0.midY)) ? $0 : visible } ?? visible
        let old = preview.placement?.rect
        let normalized = old.map {
            CGPoint(x: min(max((anchor.midX - $0.minX) / $0.width, 0), 1),
                    y: min(max((anchor.midY - $0.minY) / $0.height, 0), 1))
        }
        requestedZoom = zoom
        reflow(center: zoom == nil ? CGPoint(x: 0.5, y: 0.5) : normalized)
    }

    private func reflow(center: CGPoint? = nil) {
        let viewport = scroll.contentView.bounds.size
        guard viewport.width > 0, viewport.height > 0 else { return }
        guard let image else {
            if preview.frame.size != viewport { preview.setFrameSize(viewport) }
            return
        }
        let placement = ImagePlacement(image: image.size, viewport: viewport, margin: 26, zoom: requestedZoom)
        if preview.frame.size != placement.documentSize { preview.setFrameSize(placement.documentSize) }
        preview.placement = placement
        if let center {
            let rect = placement.rect
            let target = CGPoint(x: rect.minX + center.x * rect.width - viewport.width / 2,
                                 y: rect.minY + center.y * rect.height - viewport.height / 2)
            scroll.contentView.scroll(to: scroll.contentView.constrainBoundsRect(
                CGRect(origin: target, size: viewport)).origin)
            scroll.reflectScrolledClipView(scroll.contentView)
        }
        setZoomControls()
    }

    private func setZoomControls() {
        let scale = preview.placement?.scale
        zoomValue.stringValue = scale.map { String(format: "%.0f%%", $0 * 100) } ?? "—"
        fitButton.isEnabled = scale != nil
        actualButton.isEnabled = scale != nil
        zoomOutButton.isEnabled = scale.map { $0 > zoomStops[0] + 0.001 } ?? false
        zoomInButton.isEnabled = scale.map { $0 < zoomStops[zoomStops.count - 1] - 0.001 } ?? false
    }
}
