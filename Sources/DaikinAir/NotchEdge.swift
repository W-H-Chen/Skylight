import AppKit
import SwiftUI

extension NotchGeometry {
    static func target(frame: CGRect, safeTop: CGFloat, left: CGFloat?, right: CGFloat?,
                       native: Bool, handles: Bool, style: NotchStyle) -> Self? {
        if safeTop > 0 {
            // Never treat a reserved camera area as a flat-screen hot zone.
            guard native, let left, let right, right > left else { return nil }
            return Self(screen: frame, cutout: left...right, height: safeTop, style: style)
        }
        guard handles else { return nil }
        return Self(screen: frame, cutout: (frame.midX - 54)...(frame.midX + 54),
                    height: 32, style: style, edgeHandle: true)
    }

    func acceptsEntry(_ point: CGPoint) -> Bool {
        guard edgeHandle else { return entry.contains(point) }
        // AppKit reports the upper edge at maxY or up to one point below it.
        return point.x >= entry.minX && point.x < entry.maxX &&
            point.y >= entry.minY && point.y <= entry.maxY
    }

    func resized(page: NotchPage, tasks: Int, hasQuota: Bool, quotaRows: Int = 1) -> Self {
        Self(screen: screenFrame, cutout: cutout.minX...cutout.maxX, height: cutout.height,
             style: style, page: page, taskCount: tasks, hasQuota: hasQuota, quotaRows: quotaRows, edgeHandle: edgeHandle)
    }

    var gripFrame: CGRect {
        CGRect(x: entry.midX - 36, y: screenFrame.maxY - 7, width: 72, height: 7)
    }
}

/// Visible only during the dwell. This separate panel never receives input.
struct NotchEdgeGrip: View {
    var body: some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(.black.opacity(0.90)).frame(height: 14)
            Capsule().fill(.white.opacity(0.64)).frame(width: 32, height: 2).padding(.bottom, 2)
        }
        .frame(width: 72, height: 7, alignment: .bottom).clipped()
        .accessibilityHidden(true)
    }
}
