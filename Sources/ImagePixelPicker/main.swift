import AppKit

final class PixelPickerApp: NSObject, NSApplicationDelegate {
    private let workbench = Workbench()
    private var window: NSWindow?
    private var pendingURL: URL?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1008, height: 645),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.title = "图片取色器"
        window.contentMinSize = NSSize(width: 710, height: 495)
        window.appearance = NSAppearance(named: .aqua)
        window.isReleasedWhenClosed = false
        window.contentViewController = workbench
        window.center()
        window.setFrameAutosaveName("PixelPicker.MainWindow")
        self.window = window
        installMenu()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        if let pendingURL {
            workbench.load(pendingURL)
            self.pendingURL = nil
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let url = urls.first else { return }
        if let window {
            window.makeKeyAndOrderFront(nil)
            workbench.load(url)
        } else {
            pendingURL = url
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    private func installMenu() {
        let root = NSMenu()
        let app = NSMenuItem()
        app.submenu = NSMenu()
        app.submenu?.addItem(withTitle: "退出图片取色器", action: #selector(NSApplication.terminate(_:)),
                             keyEquivalent: "q")
        root.addItem(app)

        func menu(_ name: String) -> NSMenu {
            let parent = NSMenuItem()
            let menu = NSMenu(title: name)
            parent.submenu = menu
            root.addItem(parent)
            return menu
        }

        func command(_ menu: NSMenu, _ title: String, _ action: Selector, _ key: String) {
            menu.addItem(withTitle: title, action: action, keyEquivalent: key).target = workbench
        }

        command(menu("文件"), "打开图片…", #selector(Workbench.openImage), "o")
        command(menu("编辑"), "复制 HEX", #selector(Workbench.copyHex), "c")
        let view = menu("显示")
        command(view, "适应窗口", #selector(Workbench.fitImage), "0")
        command(view, "实际像素大小", #selector(Workbench.actualSize), "1")
        command(view, "放大", #selector(Workbench.zoomIn), "=")
        command(view, "缩小", #selector(Workbench.zoomOut), "-")
        NSApp.mainMenu = root
    }
}

let app = NSApplication.shared
let delegate = PixelPickerApp()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
