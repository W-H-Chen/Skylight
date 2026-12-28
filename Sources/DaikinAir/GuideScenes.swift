import SwiftUI

// All artwork and readings belong to this walkthrough. Keep it independent
// of Meter, the activity monitor and user accounts, even when replayed.
extension AppTab {
    var guideTint: Color {
        switch self {
        case .air: return .mint
        case .traffic: return .cyan
        case .awake: return .orange
        case .quota: return Color(red: 0.76, green: 0.64, blue: 1)
        case .settings: return .white
        }
    }
}

extension WelcomeGuide.Step {
    // A useful still for Reduce Motion, hidden windows and layout previews.
    var poster: Double {
        switch self {
        case .welcome: return 3.3
        case .notch: return 2.4
        case .conversation: return 3.05
        case .edge: return 1.18
        case .dashboard: return 4.3
        case .menuAir: return 4.55
        case .awake: return 3.65
        case .traffic, .quota: return 4.45
        case .air, .orb, .island: return 4
        case .tabs: return 0
        }
    }
}

private func ease(_ t: Double, _ start: Double, _ end: Double) -> Double {
    let x = max(0, min(1, (t - start) / (end - start)))
    return x * x * (3 - 2 * x)
}

private struct Ridge: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        var path = Path()
        path.move(to: CGPoint(x: -w * 0.2, y: h * 0.78))
        path.addCurve(to: CGPoint(x: w * 1.2, y: -h * 0.12),
                      control1: CGPoint(x: w * 0.25, y: h * 0.38),
                      control2: CGPoint(x: w * 0.86, y: h * 0.63))
        path.addLine(to: CGPoint(x: 1.2 * w, y: 1.6 * h))
        path.addLine(to: CGPoint(x: -0.2 * w, y: 1.6 * h))
        path.closeSubpath()
        return path
    }
}

struct GuideBackdrop: View {
    private let midnight = Color(red: 0.028, green: 0.04, blue: 0.108)
    private func fold(_ tint: Color) -> some View {
        Ridge()
            .fill(LinearGradient(colors: [tint.opacity(0.25), tint.opacity(0.74), midnight, midnight],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(Ridge().stroke(LinearGradient(colors: [.clear, tint, .white, tint, .clear],
                                                    startPoint: .leading, endPoint: .trailing), lineWidth: 1.2))
            .shadow(color: tint, radius: 9, y: -3)
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                LinearGradient(colors: [Color(red: 0.28, green: 0.29, blue: 0.51), midnight, .indigo],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                fold(.indigo).rotationEffect(.degrees(-12)).offset(y: -0.31 * geo.size.height)
                fold(Color(red: 0.46, green: 0.51, blue: 0.96)).offset(y: -0.1 * geo.size.height)
                fold(Color(red: 0.2, green: 0.62, blue: 0.83))
                    .rotationEffect(.degrees(-22)).offset(y: 0.18 * geo.size.height)
                LinearGradient(colors: [.black.opacity(0.33), .clear, .black.opacity(0.18)],
                               startPoint: .top, endPoint: .bottom)
            }
        }.clipped().allowsHitTesting(false)
    }
}

private struct WelcomeIcons: View {
    let seconds: Double
    private let icons: [AppTab?] = [.traffic, .air, nil, .quota, .awake]

    @ViewBuilder private func tile(_ tab: AppTab?) -> some View {
        if let tab {
            let shape = RoundedRectangle(cornerRadius: 33, style: .continuous)
            ZStack {
                shape.fill(LinearGradient(colors: [Color(white: 0.15), Color(white: 0.025), .black],
                                          startPoint: .topLeading, endPoint: .bottomTrailing))
                shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.44), .clear, .white.opacity(0.2)],
                                                   startPoint: .top, endPoint: .bottom), lineWidth: 1.5)
                Image(systemName: tab.symbol).font(.system(size: 72, weight: .semibold))
                    .foregroundStyle(LinearGradient(colors: [.white, tab.guideTint, tab.guideTint],
                                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                    .shadow(color: tab.guideTint.opacity(0.56), radius: 14)
            }.frame(width: 132, height: 132)
        } else if let icon = AppIconChoice.night.image {
            Image(nsImage: icon).resizable().interpolation(.high).frame(width: 164, height: 164)
        } else {
            SkylightMenuBarGlyph(size: 116)
        }
    }

    private func icon(_ i: Int) -> some View {
        let distance = Double(i - 2) + (1 - ease(seconds, 0.12, 1.96))
        let scale = 0.44 + 0.51 * exp(-0.96 * distance * distance)
        let bob = i == 2 ? 15 * sin(.pi * ease(seconds, 2.32, 3.22)) : 0
        let x = 79 * distance + 31 * tanh(2 * distance)
        let tab = icons[(i + icons.count) % icons.count]
        return ZStack {
            tile(tab).scaleEffect(scale).shadow(color: .black.opacity(0.55), radius: 7, y: 5)
                .offset(y: -66 * scale - bob)
            tile(tab).scaleEffect(x: scale, y: -scale).blur(radius: 2)
                .opacity(0.45).offset(y: 66 * scale + bob)
                .mask(LinearGradient(colors: [.white, .clear], startPoint: .center,
                                     endPoint: UnitPoint(x: 0.5, y: 0.91)))
        }
        .frame(width: 164, height: 164)
        .offset(x: x, y: 57)
    }

    var body: some View {
        ZStack {
            LinearGradient(colors: [.white.opacity(0.35), .indigo.opacity(0.08)],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: 73).offset(y: 93.5)
            ForEach(-1..<icons.count, id: \.self) { i in icon(i) }
        }.frame(width: 460, height: 260).clipped()
    }
}

struct GuideScene: View {
    let step: WelcomeGuide.Step
    let display: GuideDisplay
    let samples: GuideSamples
    let seconds: Double
    var manual: GuideSlide? = nil
    var previousTab: AppTab? = nil

    var body: some View {
        switch step {
        case .welcome: WelcomeIcons(seconds: seconds)
        case .tabs: EmptyView()
        case .conversation:
            GuideConversation(display: display, samples: samples, seconds: seconds)
        case .notch, .air, .edge:
            GuideMacBook(display: step == .edge ? GuideDisplay(camera: false) : display, samples: samples,
                         motion: manual?.frame(at: seconds) ?? GuideNotchMotion(seconds: seconds, airOnly: step == .air),
                         airOnly: step == .air)
        default:
            ZStack(alignment: .top) {
                GuideBackdrop()
                HStack(spacing: 10) {
                    Text("Skylight").bold()
                    Spacer()
                    if step != .island {
                        if step.menuTab != nil || step == .dashboard {
                            HStack(spacing: 4) {
                                Image(nsImage: SkylightStatusArtwork.image(.off, ribbon: true, compact: true))
                                MenuReadingLabel(choice: .climate, display: samples.air,
                                                 lines: MenuReading.climate.lines(samples.air))
                            }
                            .padding(.horizontal, 8)
                            .background(.white.opacity(0.14), in: Capsule())
                        } else {
                            SkylightMenuBarGlyph(size: 13)
                        }
                        Image(systemName: "wifi")
                    }
                    Image(systemName: "battery.75percent")
                    Text("9:41")
                }
                .font(.system(size: 11, weight: .medium)).padding(.horizontal, 17)
                .frame(height: 25).background(.black.opacity(0.24))
                switch step {
                case .orb: GuideOrb(samples: samples, seconds: seconds)
                case .island: GuideIsland(seconds: seconds)
                case .menuAir, .awake, .traffic, .quota, .dashboard:
                    GuidePanels(step: step, seconds: seconds, previousTab: previousTab)
                default: EmptyView()
                }
            }
            .frame(width: 460, height: 260, alignment: .top)
            .padding(.top, 12).background(.black)
            .overlay(alignment: .top) {
                LinearGradient(colors: [.gray, .white, .gray, .white, .gray],
                               startPoint: .leading, endPoint: .trailing).frame(height: 2)
            }
            .frame(height: 260, alignment: .top).clipped()
        }
    }
}

// Screen, camera and panel use one coordinate space, with (0, 0) at the
// display's top left. Only the final camera move scales that entire space.
struct GuideDisplay {
    let base: NotchGeometry
    static let bezel: CGFloat = 18

    // The 14-inch fixture uses the 3024 × 1964 panel at 2x and the reserved
    // area reported by AppKit. Flat screens demonstrate the edge handle.
    init(camera: Bool, size: CGSize = CGSize(width: 1512, height: 982), reserved: CGFloat = 185) {
        let frame = CGRect(origin: .zero, size: size)
        let half = camera ? reserved / 2 : 54
        base = NotchGeometry(screen: frame, cutout: (frame.midX - half)...(frame.midX + half),
                             height: 32, edgeHandle: !camera)
    }

    @MainActor init?(screen: NSScreen) {
        guard let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea,
              screen.safeAreaInsets.top > 0, right.minX > left.maxX else { return nil }
        // Normalize display scaling once when the tour opens, never per frame.
        let scale = 32 / screen.safeAreaInsets.top
        let frame = screen.frame
        let range = ((left.maxX - frame.minX) * scale)...((right.minX - frame.minX) * scale)
        base = NotchGeometry(screen: CGRect(x: 0, y: 0, width: frame.width * scale, height: frame.height * scale),
                             cutout: range, height: 32)
    }

    var size: CGSize { base.screenFrame.size }
    var cutout: CGRect { CGRect(x: base.cutout.minX, y: 0, width: base.cutout.width, height: base.cutout.height) }

    func panel(open: CGFloat, air: CGFloat) -> CGRect {
        let ai = base.resized(page: .ai, tasks: 4, hasQuota: true).surface
        let closed = base.edgeHandle ? base.gripFrame.size : cutout.size
        let width = closed.width + open * (ai.width + (base.surface.width - ai.width) * air - closed.width)
        let height = closed.height + open * (ai.height + (base.surface.height - ai.height) * air - closed.height)
        return CGRect(x: cutout.midX - width / 2, y: 0, width: width, height: height)
    }

    func zoom(_ progress: Double) -> CGFloat { 0.56 + progress * 0.44 }
}

// Seconds on a shared clock make pause, replay and manual scrubbing deterministic.
struct GuideNotchMotion {
    var time: Double
    var closeUp: Double
    var open: Double
    var air: Double
    var scroll: Double
    var reveal: Double

    init(seconds: Double, airOnly: Bool = false) {
        let t = seconds.truncatingRemainder(dividingBy: 10)
        time = t
        closeUp = airOnly ? 1 : ease(t, 0.46, 1.40) - ease(t, 9.05, 9.93)
        let expand = ease(t, 1.42, 2.28)
        open = airOnly ? 1 : expand - ease(t, 8.62, 9.05)
        air = airOnly ? 1 : ease(t, 4, 4.76) - ease(t, 7.50, 8.26)
        scroll = ease(t, 2.68, 3.44)
        reveal = airOnly ? 1 : ease(t, 2.14, 2.40) - ease(t, 8.55, 8.82)
    }
}

// A click may arrive mid-expansion, mid-scroll or while reversing a slide.
// Keep the on-screen geometry and run to the matching autoplay keyframe.
struct GuideSlide {
    static let duration = 0.76
    let from: GuideNotchMotion
    let toAir: Bool
    var end: Double { toAir ? 4.76 : 8.26 }
    var start: Double { end - Self.duration }

    func frame(at seconds: Double) -> GuideNotchMotion {
        let p = ease(seconds, start, end)
        var result = GuideNotchMotion(seconds: seconds)
        result.air = from.air + ((toAir ? 1 : 0) - from.air) * p
        result.closeUp = from.closeUp + (1 - from.closeUp) * p
        result.open = from.open + (1 - from.open) * p
        result.reveal = from.reveal + (1 - from.reveal) * p
        result.scroll = from.scroll + (1 - from.scroll) * p
        return result
    }
}

struct GuideAirFocus {
    let amount: Double
    let warning: Double
    var scale: CGFloat { 1 + 0.74 * amount }

    init(seconds: Double) {
        amount = ease(seconds, 1, 2.85) - ease(seconds, 7.95, 9.6)
        warning = ease(seconds, 3.06, 3.65) - ease(seconds, 7.35, 7.85)
    }

    // Pan the entire desktop around the right-aligned “1280 ppm” fixture.
    // Coordinates are relative to the top center of the open laptop.
    func offset(in display: GuideDisplay) -> CGSize {
        let x = display.base.surface.width / 2 - display.base.contentInset - 29
        let y = GuideDisplay.bezel - 6 + display.cutout.height + 46
        return CGSize(width: -x * scale * amount, height: (129 - y) * amount - y * (scale - 1))
    }
}

private struct GuideMacBook: View {
    let display: GuideDisplay
    let samples: GuideSamples
    let motion: GuideNotchMotion
    let airOnly: Bool
    var jump: GuideJump? = nil

    var body: some View {
        let t = motion.time
        let focus = GuideAirFocus(seconds: airOnly ? t : 0)
        let closeUp = motion.closeUp
        let open = motion.open
        let cutout = display.cutout
        let camera = !display.base.edgeHandle
        let bezel = GuideDisplay.bezel - 6 * closeUp
        // Crop the desktop before transforming it. No full-lid shadow,
        // blur or resizing of the wallpaper while the camera moves.
        let stage = CGSize(width: 840, height: 480)
        let center = stage.width / 2
        ZStack(alignment: .top) {
            GuideBackdrop()
                .frame(width: display.size.width, height: display.size.height)
                .frame(width: stage.width, height: stage.height, alignment: .top)
                .clipped()
            Color.black.opacity(0.22).frame(height: cutout.height)
            // Keep the two tracks mounted before the pointer moves. Opacity
            // gates drawing while closed, so the first zoom has no insertion.
            GuideNotch(display: display, samples: samples, motion: motion, airOnly: airOnly, jump: jump)
                .opacity(open > 0 ? 1 : 0)

            // The physical housing never morphs, fades or slides with either page.
            if camera {
                NotchSilhouette(shoulder: 4, radius: 8).fill(.black)
                    .frame(width: cutout.width, height: cutout.height)
                    .overlay {
                        Circle().fill(RadialGradient(colors: [Color(red: 0.16, green: 0.25, blue: 0.38),
                                                              Color(red: 0.035, green: 0.055, blue: 0.10), .black],
                                                     center: .center, startRadius: 0, endRadius: 5))
                            .overlay(Circle().stroke(.white.opacity(0.10)))
                            .frame(width: 10, height: 10)
                    }
                    .position(x: center, y: cutout.midY)
            } else {
                NotchEdgeGrip()
                    .position(x: center, y: display.base.gripFrame.height / 2)
                    .opacity(ease(t, 0.97, 1.08) - ease(t, 1.42, 1.58))
            }
            if !airOnly {
                let approach = 1 - ease(t, 0.48, camera ? 1.40 : 0.97) + ease(t, 9.18, 9.96)
                Image(systemName: "cursorarrow").font(.system(size: 20, weight: .medium))
                    .shadow(color: .black, radius: 2)
                    .position(x: center + 18 + approach * 88, y: (camera ? 24 : 9) + approach * 92)
                    .opacity(1 - ease(t, 1.84, 2.28) + ease(t, 9.34, 9.93))
            }
        }
        .frame(width: stage.width, height: stage.height, alignment: .top)
        .padding(.top, bezel)
        .background(.black)
        .overlay(alignment: .top) {
            LinearGradient(colors: [.gray, .white, .gray], startPoint: .leading, endPoint: .trailing)
                .frame(height: 2)
        }
        .scaleEffect(display.zoom(closeUp) * focus.scale, anchor: .top)
        .offset(focus.offset(in: display))
        .frame(width: 460, height: 260, alignment: .top)
        .offset(y: 7 - 6 * closeUp)
        .clipped()
        .mask(LinearGradient(stops: [.init(color: .black, location: 0.967),
                                     .init(color: .black.opacity(1 - closeUp), location: 1)],
                             startPoint: .top, endPoint: .bottom))
    }
}

// Only sample values enter the shared display components. No monitoring, links or timers.
struct GuideSamples {
    let start = Date()
    let tasks: [CodexActivity]
    let quota: QuotaSnapshot
    let air: DeviceDisplay

    init() {
        let now = start
        tasks = [
            CodexActivity(id: "schedule", start: now.addingTimeInterval(-39), updated: now, step: .running,
                          title: L10n.t("检查充电站调度结果", "Check charging station schedules"),
                          progress: L10n.t("正在核对周末的负荷曲线和电价数据。", "Comparing weekend loads with the tariff data.")),
            CodexActivity(id: "theme", start: now.addingTimeInterval(-156), updated: now, step: .editing,
                          title: L10n.t("为菜单栏添加深色模式", "Add dark mode to the menu bar"),
                          progress: L10n.t("对照浅色和深色预览，检查长文本与多任务显示。", "Comparing both themes with long task descriptions and multiple running sessions."),
                          persistent: true),
            CodexActivity(id: "build", start: now.addingTimeInterval(-500), updated: now, step: .working,
                          title: L10n.t("等待下一次构建", "Wait for the next build"), progress: nil,
                          persistent: true, sleepingUntil: now.addingTimeInterval(3868)),
            CodexActivity(id: "notes", start: now.addingTimeInterval(-960), updated: now.addingTimeInterval(-320),
                          step: .working, title: L10n.t("整理版本说明", "Draft release notes"), progress: nil,
                          completedAt: now.addingTimeInterval(-320))
        ]
        quota = QuotaSnapshot(provider: .codex, plan: "Plus", groups: [.init(name: nil, windows: [
            QuotaWindow(minutes: 300, remaining: 84, resetsAt: now.addingTimeInterval(7340)),
            QuotaWindow(minutes: 10080, remaining: 38, resetsAt: now.addingTimeInterval(282240))
        ])], resets: QuotaResets(count: 2, expiries: [now.addingTimeInterval(450000)]), updatedAt: now)
        var room = DeviceDisplay(name: L10n.t("DAIKIN · 书房", "DAIKIN · Study"))
        room.channel = .lan
        room.stale = false
        room.updatedAt = now
        room.readings = [Reading(text: "1280 ppm", number: 1280), Reading(text: "5 µg/m³", number: 5),
                         Reading(text: "12 µg/m³", number: 12), Reading(text: "23.6 °C", number: 23.6),
                         Reading(text: "52.3 %", number: 52.3), Reading(text: "126 ppb", number: 126)]
        air = room
    }
}

private struct GuideNotch: View {
    let display: GuideDisplay
    let samples: GuideSamples
    let motion: GuideNotchMotion
    let airOnly: Bool
    var jump: GuideJump? = nil
    @Environment(\.accessibilityReduceTransparency) private var opaque

    var body: some View {
        let p = motion.air
        let panel = display.panel(open: motion.open, air: p)
        let ai = display.base.resized(page: .ai, tasks: samples.tasks.count, hasQuota: true)
        let air = display.base
        let span = (ai.surface.width + air.surface.width) / 2 + 2
        let shade = Color(red: 0.065 - 0.026 * p, green: 0.10 - 0.043 * p, blue: 0.135 + 0.009 * p)
        let seam = ai.cutout.height / max(ai.cutout.height, panel.height)
        let shape = NotchSilhouette(shoulder: NotchGeometry.shoulder * motion.open,
                                    radius: 5 + (ai.cornerRadius - 5) * motion.open)
        ZStack(alignment: .top) {
            shape.fill(LinearGradient(stops: [
                .init(color: .black, location: 0), .init(color: .black, location: seam),
                .init(color: shade.opacity(opaque ? 1 : 0.94 - 0.028 * p), location: 1)
            ], startPoint: .top, endPoint: .bottom))
            .frame(width: panel.width, height: panel.height)
            .background(NotchDepthShadow(silhouette: shape).opacity(motion.open))
            if airOnly {
                // Leave text at display resolution when the camera pushes in.
                GuideAir(samples: samples, geometry: air, time: motion.time, airOnly: true)
                    .frame(width: air.surface.width, height: air.surface.height, alignment: .top)
            } else {
                // Never reflow the contents to the shrinking shell or fade both tracks out.
                ZStack(alignment: .top) {
                    GuideTasks(samples: samples, geometry: ai, motion: motion, jump: jump)
                        .frame(width: ai.surface.width, height: ai.surface.height, alignment: .top)
                        .offset(x: -span * p).opacity(p < 1 ? 1 : 0)
                    GuideAir(samples: samples, geometry: air, time: motion.time, airOnly: false)
                        .frame(width: air.surface.width, height: air.surface.height, alignment: .top)
                        .offset(x: span * (1 - p)).opacity(p > 0 ? 1 : 0)
                }
                .frame(width: ai.surface.width + (air.surface.width - ai.surface.width) * p,
                       height: ai.surface.height + (air.surface.height - ai.surface.height) * p, alignment: .top)
                // Keep the text viewport full-size throughout the reveal. AppKit can
                // retain the narrow initial clipping region of the physical cutout.
                .clipShape(NotchSilhouette(shoulder: NotchGeometry.shoulder, radius: ai.cornerRadius))
                .frame(width: ai.surface.width, height: ai.surface.height, alignment: .top)
                .drawingGroup()
                .offset(y: 5 * (1 - motion.reveal))
                .opacity(motion.reveal)
            }
        }
        .frame(width: ai.surface.width, height: ai.surface.height, alignment: .top)
    }
}

private struct GuideTasks: View {
    let samples: GuideSamples
    let geometry: NotchGeometry
    let motion: GuideNotchMotion
    var jump: GuideJump? = nil

    var body: some View {
        VStack(spacing: 0) {
            NotchTaskShoulders(geometry: geometry, count: samples.tasks.count, aiFirst: true, idle: false, selectAir: {})
            VStack(spacing: NotchGeometry.sectionSpacing(hasQuota: true)) {
                NotchQuotaHeader(provider: .codex, state: ProviderState(snapshot: samples.quota),
                                 alias: L10n.t("本机账号", "Local account"), group: nil,
                                 windows: samples.quota.groups[0].windows, now: samples.start,
                                 position: 0, total: 1, next: {}, openQuota: {})
                Rectangle().fill(Color.white.opacity(0.14)).frame(height: 1)
                VStack(spacing: 0) {
                    ForEach(Array(samples.tasks.enumerated()), id: \.element.id) { i, task in
                        QuotaTaskLabel(task: task, number: i + 1, now: samples.start.addingTimeInterval(floor(motion.time)),
                                       compact: true, visible: false, hovered: jump?.hover == i, sampleTime: motion.time)
                            .frame(height: NotchGeometry.rowStride, alignment: .top)
                            .background {
                                if jump?.hover == i {
                                    RoundedRectangle(cornerRadius: geometry.taskCornerRadius)
                                        .fill(.white.opacity(0.09))
                                        .padding(.horizontal, -NotchGeometry.taskSidePadding)
                                        .offset(y: -NotchGeometry.taskTopPadding)
                                }
                            }
                            .overlay {
                                if let jump, i < 3 {
                                    Button { jump.open(i) } label: {
                                        Color.clear.contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(task.title ?? "Codex")
                                }
                            }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .offset(y: -NotchGeometry.rowStride * motion.scroll)
                .frame(height: NotchGeometry.scrollHeight - NotchGeometry.taskTopPadding, alignment: .top)
                .mask(LinearGradient(stops: [.init(color: .white, location: 0.95), .init(color: .clear, location: 1)],
                                     startPoint: .top, endPoint: .bottom))
            }
            .padding(.horizontal, geometry.contentInset).padding(.top, 3)
        }
        .foregroundStyle(.white, Color.white.opacity(0.68))
        .shadow(color: .black.opacity(0.4), radius: 1, y: 1)
    }
}

private struct GuideAir: View {
    let samples: GuideSamples
    let geometry: NotchGeometry
    let time: Double
    var airOnly = false

    var body: some View {
        let room = samples.air
        return VStack(spacing: 3) {
            HStack(spacing: 0) {
                NotchAIButton(count: samples.tasks.count, aiFirst: true, select: {}).frame(maxWidth: .infinity)
                Color.clear.frame(width: geometry.cutout.width)
                HStack(spacing: 4) {
                    Circle().fill(.white.opacity(0.24)).frame(width: 5.5, height: 5.5)
                    Text(AppTab.awake.title).font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Color(red: 0.50, green: 0.85, blue: 0.74).opacity(0.92))
                }.frame(maxWidth: .infinity)
            }
            .padding(.horizontal, NotchGeometry.shoulder + 4)
            .frame(height: geometry.cutout.height)
            NotchReadings(sampleWarning: airOnly ? GuideAirFocus(seconds: time).warning : 1,
                          display: room, geometry: geometry, airEnabled: false, glow: true,
                          traffic: nil, sampleTime: time)
        }
    }
}

private struct GuideOrb: View {
    let samples: GuideSamples
    let seconds: Double
    private let geometry = NotchGeometry(screen: CGRect(x: 0, y: 0, width: 460, height: 260),
                                         cutout: 198...262, height: 38, style: .black)

    var body: some View {
        let t = seconds.truncatingRemainder(dividingBy: 10)
        let moved = ease(t, 0.6, 1.75) - ease(t, 8.9, 10)
        let shown = ease(t, 2, 2.5) - ease(t, 8.1, 8.6)
        let press = ease(t, 0.3, 0.53) - ease(t, 1.72, 1.96)
        let page = ease(t, 4.75, 5.51)
        let aim = ease(t, 3.6, 4.68)
        VStack(spacing: 6) {
            CrystalOrb(sampleAngle: t * 36)
                .scaleEffect(1.42 - 0.42 * moved - 0.12 * press)
                .shadow(radius: 5, y: 3)
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "cursorarrow").offset(x: 6, y: 8).shadow(radius: 1)
                        .opacity(1 - ease(t, 2.1, 2.6) + ease(t, 8.4, 8.9))
                }
                .offset(x: 119 * (1 - moved), y: 96 * (1 - moved))
            if shown > 0 {
                card(t, page: page)
                    .opacity(shown).scaleEffect(0.65 + 0.35 * shown, anchor: .top)
                    .overlay(alignment: .top) {
                        Image(systemName: "cursorarrow").font(.system(size: 15))
                            .shadow(color: .black, radius: 2)
                            .scaleEffect(1 - 0.22 * sin(.pi * ease(t, 4.6, 4.86)))
                            .offset(x: -91 * aim, y: 70 - 54 * aim)
                            .opacity(ease(t, 3.5, 3.9) - ease(t, 4.8, 5.02))
                    }
            }
        }
        .padding(.top, 32)
    }

    private func card(_ t: Double, page: Double) -> some View {
        let ai = geometry.resized(page: .ai, tasks: samples.tasks.count, hasQuota: true)
        let width = geometry.surface.width + (ai.surface.width - geometry.surface.width) * page
        let height = geometry.surface.height + (ai.surface.height - geometry.surface.height) * page
        let shift = (geometry.surface.width + ai.surface.width) / 2
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        return ZStack(alignment: .top) {
            GuideAir(samples: samples, geometry: geometry, time: t)
                .frame(width: geometry.surface.width, height: geometry.surface.height, alignment: .top)
                .offset(x: shift * page)
            GuideTasks(samples: samples, geometry: ai, motion: GuideNotchMotion(seconds: t - 2.8 + 10))
                .frame(width: ai.surface.width, height: ai.surface.height, alignment: .top)
                .offset(x: shift * (page - 1))
        }
        .frame(width: width, height: height, alignment: .top)
        .background(LinearGradient(colors: [.black, Color(red: 0.04, green: 0.06, blue: 0.14)],
                                   startPoint: .top, endPoint: .bottom))
        .clipShape(shape)
        .overlay(shape.strokeBorder(.white.opacity(0.16)))
        .shadow(color: .black.opacity(0.46), radius: 12, y: 6)
        .scaleEffect(1 - 0.31 * page, anchor: .top)
    }
}

private struct GuideIsland: View {
    let seconds: Double

    var body: some View {
        let t = seconds.truncatingRemainder(dividingBy: 7)
        let expanded = ease(t, 0.85, 1.61) - ease(t, 5.8, 6.56)
        let state = IslandState(chinese: L10n.current == .zh, running: 2, sleeping: 1, fiveHour: "84%",
                                weekly: "38%", warning: "CO₂  1280 ppm", warningCount: 1)
        VStack(spacing: 15) {
            HStack {
                Image(systemName: state.symbol).foregroundStyle(state.tint)
                Text(state.title).fixedSize().opacity(expanded)
                Spacer(minLength: 0)
                Text(state.compact).foregroundStyle(state.tint)
            }.frame(width: 102 + 166 * expanded, height: 20)
            IslandDetails(state: state, stale: false)
                .frame(width: 268).fixedSize(horizontal: false, vertical: true)
                .opacity(expanded).offset(y: (1 - expanded) * -9)
        }
        .font(.system(size: 14, weight: .semibold))
        .fixedSize()
        .padding(.top, 6 + 10 * expanded)
        .frame(width: 132 + 176 * expanded, height: 32 + 105 * expanded, alignment: .top)
        .background(LinearGradient(colors: [.black, Color(red: 0.04, green: 0.06, blue: 0.14)],
                                   startPoint: .top, endPoint: .bottom))
        .clipShape(RoundedRectangle(cornerRadius: 16 + 10 * expanded, style: .continuous))
        .shadow(color: .black.opacity(0.52), radius: 12, y: 6).padding(.top, 4)
    }
}


// These are 2x captures of Panel and MainWindow with the isolated fixtures in
// Tests/GuideAssets.swift. Keep the cache scoped to this tour.
@MainActor
private final class GuideArtwork: ObservableObject {
    private var images: [String: NSImage] = [:]

    func image(_ name: String) -> NSImage {
        let key = "\(L10n.current.rawValue)-\(name)"
        if let image = images[key] { return image }
        var url = Bundle.main.url(forResource: key, withExtension: "png", subdirectory: "Guide")
        #if SKYLIGHT_TEST
        if url == nil { url = URL(fileURLWithPath: "Resources/Guide/\(key).png") }
        #endif
        guard let url, let image = NSImage(contentsOf: url), let rep = image.representations.first else {
            return NSImage(size: NSSize(width: 1, height: 1))
        }
        image.size = NSSize(width: Double(rep.pixelsWide) / 2, height: Double(rep.pixelsHigh) / 2)
        images[key] = image
        return image
    }
}

private struct GuidePanels: View {
    let step: WelcomeGuide.Step
    let seconds: Double
    let previousTab: AppTab?
    @StateObject private var art = GuideArtwork()
    private var t: Double { seconds.truncatingRemainder(dividingBy: 10) }

    var body: some View {
        ZStack(alignment: .top) {
            if step == .dashboard {
                dashboard
            } else {
                menu
            }
        }
        .frame(width: 460, height: 222, alignment: .top)
        .clipped()
        .mask(LinearGradient(stops: [.init(color: .white, location: 0.87), .init(color: .clear, location: 1)],
                             startPoint: .top, endPoint: .bottom))
        .padding(.top, 26)
        .overlay(alignment: .topLeading) {
            if step == .menuAir {
                // The menu-bar icon sits above the clipped panel viewport.
                let action = GuideMenuAction(tab: .air, seconds: seconds)
                let enter = previousTab == nil
                let travel = enter ? 1 - ease(seconds, 0.25, 0.84) : 0
                let width = art.image("air").size.width
                let cardX = 242 + 89 * action.trend - (width / 4 - 8.5) * menuScale(action, width: width)
                let cardY = 29 + 186 * menuScale(action, width: width)
                let startX = enter ? 312 - 72 * travel : 120
                let startY = enter ? 14 + 78 * travel : 53
                let cursorX = cardX + (startX - cardX) * action.approach + (159 - cardX) * action.inspect
                let cursorY = cardY + (startY - cardY) * action.approach + (121 - cardY) * action.inspect
                pointer(x: cursorX, y: cursorY, click: enter && seconds < 1.5 ? 0.96 : action.click)
                    .opacity(enter && seconds < 1.9 ? ease(seconds, 0.18, 0.45) : action.pointer)
            }
        }
    }

    private func menuScale(_ action: GuideMenuAction, width: CGFloat) -> Double {
        // Both languages leave the same space for the 356 pt side chart.
        (361 - 129 * action.trend) / width
    }

    // Hold the real toolbar in place while following the content beneath it.
    private func panel(_ name: String, scale: Double, scroll: Double = 0) -> some View {
        let image = art.image(name)
        let toolbar = 54.0
        let height = min(image.size.height, 226 / scale)
        return VStack(spacing: 0) {
            Image(nsImage: image).frame(height: toolbar, alignment: .top).clipped()
            Image(nsImage: image).offset(y: -toolbar - scroll)
                .frame(height: height - toolbar, alignment: .top).clipped()
        }
        .frame(width: image.size.width, height: height)
        .background(.white)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: .black.opacity(0.36), radius: 12, y: 6)
        .scaleEffect(scale, anchor: .top)
        .frame(width: image.size.width * scale, height: height * scale, alignment: .top)
    }

    private func pointer(x: Double, y: Double, click: Double) -> some View {
        Image(systemName: "cursorarrow").font(.system(size: 16, weight: .medium))
            .foregroundStyle(.black).shadow(color: .white, radius: 1)
            .scaleEffect(1 - 0.23 * sin(.pi * ease(t, click - 0.12, click + 0.12)))
            .position(x: x + 4, y: y + 7)
    }

    private var menu: some View {
        let destination = step.menuTab ?? .air
        let motion = GuideMenuMotion(from: previousTab, to: destination, seconds: seconds)
        let action = GuideMenuAction(tab: destination, seconds: seconds)
        let target = art.image(String(describing: destination))
        let width = target.size.width
        let scale = menuScale(action, width: width)
        let open = destination == .air && previousTab == nil ? ease(seconds, 0.96, 1.39) : 1
        let height = 224 / scale
        let header = 54.0
        let x = 242 + 89 * action.trend - width * scale / 2
        return ZStack(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                Image(nsImage: target).frame(height: header, alignment: .top).clipped()
                ZStack(alignment: .topLeading) {
                    if motion.change < 1 {
                        let source = motion.from == .awake ? "awake-on" : String(describing: motion.from)
                        Image(nsImage: art.image(source))
                    }
                    ZStack(alignment: .topLeading) {
                        Image(nsImage: target)
                        if destination == .awake {
                            Image(nsImage: art.image("awake-on")).opacity(action.enabled)
                        }
                        if destination == .air {
                            RoundedRectangle(cornerRadius: 14)
                                .fill(.blue.opacity(0.09))
                                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.blue.opacity(0.46)))
                                .frame(width: (width - 41) / 2, height: 90)
                                .opacity(action.selected).offset(x: 16, y: 158)
                        }
                    }
                    .offset(y: -action.scroll)
                    .opacity(motion.change)
                }
                .offset(y: -header)
                .frame(width: width, height: height - header, alignment: .topLeading)
                .clipped().offset(y: header)
                GuideMenuSlider(motion: motion, width: width - 162)
                    .offset(x: 16, y: 16)
            }
            .frame(width: width, height: height, alignment: .topLeading)
            .background(.white)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.white)
                .shadow(color: .black.opacity(0.33), radius: 10, y: 5))
            .scaleEffect(scale, anchor: .topLeading)
            .offset(x: x, y: 3)
            .opacity(open)
            .offset(y: -12 * (1 - open))
            if destination == .air {
                ZStack {
                    Image(nsImage: art.image("trend"))
                    Image(nsImage: art.image("trend-point")).opacity(action.tooltip)
                }
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .shadow(color: .black.opacity(0.32), radius: 12, y: 5)
                .scaleEffect(0.56, anchor: .topLeading)
                .offset(x: x - 206, y: 4)
                .opacity(action.trend)
            } else if destination == .awake {
                pointer(x: x + scale * (width - 64 - (width - 197) * action.approach),
                        y: 3 + scale * (95 - 57 * action.approach), click: action.click)
                    .opacity(action.pointer)
            } else {
                pointer(x: x + scale * 316, y: 103 + 30 * action.approach, click: 20)
                    .opacity(action.pointer)
            }
        }
        .frame(width: 460, height: 222, alignment: .topLeading)
    }

    private var dashboard: some View {
        let air = art.image("air")
        let window = art.image("window")
        let zoom = ease(t, 0.38, 1.48) - ease(t, 8, 8.6)
        let scale = (210 / air.size.height) * (1 + 0.78 * zoom)
        let open = ease(t, 2.48, 3.18) - ease(t, 9.16, 9.94)
        let detail = ease(t, 4.85, 6.08) - ease(t, 7.8, 8.96)
        let approach = ease(t, 1.57, 2.33)
        let w = (252 + 178 * detail) * (0.75 + 0.25 * open)
        return ZStack(alignment: .top) {
            panel("air", scale: scale)
                .offset(x: 94 - 74 * zoom, y: 4)
                .opacity(1 - open)
            pointer(x: 250 + scale * (air.size.width / 2 - 105) - 72 * (1 - approach),
                    y: 4 + 30 * scale + 88 * (1 - approach), click: 2.48)
                .opacity(ease(t, 1.26, 1.62) * (1 - open))
            Image(nsImage: window).resizable().interpolation(.high)
                .frame(width: w, height: w * window.size.height / window.size.width)
                .clipShape(RoundedRectangle(cornerRadius: w * 0.018, style: .continuous))
                .shadow(color: .black.opacity(0.4), radius: 12, y: 7)
                .offset(x: 95 * (1 - open), y: 7 - detail * 62)
                .opacity(open)
        }
    }
}

// The slider has its own fixed timeline. The next action starts after it settles.
// Return the chart and scroll position to rest so the next tab starts in place.
struct GuideMenuAction {
    let trend, selected, inspect, tooltip, enabled, scroll: Double
    let approach, pointer, click: Double

    static func end(_ tab: AppTab) -> Double {
        switch tab {
        case .air: return 6.65
        case .awake: return 3.95
        default: return 5.62
        }
    }

    init(tab: AppTab, seconds: Double) {
        let t = seconds - GuideMenuMotion.duration
        let air = tab == .air
        let awake = tab == .awake
        click = GuideMenuMotion.duration + 0.89
        approach = 1 - ease(t, 0.07, 0.81)
        pointer = ease(t, 0, 0.18) - ease(t, awake ? 1.3 : 3.26, awake ? 1.64 : 3.6)
        selected = air ? ease(t, 0.86, 1.03) - ease(t, 4.56, 4.89) : 0
        trend = air ? ease(t, 0.94, 1.72) - ease(t, 4.06, 4.94) : 0
        inspect = air ? ease(t, 1.79, 2.53) : 0
        tooltip = air ? ease(t, 2.48, 2.68) - ease(t, 3.69, 3.95) : 0
        enabled = awake ? ease(t, 0.89, 1.22) : 0
        let distance: Double = tab == .traffic ? 181 : tab == .quota ? 192 : 0
        scroll = distance * (ease(t, 0.81, 1.94) - ease(t, 2.99, 3.93))
    }
}

// The menu stops at the selected tab. Playback can run in either direction
// and does not send mouse events to the real NSSegmentedControl.
struct GuideMenuMotion {
    static let duration = 1.66
    let from: AppTab
    let position: Double
    let change: Double
    let press: Double
    let pointer: Double
    let approach: Double

    init(from previous: AppTab?, to next: AppTab, seconds: Double) {
        let first = previous ?? next
        from = first
        let t = first == next ? Self.duration : min(Self.duration, max(0, seconds))
        let a = Double(TabLayout.defaults.firstIndex(of: first) ?? 0)
        let b = Double(TabLayout.defaults.firstIndex(of: next) ?? 0)
        position = a + (b - a) * ease(t, 0.45, 1.21)
        change = ease(t, 1.15, 1.43)
        press = ease(t, 0.25, 0.47) - ease(t, 1.18, 1.43)
        pointer = ease(t, 0.02, 0.20) - ease(t, 1.38, Self.duration)
        approach = 1 - ease(t, 0.03, 0.32)
    }
}

// Reproduce the lifted lens over the captured bar. The labels under the lens
// are enlarged about the pointer, not about the center of the control.
private struct GuideMenuSlider: View {
    let motion: GuideMenuMotion
    let width: CGFloat
    private var pitch: CGFloat { (width - 4) / CGFloat(TabLayout.defaults.count) }
    private var center: CGFloat { 2 + (motion.position + 0.5) * pitch }

    private var labels: some View {
        HStack(spacing: 0) {
            ForEach(TabLayout.defaults) { tab in
                Text(tab.title).font(.system(size: 13, weight: .medium)).foregroundStyle(.black)
                    .lineLimit(1).minimumScaleFactor(0.8).frame(width: pitch)
            }
        }
        .frame(width: width, height: 28)
    }

    var body: some View {
        let lift = motion.press
        let w = pitch - 3 + lift * 14
        let h = 24 + lift * 13
        ZStack(alignment: .topLeading) {
            Capsule().fill(Color(white: 0.92)).frame(width: width, height: 28)
                .overlay(Capsule().strokeBorder(.black.opacity(0.10 * lift)))
            labels
            ZStack {
                Capsule().fill(Color(white: 0.81 + lift * 0.10))
                    .overlay(LinearGradient(colors: [.white.opacity(0.84), .white.opacity(0.08),
                        .cyan.opacity(0.08), .white.opacity(0.68)], startPoint: .top, endPoint: .bottom)
                        .clipShape(Capsule()).opacity(lift))
                    .shadow(color: .black.opacity(0.22 * lift), radius: 5, y: 3)
                labels.scaleEffect(1 + 0.11 * lift, anchor: UnitPoint(x: center / width, y: 0.5))
                    .offset(x: width / 2 - center)
                    .frame(width: w, height: h)
                    .clipShape(Capsule())
                Capsule().strokeBorder(LinearGradient(colors: [.white, .black.opacity(0.15),
                    .white, .white.opacity(0.62)], startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 1.2).opacity(lift)
            }
            .frame(width: w, height: h)
            .position(x: center, y: 14)
            Image(systemName: "cursorarrow").font(.system(size: 17, weight: .medium))
                .foregroundStyle(.black).shadow(color: .white, radius: 1)
                .scaleEffect(1 - 0.12 * lift)
                .position(x: center + 8 + 19 * motion.approach, y: 24 + 32 * motion.approach)
                .opacity(motion.pointer)
        }
        .frame(width: width, height: 28)
        .background(Color.white.padding(-3))
    }
}

private struct GuideJump {
    let hover: Int?
    let open: (Int) -> Void
}

// The tour never dispatches a URL. Its rows resolve only into the same
// synthetic tasks that populate the notch, even when the user clicks one.
private struct GuideConversation: View {
    let display: GuideDisplay
    let samples: GuideSamples
    let seconds: Double
    @Environment(\.accessibilityReduceMotion) private var reduced
    @MainActor private final class Selection: ObservableObject {
        @Published var index: Int?
        @Published var returned = false
    }
    @StateObject private var selection = Selection()

    var body: some View {
        let t = seconds
        let automatic = selection.index == nil && !selection.returned
        let show = automatic ? ease(t, 1.94, 2.65) : (selection.index == nil ? 0.0 : 1.0)
        let task = samples.tasks[selection.index ?? 0]
        let jump = GuideJump(hover: automatic && t > 1.12 ? 0 : selection.index) { i in
            withAnimation(reduced ? nil : .easeInOut(duration: 0.45)) { selection.index = i }
        }
        var motion = GuideNotchMotion(seconds: 2.48)
        motion.time += t
        return ZStack {
            GuideMacBook(display: display, samples: samples, motion: motion, airOnly: false, jump: jump)
                .allowsHitTesting(show < 0.1)
            if automatic && !reduced {
                let travel = ease(t, 0.40, 1.31)
                Image(systemName: "cursorarrow").font(.system(size: 18, weight: .medium))
                    .foregroundStyle(.white).shadow(color: .black, radius: 2)
                    .scaleEffect(1 - 0.26 * sin(.pi * ease(t, 1.66, 1.98)))
                    .position(x: 361 - 189 * travel, y: 227 - 86 * travel)
                    .opacity(ease(t, 0.12, 0.42) * (1 - show))
                    .allowsHitTesting(false)
            }
            Color.black.opacity(0.84 * show).allowsHitTesting(false)
            if show > 0 {
                conversation(task)
                    .scaleEffect(0.84 + show * 0.16)
                    .opacity(show)
                    .offset(y: 14 * (1 - show))
                    .transition(.opacity.combined(with: .scale(scale: 0.94)))
            }
        }
        .frame(width: 460, height: 260)
        .onChange(of: seconds < 0.1) { restart in
            if restart { selection.index = nil; selection.returned = false }
        }
    }

    private func conversation(_ task: CodexActivity) -> some View {
        GuideThreadWindow(tasks: samples.tasks, task: task, select: { index in
            selection.index = index
        }, close: {
            withAnimation(reduced ? nil : .easeInOut(duration: 0.32)) {
                selection.returned = true
                selection.index = nil
            }
        })
        .offset(y: -5)
    }
}

// A self-contained window inside the tour. The composer is decorative.
private struct GuideThreadWindow: View {
    let tasks: [CodexActivity]
    let task: CodexActivity
    let select: (Int) -> Void
    let close: () -> Void

    private var back: String { L10n.t("返回任务", "Back to tasks") }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Color.white.opacity(0.09).frame(width: 0.6)
            thread
        }
        .font(.system(size: 10))
        .foregroundStyle(Color.white.opacity(0.94))
        .buttonStyle(.plain)
        .frame(width: 416, height: 212)
        .background(Color(white: 0.095))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white.opacity(0.15)))
        .shadow(color: .black.opacity(0.5), radius: 14, y: 7)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Button(action: close) {
                    Circle().fill(Color(red: 1, green: 0.37, blue: 0.34))
                        .frame(width: 8, height: 8).padding(4).contentShape(Rectangle())
                }
                .padding(-4).accessibilityLabel(back).help(back)
                Circle().fill(Color(red: 1, green: 0.74, blue: 0.18)).frame(width: 8, height: 8)
                Circle().fill(Color(red: 0.16, green: 0.79, blue: 0.25)).frame(width: 8, height: 8)
                Spacer()
                Image(systemName: "sidebar.left").foregroundStyle(.secondary).accessibilityHidden(true)
            }
            .padding(.horizontal, 6).frame(height: 28)
            HStack(spacing: 4) {
                Text("Codex").font(.system(size: 13, weight: .semibold))
                Image(systemName: "chevron.down").font(.system(size: 7)).foregroundStyle(.secondary)
                Spacer()
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            }
            .padding(.horizontal, 5).frame(height: 23)
            Label(L10n.t("新聊天", "New chat"), systemImage: "square.and.pencil")
                .padding(.horizontal, 5).frame(height: 23).accessibilityHidden(true)
            Divider().overlay(.white.opacity(0.05)).padding(.vertical, 3)
            Label("Skylight", systemImage: "folder").font(.system(size: 9)).foregroundStyle(.secondary)
                .padding(.horizontal, 5).frame(height: 18)
            ForEach(tasks.indices, id: \.self) { i in
                let current = tasks[i].id == task.id
                Button { select(i) } label: {
                    Text(verbatim: tasks[i].title ?? "Codex").font(.system(size: 9.5, weight: current ? .medium : .regular))
                        .lineLimit(1).padding(.horizontal, 6)
                        .frame(maxWidth: .infinity, alignment: .leading).frame(height: 20)
                        .background(.white.opacity(current ? 0.12 : 0), in: RoundedRectangle(cornerRadius: 5))
                        .contentShape(Rectangle())
                }
                .accessibilityAddTraits(current ? .isSelected : [])
            }
            Spacer(minLength: 0)
            Button(action: close) {
                Label(back, systemImage: "chevron.left")
                    .foregroundStyle(.white.opacity(0.8)).frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 5).frame(height: 27).contentShape(Rectangle())
            }
        }
        .padding(.horizontal, 6)
        .frame(width: 121)
        .background(Color(white: 0.13))
    }

    private var reply: String {
        if task.completedAt != nil { return L10n.t("版本说明已整理完毕。", "The release notes are ready.") }
        if let wake = task.sleepingUntil {
            return L10n.t("休眠中 · 唤醒时间 ", "Sleeping · Wakes ") + QuotaClock.absolute(wake)
        }
        return task.progress ?? task.step.text
    }

    private var thread: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Text(verbatim: task.title ?? "Codex").font(.system(size: 11, weight: .semibold)).lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 7))
                Spacer(minLength: 2)
                Image(systemName: "square.and.arrow.up").accessibilityHidden(true)
                Image(systemName: "sidebar.right").accessibilityHidden(true)
            }.padding(.horizontal, 11).frame(height: 29)
            Text(verbatim: task.title ?? "Codex")
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(Color(red: 0.11, green: 0.25, blue: 0.45), in: RoundedRectangle(cornerRadius: 11))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.horizontal, 17).padding(.top, 13)
            Text(verbatim: reply)
                .font(.system(size: 11)).lineSpacing(2).lineLimit(3)
                .padding(.horizontal, 18).padding(.top, 16)
            Spacer(minLength: 4)
            VStack(alignment: .leading, spacing: 9) {
                Text(L10n.t("提出后续问题", "Ask a follow-up")).foregroundStyle(.secondary)
                HStack(spacing: 10) {
                    Image(systemName: "plus")
                    Spacer()
                    Image(systemName: "mic")
                    Image(systemName: "arrow.up").font(.system(size: 9, weight: .semibold))
                        .frame(width: 16, height: 16).background(.blue, in: Circle())
                }
            }
            .padding(.horizontal, 11).padding(.vertical, 8)
            .background(Color(white: 0.205), in: RoundedRectangle(cornerRadius: 14))
            .padding(.horizontal, 14).padding(.bottom, 11)
            .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
    }
}
