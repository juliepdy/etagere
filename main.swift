// Étagère — un clone gratuit de Dropover.
// Secoue la souris pendant que tu glisses un fichier : une étagère apparaît.
// Dépose-y des fichiers, puis fais-les glisser ailleurs quand tu veux.

import Cocoa
import Carbon.HIToolbox
import ServiceManagement
import QuickLookThumbnailing

// MARK: - Fichiers temporaires (images / textes déposés)

enum TempStore {
    static let root: URL = {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("Etagere", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()
    static func newDir() -> URL {
        let u = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }
}

func aspectFit(_ size: NSSize, in rect: NSRect) -> NSRect {
    guard size.width > 0, size.height > 0 else { return rect }
    let s = min(rect.width / size.width, rect.height / size.height)
    let w = size.width * s, h = size.height * s
    return NSRect(x: rect.midX - w / 2, y: rect.midY - h / 2, width: w, height: h)
}

// MARK: - La pile d'icônes (source de glisser-déposer)

final class StackView: NSView, NSDraggingSource {
    var items: [URL] = [] {
        didSet { items.forEach(requestThumbnail); needsDisplay = true }
    }
    var onDraggedOut: (() -> Void)?
    private var thumbs: [URL: NSImage] = [:]
    private var pending: Set<URL> = []
    private var downEvent: NSEvent?

    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func image(for url: URL) -> NSImage {
        thumbs[url] ?? NSWorkspace.shared.icon(forFile: url.path)
    }

    private func requestThumbnail(_ url: URL) {
        guard thumbs[url] == nil, !pending.contains(url) else { return }
        pending.insert(url)
        let req = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 256, height: 256),
                                               scale: 2, representationTypes: .thumbnail)
        QLThumbnailGenerator.shared.generateBestRepresentation(for: req) { [weak self] rep, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.pending.remove(url)
                if let rep { self.thumbs[url] = rep.nsImage; self.needsDisplay = true }
            }
        }
    }

    private var iconRect: NSRect {
        let side = min(bounds.width, bounds.height) - 28
        return NSRect(x: bounds.midX - side / 2, y: bounds.midY - side / 2, width: side, height: side)
    }

    override func draw(_ dirtyRect: NSRect) {
        if items.isEmpty {
            let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 12, dy: 12), xRadius: 14, yRadius: 14)
            path.lineWidth = 2
            path.setLineDash([6, 4], count: 2, phase: 0)
            NSColor.secondaryLabelColor.withAlphaComponent(0.5).setStroke()
            path.stroke()
            let cfg = NSImage.SymbolConfiguration(pointSize: 30, weight: .regular)
                .applying(.init(paletteColors: [.secondaryLabelColor]))
            if let img = NSImage(systemSymbolName: "arrow.down.doc", accessibilityDescription: nil)?
                .withSymbolConfiguration(cfg) {
                let s = img.size
                img.draw(in: NSRect(x: bounds.midX - s.width / 2, y: bounds.midY - s.height / 2,
                                    width: s.width, height: s.height))
            }
            return
        }

        // Pile : les 3 derniers éléments, légèrement tournés.
        let shown = Array(items.suffix(3))
        let n = shown.count
        for (i, url) in shown.enumerated() {
            let depth = CGFloat(n - 1 - i)
            NSGraphicsContext.saveGraphicsState()
            let t = NSAffineTransform()
            t.translateX(by: bounds.midX, yBy: bounds.midY)
            t.rotate(byDegrees: depth * 7 * (i % 2 == 0 ? 1 : -1))
            t.translateX(by: -bounds.midX, yBy: -bounds.midY)
            t.concat()
            let img = image(for: url)
            let r = aspectFit(img.size, in: iconRect)
            if thumbs[url] != nil {
                let shadow = NSShadow()
                shadow.shadowBlurRadius = 4
                shadow.shadowOffset = NSSize(width: 0, height: -1)
                shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
                shadow.set()
            }
            img.draw(in: r)
            NSGraphicsContext.restoreGraphicsState()
        }

        // Pastille avec le nombre d'éléments.
        if items.count > 1 {
            let text = "\(items.count)" as NSString
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 12, weight: .bold),
                .foregroundColor: NSColor.white,
            ]
            let ts = text.size(withAttributes: attrs)
            let w = max(22, ts.width + 12)
            let badge = NSRect(x: bounds.maxX - w - 6, y: bounds.maxY - 28, width: w, height: 22)
            NSColor.controlAccentColor.setFill()
            NSBezierPath(roundedRect: badge, xRadius: 11, yRadius: 11).fill()
            text.draw(at: NSPoint(x: badge.midX - ts.width / 2, y: badge.midY - ts.height / 2), withAttributes: attrs)
        }
    }

    // Double-clic : afficher dans le Finder.
    override func mouseDown(with event: NSEvent) {
        // Case vide : on déplace la fenêtre. Sinon on prépare le glisser des fichiers.
        if items.isEmpty { window?.performDrag(with: event); return }
        downEvent = event
        if event.clickCount == 2, !items.isEmpty {
            NSWorkspace.shared.activateFileViewerSelecting(items)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard !items.isEmpty, let down = downEvent else { return }
        let a = down.locationInWindow, b = event.locationInWindow
        guard hypot(b.x - a.x, b.y - a.y) > 3 else { return }
        downEvent = nil
        let base = iconRect
        let dragItems: [NSDraggingItem] = items.enumerated().map { i, url in
            let item = NSDraggingItem(pasteboardWriter: url as NSURL)
            let img = image(for: url)
            let off = CGFloat(min(i, 6)) * 3
            item.setDraggingFrame(aspectFit(img.size, in: base.offsetBy(dx: off, dy: -off)), contents: img)
            return item
        }
        let session = beginDraggingSession(with: dragItems, event: event, source: self)
        session.animatesToStartingPositionsOnCancelOrFail = true
        session.draggingFormation = .stack
    }

    func draggingSession(_ session: NSDraggingSession,
                         sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? [.copy, .move, .link, .generic] : [.copy, .generic]
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        if operation != [] { onDraggedOut?() }
    }
}

// MARK: - Le fond, qui laisse déplacer la fenêtre

final class Background: NSVisualEffectView {
    override var mouseDownCanMoveWindow: Bool { false }
    override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
}

// MARK: - Une étagère (cible de dépôt)

final class ShelfView: NSView {
    let stack = StackView()
    let label = NSTextField(labelWithString: "")
    let closeButton = NSButton()
    var onClose: (() -> Void)?
    private let promiseQueue: OperationQueue = {
        let q = OperationQueue(); q.qualityOfService = .userInitiated; return q
    }()

    override var mouseDownCanMoveWindow: Bool { false }
    override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 18
        layer?.masksToBounds = true
        layer?.borderColor = NSColor.controlAccentColor.cgColor

        let bg = Background(frame: bounds)
        bg.autoresizingMask = [.width, .height]
        bg.material = .hudWindow
        bg.blendingMode = .behindWindow
        bg.state = .active
        addSubview(bg)

        stack.frame = NSRect(x: 10, y: 34, width: bounds.width - 20, height: bounds.height - 64)
        stack.onDraggedOut = { [weak self] in self?.draggedOut() }
        addSubview(stack)

        label.frame = NSRect(x: 10, y: 10, width: bounds.width - 20, height: 18)
        label.alignment = .center
        label.font = .systemFont(ofSize: 12, weight: .medium)
        label.textColor = .secondaryLabelColor
        label.lineBreakMode = .byTruncatingMiddle
        addSubview(label)

        let cfg = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)
        closeButton.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "Fermer")?
            .withSymbolConfiguration(cfg)
        closeButton.isBordered = false
        closeButton.contentTintColor = .tertiaryLabelColor
        closeButton.frame = NSRect(x: 8, y: bounds.height - 28, width: 22, height: 22)
        closeButton.target = self
        closeButton.action = #selector(closeTapped)
        closeButton.toolTip = "Fermer l'étagère"
        addSubview(closeButton)

        var types: [NSPasteboard.PasteboardType] = [.fileURL, .tiff, .png, .string]
        types += NSFilePromiseReceiver.readableDraggedTypes.map { NSPasteboard.PasteboardType($0) }
        registerForDraggedTypes(types)
        refresh()
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc private func closeTapped() { onClose?() }

    func add(_ urls: [URL]) {
        var items = stack.items
        for u in urls where !items.contains(u) { items.append(u) }
        stack.items = items
        refresh()
    }

    private func refresh() {
        switch stack.items.count {
        case 0: label.stringValue = "Dépose ici"
        case 1: label.stringValue = stack.items[0].lastPathComponent
        default: label.stringValue = "\(stack.items.count) éléments"
        }
        label.toolTip = stack.items.map(\.lastPathComponent).joined(separator: "\n")
    }

    private func draggedOut() {
        stack.items = []
        refresh()
        // Comme Dropover : l'étagère se ferme une fois vidée.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in self?.onClose?() }
    }

    private func setHighlight(_ on: Bool) { layer?.borderWidth = on ? 3 : 0 }

    // Dépôt
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        if (sender.draggingSource as AnyObject?) === stack { return [] }
        setHighlight(true)
        return .copy
    }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        (sender.draggingSource as AnyObject?) === stack ? [] : .copy
    }
    override func draggingExited(_ sender: NSDraggingInfo?) { setHighlight(false) }
    override func draggingEnded(_ sender: NSDraggingInfo) { setHighlight(false) }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        setHighlight(false)
        let pb = sender.draggingPasteboard

        if let urls = pb.readObjects(forClasses: [NSURL.self],
                                     options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty {
            add(urls); return true
        }
        if let promises = pb.readObjects(forClasses: [NSFilePromiseReceiver.self]) as? [NSFilePromiseReceiver],
           !promises.isEmpty {
            let dir = TempStore.newDir()
            for p in promises {
                p.receivePromisedFiles(atDestination: dir, options: [:], operationQueue: promiseQueue) { url, err in
                    if err == nil { DispatchQueue.main.async { self.add([url]) } }
                }
            }
            return true
        }
        if pb.availableType(from: [.tiff, .png]) != nil, let img = NSImage(pasteboard: pb),
           let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
           let png = rep.representation(using: .png, properties: [:]) {
            let url = TempStore.newDir().appendingPathComponent("Image.png")
            if (try? png.write(to: url)) != nil { add([url]); return true }
        }
        if let text = pb.string(forType: .string), !text.isEmpty {
            let url = TempStore.newDir().appendingPathComponent("Texte.txt")
            if (try? text.write(to: url, atomically: true, encoding: .utf8)) != nil { add([url]); return true }
        }
        return false
    }

    // Clic droit
    override func menu(for event: NSEvent) -> NSMenu? {
        let m = NSMenu()
        if !stack.items.isEmpty {
            m.addItem(withTitle: "Afficher dans le Finder", action: #selector(reveal), keyEquivalent: "").target = self
            m.addItem(withTitle: "Ouvrir", action: #selector(openAll), keyEquivalent: "").target = self
            m.addItem(withTitle: "Copier", action: #selector(copyAll), keyEquivalent: "").target = self
            m.addItem(withTitle: "Retirer le dernier élément", action: #selector(removeLast), keyEquivalent: "").target = self
            m.addItem(withTitle: "Vider l'étagère", action: #selector(clear), keyEquivalent: "").target = self
            m.addItem(.separator())
        }
        m.addItem(withTitle: "Fermer l'étagère", action: #selector(closeTapped), keyEquivalent: "").target = self
        return m
    }
    @objc private func reveal() { NSWorkspace.shared.activateFileViewerSelecting(stack.items) }
    @objc private func openAll() { stack.items.forEach { NSWorkspace.shared.open($0) } }
    @objc private func copyAll() {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.writeObjects(stack.items as [NSURL])
    }
    @objc private func removeLast() { if !stack.items.isEmpty { stack.items.removeLast(); refresh() } }
    @objc private func clear() { stack.items = []; refresh() }
}

// MARK: - La fenêtre flottante

final class ShelfPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

final class Shelf {
    let panel: ShelfPanel
    let view: ShelfView

    init(near point: NSPoint, onClose: @escaping (Shelf) -> Void) {
        let size = NSSize(width: 170, height: 190)
        var frame = NSRect(x: point.x + 40, y: point.y - size.height / 2, width: size.width, height: size.height)
        if let screen = NSScreen.screens.first(where: { NSMouseInRect(point, $0.frame, false) }) ?? NSScreen.main {
            let v = screen.visibleFrame
            if frame.maxX > v.maxX - 8 { frame.origin.x = point.x - 40 - size.width }
            frame.origin.x = min(max(frame.minX, v.minX + 8), v.maxX - size.width - 8)
            frame.origin.y = min(max(frame.minY, v.minY + 8), v.maxY - size.height - 8)
        }
        panel = ShelfPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                           backing: .buffered, defer: false)
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isMovableByWindowBackground = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        view = ShelfView(frame: NSRect(origin: .zero, size: size))
        panel.contentView = view
        view.onClose = { [unowned self] in onClose(self) }
    }

    func show() {
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { $0.duration = 0.15; panel.animator().alphaValue = 1 }
    }

    func close() {
        NSAnimationContext.runAnimationGroup({ $0.duration = 0.12; panel.animator().alphaValue = 0 },
                                             completionHandler: { [panel] in panel.orderOut(nil) })
    }
}

// MARK: - Détection de la secousse pendant un glisser

final class ShakeDetector {
    var onShake: (() -> Void)?
    private var dragChangeCount = 0
    private var anchor: CGFloat = 0, extreme: CGFloat = 0, dir: CGFloat = 0
    private var reversals: [TimeInterval] = []
    private var lastShake: TimeInterval = 0
    private var monitors: [Any] = []

    func start() {
        if let m = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown, handler: { [weak self] _ in
            self?.reset()
        }) { monitors.append(m) }
        if let m = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDragged, handler: { [weak self] _ in
            self?.dragged()
        }) { monitors.append(m) }
    }

    private func reset() {
        dragChangeCount = NSPasteboard(name: .drag).changeCount
        let x = NSEvent.mouseLocation.x
        anchor = x; extreme = x; dir = 0
        reversals.removeAll()
    }

    private func dragged() {
        let now = ProcessInfo.processInfo.systemUptime
        let x = NSEvent.mouseLocation.x
        if dir == 0 {
            if abs(x - anchor) > 12 { dir = x > anchor ? 1 : -1; extreme = x }
            return
        }
        if (dir > 0 && x > extreme) || (dir < 0 && x < extreme) {
            extreme = x
        } else if abs(x - extreme) > 20 {
            if abs(extreme - anchor) > 25 { reversals.append(now) }
            anchor = extreme; extreme = x; dir = -dir
        }
        reversals.removeAll { now - $0 > 0.9 }
        guard reversals.count >= 4, now - lastShake > 1.2 else { return }
        // On ne réagit que si un vrai glisser-déposer est en cours.
        guard NSPasteboard(name: .drag).changeCount != dragChangeCount else { return }
        lastShake = now
        reversals.removeAll()
        onShake?()
    }
}

// MARK: - Application

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var shelves: [Shelf] = []
    private let shake = ShakeDetector()
    private var hotKeyRef: EventHotKeyRef?
    private var shakeItem: NSMenuItem!
    private var loginItem: NSMenuItem!

    private var shakeEnabled: Bool {
        get { UserDefaults.standard.object(forKey: "shakeEnabled") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "shakeEnabled") }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let img = NSImage(systemSymbolName: "tray.and.arrow.down.fill", accessibilityDescription: "Étagère")
        img?.isTemplate = true
        statusItem.button?.image = img

        let menu = NSMenu()
        let newItem = menu.addItem(withTitle: "Nouvelle étagère", action: #selector(newShelfFromMenu), keyEquivalent: "d")
        newItem.keyEquivalentModifierMask = [.option, .shift]
        newItem.target = self
        menu.addItem(withTitle: "Fermer toutes les étagères", action: #selector(closeAll), keyEquivalent: "").target = self
        menu.addItem(.separator())
        shakeItem = menu.addItem(withTitle: "Secouer pour ouvrir une étagère", action: #selector(toggleShake), keyEquivalent: "")
        shakeItem.target = self
        loginItem = menu.addItem(withTitle: "Lancer au démarrage", action: #selector(toggleLogin), keyEquivalent: "")
        loginItem.target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quitter Étagère", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem.menu = menu
        updateMenu()

        shake.onShake = { [weak self] in
            guard let self, self.shakeEnabled else { return }
            self.openShelf()
        }
        shake.start()
        registerHotKey()
    }

    private func updateMenu() {
        shakeItem.state = shakeEnabled ? .on : .off
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    func openShelf() {
        let shelf = Shelf(near: NSEvent.mouseLocation) { [weak self] s in
            s.close()
            self?.shelves.removeAll { $0 === s }
        }
        shelves.append(shelf)
        shelf.show()
    }

    @objc private func newShelfFromMenu() { openShelf() }
    @objc private func closeAll() { shelves.forEach { $0.close() }; shelves.removeAll() }
    @objc private func toggleShake() { shakeEnabled.toggle(); updateMenu() }
    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch {
            let a = NSAlert()
            a.messageText = "Impossible de modifier le lancement au démarrage"
            a.informativeText = error.localizedDescription
            a.runModal()
        }
        updateMenu()
    }

    // Raccourci global ⌥⇧D
    private func registerHotKey() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, userData in
            guard let userData else { return noErr }
            let d = Unmanaged<AppDelegate>.fromOpaque(userData).takeUnretainedValue()
            DispatchQueue.main.async { d.openShelf() }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
        let id = EventHotKeyID(signature: OSType(0x45544752), id: 1)
        RegisterEventHotKey(UInt32(kVK_ANSI_D), UInt32(optionKey | shiftKey), id,
                            GetApplicationEventTarget(), 0, &hotKeyRef)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
