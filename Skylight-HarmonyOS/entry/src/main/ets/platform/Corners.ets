import { display, UIContext, window } from '@kit.ArkUI';

// The display reports physical pixels. ArkUI lengths use vp.
export function screenCornerVp(): number {
  try {
    const screen = display.getDefaultDisplaySync();
    const density = screen.densityPixels;
    if (!Number.isFinite(density) || density <= 0) return 0;
    for (const corner of screen.getRoundedCorner()) {
      if (Number.isFinite(corner.radius) && corner.radius > 0) return corner.radius / density;
    }
  } catch (_) {
    // External displays and some product configurations have no corner data.
  }
  return 0;
}

export class PageInsets {
  top: number = 0;
  bottom: number = 0;
  left: number = 0;
  right: number = 0;
}

// The window paints to the physical screen edge. Restrict only interactive content.
export function contentInsets(win: window.Window): PageInsets {
  const insets = new PageInsets();
  let ui: UIContext;
  try { ui = win.getUIContext(); } catch (_) { return insets; }
  for (const type of [window.AvoidAreaType.TYPE_SYSTEM, window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR,
    window.AvoidAreaType.TYPE_CUTOUT]) {
    try {
      const area = win.getWindowAvoidArea(type);
      insets.top = Math.max(insets.top, ui.px2vp(area.topRect.height));
      insets.bottom = Math.max(insets.bottom, ui.px2vp(area.bottomRect.height));
      insets.left = Math.max(insets.left, ui.px2vp(area.leftRect.width));
      insets.right = Math.max(insets.right, ui.px2vp(area.rightRect.width));
    } catch (_) { /* A window may have no cutout or navigation indicator. */ }
  }
  return insets;
}
