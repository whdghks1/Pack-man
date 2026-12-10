import AppKit
import Carbon

final class GameWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    var onMove: ((Direction) -> Void)?
    var onHide: (() -> Void)?
    var onReset: (() -> Void)?

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown {
            let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
            if event.keyCode == UInt16(kVK_Escape) && modifiers.isEmpty {
                if !event.isARepeat { onHide?() }
                return
            }
            // Physical R key: works even when Option changes the generated character.
            if event.keyCode == UInt16(kVK_ANSI_R) && modifiers == .option {
                if !event.isARepeat { onReset?() }
                return
            }
        }
        if event.type == .keyDown &&
            event.modifierFlags.intersection([.command, .control, .option]).isEmpty {
            let direction: Direction?
            switch event.keyCode {
            case 123: direction = .left
            case 124: direction = .right
            case 125: direction = .down
            case 126: direction = .up
            default:
                switch event.charactersIgnoringModifiers?.lowercased() {
                case "a": direction = .left
                case "d": direction = .right
                case "s": direction = .down
                case "w": direction = .up
                default: direction = nil
                }
            }
            if let direction = direction {
                onMove?(direction)
                return
            }
        }
        super.sendEvent(event)
    }
}

final class MazeView: NSView {
    var game = Game()
    override var isFlipped: Bool { true }

    private func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> NSColor {
        NSColor(srgbRed: r, green: g, blue: b, alpha: 1)
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let side = min(bounds.width, bounds.height - 20) - 6
        let unit = side / CGFloat(Game.size)
        let origin = CGPoint(x: (bounds.width - side) / 2, y: 3)
        func rect(_ cell: Cell, inset: CGFloat = 0) -> NSRect {
            NSRect(x: origin.x + CGFloat(cell.x) * unit,
                   y: origin.y + CGFloat(cell.y) * unit,
                   width: unit, height: unit).insetBy(dx: inset, dy: inset)
        }

        color(0.08, 0.08, 0.09).setFill()
        NSBezierPath(rect: bounds).fill()
        color(0.20, 0.23, 0.27).setFill()
        for wall in Game.walls { NSBezierPath(rect: rect(wall)).fill() }
        color(0.47, 0.47, 0.45).setFill()
        for pellet in game.pellets {
            NSBezierPath(ovalIn: rect(pellet, inset: unit * 0.40)).fill()
        }
        color(0.64, 0.61, 0.52).setFill()
        for pellet in game.power {
            NSBezierPath(ovalIn: rect(pellet, inset: unit * 0.25)).fill()
        }

        let palette = [color(0.68, 0.44, 0.44), color(0.56, 0.48, 0.65),
                       color(0.42, 0.62, 0.62), color(0.67, 0.55, 0.40)]
        for (i, ghost) in game.ghosts.enumerated() {
            if ghost.cooldown > 0 { continue }
            let r = rect(ghost.cell, inset: unit * 0.10)
            let path = NSBezierPath()
            path.move(to: CGPoint(x: r.minX, y: r.maxY))
            path.line(to: CGPoint(x: r.minX, y: r.midY))
            path.curve(to: CGPoint(x: r.maxX, y: r.midY),
                       controlPoint1: CGPoint(x: r.minX, y: r.minY - r.height * 0.15),
                       controlPoint2: CGPoint(x: r.maxX, y: r.minY - r.height * 0.15))
            path.line(to: CGPoint(x: r.maxX, y: r.maxY))
            path.line(to: CGPoint(x: r.minX + r.width * 0.75, y: r.maxY - r.height * 0.22))
            path.line(to: CGPoint(x: r.midX, y: r.maxY))
            path.line(to: CGPoint(x: r.minX + r.width * 0.25, y: r.maxY - r.height * 0.22))
            path.close()
            (game.powerTicks > 0 ? color(0.36, 0.46, 0.65) : palette[i]).setFill()
            path.fill()
            color(0.78, 0.78, 0.76).setFill()
            for fraction in [CGFloat(0.31), CGFloat(0.69)] {
                let eye = NSRect(x: r.minX + r.width * fraction - 0.6,
                                 y: r.minY + r.height * 0.36, width: 1.2, height: 1.5)
                NSBezierPath(ovalIn: eye).fill()
            }
        }

        let p = rect(game.player, inset: unit * 0.08)
        let mouth: CGFloat = game.running && game.tickCount % 2 == 0 ? 0.14 : 0.52
        let heading = CGFloat(game.direction.rawValue) * .pi / 2
        let pac = NSBezierPath()
        pac.move(to: CGPoint(x: p.midX, y: p.midY))
        for i in 0...24 {
            let a = heading + mouth + (2 * .pi - 2 * mouth) * CGFloat(i) / 24
            pac.line(to: CGPoint(x: p.midX + cos(a) * p.width / 2,
                                 y: p.midY + sin(a) * p.height / 2))
        }
        pac.close()
        color(0.78, 0.73, 0.55).setFill()
        pac.fill()

        let state = game.isOver ? "END" : game.running ? "L\(game.level)" : "Ⅱ"
        let footer = "\(game.score) · \(game.lives)♥ · \(state)"
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        (footer as NSString).draw(in: NSRect(x: 2, y: bounds.height - 15,
                                              width: bounds.width - 4, height: 13),
                                  withAttributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 9, weight: .medium),
                                                   .foregroundColor: color(0.57, 0.57, 0.57),
                                                   .paragraphStyle: paragraph])
    }
}

final class Controller: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    private let defaults = UserDefaults.standard
    private var game = Game()
    private var best = 0
    private var bestItem: NSMenuItem!
    private var window: GameWindow!
    private var board: MazeView!
    private var timer: Timer?
    private var statusItem: NSStatusItem!
    private var hotKey: EventHotKeyRef?
    private var eventHandler: EventHandlerRef?
    private var floating = true
    private var opacity: Double = 0.55
    private var opacityItem: NSMenuItem!
    private var opacityOptions: [NSMenuItem] = []
    private var floatingItem: NSMenuItem!
    private var visibilityItem: NSMenuItem!

    func applicationDidFinishLaunching(_ notification: Notification) {
        best = defaults.integer(forKey: "best")
        floating = defaults.object(forKey: "floating") == nil || defaults.bool(forKey: "floating")
        let saved = defaults.object(forKey: "opacity") == nil ? 0.55 : defaults.double(forKey: "opacity")
        opacity = min(1, max(0.15, saved))
        window = GameWindow(contentRect: NSRect(x: 0, y: 0, width: 150, height: 170),
                            styleMask: [.borderless], backing: .buffered, defer: false)
        window.title = "Pack-man"
        window.isReleasedWhenClosed = false
        window.hasShadow = false
        window.isMovableByWindowBackground = true
        window.level = floating ? .floating : .normal
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.delegate = self
        board = MazeView(frame: NSRect(x: 0, y: 0, width: 150, height: 170))
        window.contentView = board
        window.alphaValue = CGFloat(opacity)
        window.center()
        window.setFrameAutosaveName("packman-mini-v1")
        window.setContentSize(NSSize(width: 150, height: 170))
        window.onMove = { [weak self] direction in self?.steer(direction) }
        window.onHide = { [weak self] in self?.hideWindow() }
        window.onReset = { [weak self] in self?.resetGame() }

        makeMenu()
        let registered = registerHotKey()
        render()
        showWindow()
        timer = Timer.scheduledTimer(withTimeInterval: 0.14, repeats: true) { [weak self] _ in
            self?.step()
        }
        if !registered {
            let alert = NSAlert()
            alert.messageText = "⌥ + 4 단축키 등록 실패"
            alert.informativeText = "다른 앱과 단축키가 충돌할 수 있습니다. 메뉴 막대에서 창을 표시하거나 숨길 수 있습니다."
            alert.runModal()
        }
    }

    private func makeMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "PM"
        let menu = NSMenu()
        menu.delegate = self
        visibilityItem = NSMenuItem(title: "창 표시/숨기기 (⌥4)", action: #selector(toggleWindow), keyEquivalent: "")
        visibilityItem.target = self
        menu.addItem(visibilityItem)
        floatingItem = NSMenuItem(title: "항상 위에 표시", action: #selector(toggleFloating), keyEquivalent: "")
        floatingItem.target = self
        floatingItem.state = floating ? .on : .off
        menu.addItem(floatingItem)

        opacityItem = NSMenuItem(title: "불투명도", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        for percent in stride(from: 15, through: 100, by: 5) {
            let item = NSMenuItem(title: "\(percent)%", action: #selector(selectOpacity(_:)), keyEquivalent: "")
            item.tag = percent
            item.target = self
            opacityOptions.append(item)
            sub.addItem(item)
        }
        opacityItem.submenu = sub
        menu.addItem(opacityItem)
        refreshOpacity()
        menu.addItem(.separator())
        bestItem = NSMenuItem(title: "최고 점수: \(best)", action: nil, keyEquivalent: "")
        bestItem.isEnabled = false
        menu.addItem(bestItem)
        let reset = NSMenuItem(title: "새 게임 (⌥R)", action: #selector(resetGame), keyEquivalent: "")
        reset.target = self
        menu.addItem(reset)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "종료", action: #selector(quitApp), keyEquivalent: "")
        quit.target = self
        menu.addItem(quit)
        statusItem.menu = menu
    }

    private func registerHotKey() -> Bool {
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                 eventKind: UInt32(kEventHotKeyPressed))
        let installed = InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            guard let context = context else { return OSStatus(eventNotHandledErr) }
            Unmanaged<Controller>.fromOpaque(context).takeUnretainedValue().toggleWindow()
            return noErr
        }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &eventHandler)
        guard installed == noErr else { return false }
        let id = EventHotKeyID(signature: OSType(0x50414334), id: 1)
        let result = RegisterEventHotKey(UInt32(kVK_ANSI_4), UInt32(optionKey), id,
                                        GetApplicationEventTarget(), 0, &hotKey)
        if result != noErr {
            if let handler = eventHandler { RemoveEventHandler(handler) }
            eventHandler = nil
        }
        return result == noErr
    }

    private func steer(_ direction: Direction) {
        guard window.isVisible, window.isKeyWindow, NSApp.isActive else { return }
        game.steer(direction)
        render()
    }

    private func step() {
        guard game.running else { return }
        guard window.isVisible, window.isKeyWindow, NSApp.isActive, !NSApp.isHidden else {
            pause()
            return
        }
        game.tick()
        render()
    }

    private func render() {
        if game.score > best {
            best = game.score
            defaults.set(best, forKey: "best")
        }
        bestItem?.title = "최고 점수: \(best)"
        board.game = game
        board.needsDisplay = true
    }

    private func pause() {
        if game.running { game.pause(); render() }
    }

    func windowDidResignKey(_ notification: Notification) { pause() }
    func applicationDidResignActive(_ notification: Notification) { pause() }
    func applicationDidHide(_ notification: Notification) { pause() }
    func menuWillOpen(_ menu: NSMenu) { pause() }

    private func showWindow() {
        pause()
        NSApp.unhide(nil)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        visibilityItem?.title = "창 숨기기 (⌥4)"
    }

    private func hideWindow() {
        pause()
        window.orderOut(nil)
        if NSApp.isActive { NSApp.hide(nil) }
        visibilityItem?.title = "창 표시 (⌥4)"
    }

    @objc func toggleWindow() {
        if window.isVisible && !NSApp.isHidden { hideWindow() } else { showWindow() }
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool { hideWindow(); return false }

    @objc private func resetGame() {
        game = Game()
        render()
    }

    @objc private func toggleFloating() {
        floating.toggle()
        window.level = floating ? .floating : .normal
        floatingItem.state = floating ? .on : .off
        defaults.set(floating, forKey: "floating")
    }

    @objc private func selectOpacity(_ sender: NSMenuItem) {
        opacity = Double(sender.tag) / 100
        window.alphaValue = CGFloat(opacity)
        defaults.set(opacity, forKey: "opacity")
        refreshOpacity()
    }

    private func refreshOpacity() {
        let percent = Int((opacity * 100).rounded())
        opacityItem.title = "불투명도 (\(percent)%)"
        for item in opacityOptions { item.state = item.tag == percent ? .on : .off }
    }

    @objc private func quitApp() { NSApp.terminate(nil) }

    func applicationWillTerminate(_ notification: Notification) {
        timer?.invalidate()
        defaults.set(best, forKey: "best")
        if let key = hotKey { UnregisterEventHotKey(key) }
        if let handler = eventHandler { RemoveEventHandler(handler) }
    }
}

let app = NSApplication.shared
let controller = Controller()
app.setActivationPolicy(.accessory)
app.delegate = controller
app.run()
