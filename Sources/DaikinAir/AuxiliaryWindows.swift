import SwiftUI
import AppKit

// Only place this over non-interactive header regions.
struct WindowGrip: NSViewRepresentable {
    final class Grip: NSView {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override var mouseDownCanMoveWindow: Bool { true }
        override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
        override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
    }
    func makeNSView(context: Context) -> Grip { Grip() }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: Grip, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions()
    }
    func updateNSView(_ nsView: Grip, context: Context) {}
}

// Borderless panels can be inactive when the first drag arrives. Route the empty
// title region directly, leaving the trailing close control and chart interactive.
final class DetailPanel: NSPanel {
    var dragTrailingInset: CGFloat = 62
    override var canBecomeKey: Bool { true }
    override func sendEvent(_ event: NSEvent) {
        let point = event.locationInWindow
        if event.type == .leftMouseDown, point.y > frame.height - 60, point.x < frame.width - dragTrailingInset {
            performDrag(with: event)
            return
        }
        super.sendEvent(event)
    }
}

@MainActor
final class AuxiliaryWindows: NSObject, NSWindowDelegate {
    enum Kind { case quota, alerts, clear, metric, storage, backup }
    static let shared = AuxiliaryWindows()
    private var panels: [Kind: NSPanel] = [:]

    func close(_ kind: Kind) { panels[kind]?.close() }

    func closeAll() {
        for panel in Array(panels.values) {
            panel.close()
        }
        panels.removeAll()
    }

    func updateAppearance(_ theme: AppTheme) {
        let appearance = theme.nsAppearance
        for panel in panels.values {
            panel.appearance = appearance
        }
    }

    func present<V: View>(_ kind: Kind, title: String, @ViewBuilder content: () -> V) {
        let parent = NSApp.keyWindow
        let borderless = (kind == .metric || kind == .storage || kind == .backup)
        let view = NSHostingView(rootView: content().overlay {
            if !borderless { WindowEdges(top: 14, bottom: 16) }
        })
        let panel = panels[kind] ?? (borderless
            ? DetailPanel(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: false)
            : NSPanel(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false))
        if let detailPanel = panel as? DetailPanel {
            detailPanel.dragTrailingInset = (kind == .metric ? 62 : 92)
        }
        if borderless {
            view.wantsLayer = true
            view.layer?.cornerRadius = 20
            view.layer?.cornerCurve = .continuous
            view.layer?.masksToBounds = true
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = true
        }
        panel.title = title
        panel.delegate = self
        panel.isMovable = true
        panel.isMovableByWindowBackground = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.appearance = parent?.appearance
        panel.contentView = view
        panel.setContentSize(view.fittingSize)
        panel.invalidateShadow()
        if !panel.isVisible { panel.center() }
        panels[kind] = panel
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSPanel,
              let key = panels.first(where: { $0.value === window })?.key else { return }
        panels[key] = nil
    }
}

struct PanelBackdrop: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .popover
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }
    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
