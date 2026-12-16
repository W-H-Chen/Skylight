import AppKit
import CoreImage
import ScreenCaptureKit
import SwiftUI

struct NotchRefractionRegion {
    static let padding: CGFloat = 48

    let screenFrame: CGRect
    let displayID: CGDirectDisplayID
    let surface: CGRect
    let scale: CGFloat

    var sourceRect: CGRect {
        let padding = Self.padding
        return CGRect(x: surface.minX - screenFrame.minX - padding,
                      y: screenFrame.maxY - surface.maxY,
                      width: surface.width + 2 * padding, height: surface.height + padding)
    }

    init?(screen: NSScreen, surface: CGRect) {
        guard let display = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            return nil
        }
        screenFrame = screen.frame
        displayID = display.uint32Value
        scale = screen.backingScaleFactor
        self.surface = surface
        guard CGRect(origin: .zero, size: screenFrame.size).contains(sourceRect) else { return nil }
    }
}

struct LiquidGlassParameters: Equatable {
    var darkening: Double
    var blur: Double
}

actor NotchGlassRenderer {
    private let context = CIContext(options: [
        .cacheIntermediates: false,
        .workingColorSpace: CGColorSpaceCreateDeviceRGB()
    ])
    private let kernel = (try? CIKernel.kernels(withMetalString: """
        float rayOffset(float slope, float sine, float index, float thickness, float maxShift) {
            float transmittedSine = clamp(sine / index, -0.985, 0.985);
            float transmittedTangent = transmittedSine / sqrt(max(0.001, 1.0 - transmittedSine * transmittedSine));
            return clamp(thickness * (slope - transmittedTangent), -maxShift, maxShift);
        }

        [[stitchable]] float4 refractGlass(coreimage::sampler interiorImg, coreimage::sampler rimImg, float width, float height,
                                 float padding, float shoulder, float radius,
                                 float darkening, float blurAmount, coreimage::destination dest) {
            float2 p = dest.coord();
            float2 fromCenter = p - float2(width, height) * 0.5;
            float x = fromCenter.x;
            float ax = abs(x);
            float halfInnerW = width * 0.5 - shoulder;
            float fromTop = height - p.y;

            // Signed distance inward from the rounded-bottom body.
            float2 corner = float2(ax - (halfInnerW - radius), radius - p.y);
            float2 outside = max(corner, float2(0.0));
            float outLen = length(outside);
            float bodyDepth = radius - outLen - min(max(corner.x, corner.y), 0.0);
            float2 interiorDir = (corner.x > corner.y) ? float2(sign(x), 0.0) : float2(0.0, -1.0);
            float2 bodyDir = (outLen > 0.0001) ? (float2(outside.x * sign(x), -outside.y) / outLen) : interiorDir;

            // C1-continuous concave top-shoulder SDF so top corners form one seamless silhouette.
            float2 toShoulder = float2(width * 0.5 - ax, shoulder - fromTop);
            float scLen = length(toShoulder);
            float shoulderDepth = scLen - shoulder;
            float2 shoulderDir = float2(toShoulder.x * sign(x), -toShoulder.y) / max(0.0001, scLen);
            float inShoulder = (fromTop < shoulder && ax > halfInnerW - 44.0) ? 1.0 : 0.0;

            float depth = max(0.0, mix(bodyDepth, shoulderDepth, inShoulder));
            float2 edgeDir = normalize(mix(bodyDir, shoulderDir, inShoulder));

            // Smoothly fade edge optics into the top screen bezel.
            float topBezelFade = smoothstep(0.0, max(1.0, shoulder * 1.9), fromTop);

            // Sculpted 3D Liquid Glass bevel along the outer 19-25pt lip (calm interior, crisp curved rim).
            float lowerWeight = smoothstep(0.15, 0.85, -edgeDir.y);
            float bevelWidth = mix(19.0, 25.0, lowerWeight);
            float t = clamp(depth / bevelWidth, 0.0, 1.0);
            float u = (1.0 - t) * topBezelFade;
            float uCurved = pow(max(0.0001, u), 1.42);
            float domeSlope = uCurved / sqrt(max(0.065, 1.0 - uCurved * uCurved));

            float2 broadCurve = (fromCenter / (float2(width, height) * 0.5)) * float2(0.05, 0.07) * topBezelFade;
            float2 surfaceSlope = broadCurve + edgeDir * domeSlope * mix(0.72, 1.02, lowerWeight);
            float slope = length(surfaceSlope);
            float2 direction = surfaceSlope / max(0.0001, slope);
            float sine = slope / sqrt(1.0 + slope * slope);

            float2 origin = p + float2(padding);
            float thickness = mix(24.0, 32.0, lowerWeight);
            float maxShift = padding - 3.0;
            float dispersion = mix(0.036, 0.068, lowerWeight) * pow(max(0.0001, u), 1.55);

            float2 redPos = origin + direction * rayOffset(slope, sine, 1.52 - dispersion, thickness, maxShift);
            float2 greenPos = origin + direction * rayOffset(slope, sine, 1.52, thickness, maxShift);
            float2 bluePos = origin + direction * rayOffset(slope, sine, 1.52 + dispersion, thickness, maxShift);

            float3 coreDispersed = float3(
                interiorImg.sample(interiorImg.transform(redPos)).r,
                interiorImg.sample(interiorImg.transform(greenPos)).g,
                interiorImg.sample(interiorImg.transform(bluePos)).b
            );
            float3 lipDispersed = float3(
                rimImg.sample(rimImg.transform(redPos)).r,
                rimImg.sample(rimImg.transform(greenPos)).g,
                rimImg.sample(rimImg.transform(bluePos)).b
            );

            // At 50% blur (Apple Liquid Glass), the outer curved bevel retains glossier refracted detail;
            // at 0% blur it uses light subpixel anti-aliasing on steep rim rays; at 100% both are frosted.
            float lipGloss = mix(0.20, 0.80, smoothstep(0.0, 0.35, blurAmount) * (1.0 - 0.55 * blurAmount));
            float lipBlend = smoothstep(0.32, 0.94, u) * lipGloss;
            float3 transmitted = mix(coreDispersed, lipDispersed, lipBlend);

            // Subtle vibrancy boost on chromatic colors only (leaves neutral white/gray 100% unchanged).
            float luma = dot(transmitted, float3(0.2126, 0.7152, 0.0722));
            transmitted = clamp(mix(float3(luma), transmitted, 1.08 + 0.14 * blurAmount), 0.0, 1.0);

            // Strictly uniform background darkening across the entire surface (0% = untouched, 100% = solid black).
            // Ensures uniform backgrounds have 100% identical color from center to bottom edge.
            float3 color = transmitted * (1.0 - darkening);

            // Scene-driven 3D Fresnel crystal rim: reflects real surrounding light & color only.
            // Never draws an artificial white plastic outline over dark backgrounds.
            float2 envPos = origin + edgeDir * min(11.0, maxShift);
            float3 envColor = rimImg.sample(rimImg.transform(envPos)).rgb;
            float envLuma = max(luma, dot(envColor, float3(0.2126, 0.7152, 0.0722)));
            float lightPresence = smoothstep(0.08, 0.52, envLuma);

            float diagTopLeft = max(0.0, dot(edgeDir, float2(-0.74, 0.67)));
            float diagBottomRight = max(0.0, dot(edgeDir, float2(0.72, -0.69)));
            float rimLight = 0.18 + 0.44 * diagTopLeft + 0.38 * diagBottomRight;
            float outerSpec = (1.0 - smoothstep(0.0, 1.45, depth)) * topBezelFade;
            float innerDepth = smoothstep(1.2, 2.4, depth) * (1.0 - smoothstep(2.6, 5.2, depth)) * topBezelFade;

            color *= (1.0 - 0.035 * innerDepth * lightPresence * (1.0 - darkening));
            float3 specColor = clamp(mix(envColor, float3(envLuma), 0.22) * 1.10, 0.0, 1.0);
            float specAlpha = clamp(outerSpec * rimLight * lightPresence * (1.0 - 0.45 * darkening), 0.0, 0.50);
            color = mix(color, specColor, specAlpha);

            return float4(color, 1.0);
        }
        """))?.first

    func pixelSignature(_ image: CGImage) -> UInt64 {
        guard let data = image.dataProvider?.data else { return 0 }
        let length = CFDataGetLength(data)
        guard length > 0, let ptr = CFDataGetBytePtr(data) else { return 0 }
        // Fast strided FNV-1a 64-bit hash over the pixel buffer off the main actor (no CFData retained).
        var hash: UInt64 = 14695981039346656037
        let strideBytes = max(1, length / 4096)
        var i = 0
        while i < length {
            hash ^= UInt64(ptr[i])
            hash &*= 1099511628211
            i += strideBytes
        }
        hash ^= UInt64(length)
        hash &*= 1099511628211
        return hash
    }

    func render(_ background: CGImage, size: CGSize, outputScale: CGFloat,
                parameters: LiquidGlassParameters) -> CGImage? {
        let padding = NotchRefractionRegion.padding
        let source = CIImage(cgImage: background).transformed(by: CGAffineTransform(
            scaleX: (size.width + 2 * padding) / CGFloat(background.width),
            y: (size.height + padding) / CGFloat(background.height)
        )).clampedToExtent()
        let bounds = CGRect(origin: .zero, size: size)
        let sampleBounds = CGRect(x: 0, y: 0, width: size.width + 2 * padding, height: size.height + padding)

        let clampedBlur = min(1.0, max(0.0, parameters.blur))
        let clampedDark = min(1.0, max(0.0, parameters.darkening))
        // 0% -> 0pt (sharp), 50% -> ~8.5pt interior / ~2.2pt glossy rim (Image 3), 100% -> 22pt / 12pt frosted (Image 4)
        let interiorSigma = 22.0 * pow(clampedBlur, 1.37)
        let rimSigma = 12.0 * pow(clampedBlur, 2.42)

        let interiorImg = interiorSigma > 0.05 ? source.applyingGaussianBlur(sigma: interiorSigma) : source
        let rimImg = source.applyingGaussianBlur(sigma: max(0.45, rimSigma))

        // Older GPUs without Metal dynamic libraries use a frosted glass fallback.
        let result = kernel?.apply(
            extent: bounds,
            roiCallback: { _, _ in sampleBounds },
            arguments: [interiorImg, rimImg, size.width, size.height, padding,
                        NotchGeometry.shoulder, NotchGeometry.liquidCorner,
                        clampedDark, clampedBlur]
        ) ?? interiorImg.transformed(by: CGAffineTransform(translationX: -padding, y: -padding))
            .cropped(to: bounds).applyingFilter("CIExposureAdjust", parameters: ["inputEV": -2 * clampedDark])
        let scaled = result.transformed(by: CGAffineTransform(scaleX: outputScale, y: outputScale))
        return context.createCGImage(scaled, from: scaled.extent)
    }
}

@MainActor
final class NotchRefractionFrames: ObservableObject {
    @Published private(set) var picture: CGImage?
    private let renderer = NotchGlassRenderer()
    private var generation = 0
    private var captureBlocked = false
    private var lastRetryToken = -1
    private var lastCapture: CGImage?
    private var currentParameters = LiquidGlassParameters(darkening: 0.70, blur: 0.10)
    private var rerenderGeneration = 0
    private var rerenderTask: Task<Void, Never>?

    func updateParameters(_ parameters: LiquidGlassParameters, region: NotchRefractionRegion?) {
        guard parameters != currentParameters else { return }
        currentParameters = parameters
        guard let capture = lastCapture, let region else { return }
        rerenderTask?.cancel()
        rerenderGeneration += 1
        let ticket = rerenderGeneration
        let activeGen = generation
        rerenderTask = Task {
            let rendered = await renderer.render(capture, size: region.surface.size,
                                                 outputScale: region.scale, parameters: parameters)
            guard !Task.isCancelled, activeGen == self.generation, ticket == self.rerenderGeneration else { return }
            self.picture = rendered
        }
    }

    func update(active: Bool, region: NotchRefractionRegion?, excludedWindowNumber: Int?,
                parameters: LiquidGlassParameters, retryToken: Int) async {
        if retryToken != lastRetryToken {
            lastRetryToken = retryToken
            captureBlocked = false
        }
        currentParameters = parameters
        generation += 1
        let current = generation
        if !active {
            picture = nil
            lastCapture = nil
            return
        }
        guard #available(macOS 14, *), !captureBlocked, let region, CGPreflightScreenCaptureAccess() else {
            picture = nil
            lastCapture = nil
            return
        }
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
            guard !Task.isCancelled, current == generation,
                  let display = content.displays.first(where: { $0.displayID == region.displayID })
            else { return }
            let pid = ProcessInfo.processInfo.processIdentifier
            let excludedWindows = content.windows.filter { window in
                if let excludedWindowNumber, Int(window.windowID) == excludedWindowNumber {
                    return true
                }
                return window.owningApplication?.processID == pid && window.windowLayer > 0
            }
            let filter = SCContentFilter(display: display, excludingWindows: excludedWindows)
            let configuration = SCStreamConfiguration()
            configuration.sourceRect = region.sourceRect
            configuration.width = Int((region.sourceRect.width * region.scale).rounded(.up))
            configuration.height = Int((region.sourceRect.height * region.scale).rounded(.up))
            configuration.showsCursor = false
            configuration.capturesAudio = false
            var identical = 0
            var lastSignature: UInt64?
            var consecutiveErrors = 0
            while !Task.isCancelled, current == generation {
                let capture: CGImage
                do {
                    capture = try await SCScreenshotManager.captureImage(contentFilter: filter,
                                                                         configuration: configuration)
                    consecutiveErrors = 0
                } catch {
                    if Task.isCancelled || current != generation { return }
                    consecutiveErrors += 1
                    if !CGPreflightScreenCaptureAccess() || consecutiveErrors >= 3 {
                        throw error
                    }
                    try await Task.sleep(for: .milliseconds(500))
                    continue
                }
                guard !Task.isCancelled, current == generation else { return }
                let sig = await renderer.pixelSignature(capture)
                guard !Task.isCancelled, current == generation else { return }
                if let lastSignature, sig == lastSignature, sig != 0, picture != nil {
                    identical = min(identical + 1, 6)
                    try await Task.sleep(for: .milliseconds(identical >= 3 ? 320 : 120))
                    continue
                }
                identical = 0
                lastSignature = sig
                lastCapture = capture
                let params = currentParameters
                let rendered = await renderer.render(capture, size: region.surface.size,
                                                     outputScale: region.scale, parameters: params)
                guard !Task.isCancelled, current == generation else { return }
                picture = rendered
                let saving = ProcessInfo.processInfo.isLowPowerModeEnabled
                try await Task.sleep(for: .milliseconds(saving ? 160 : 80))
            }
        } catch {
            if current == generation && !Task.isCancelled {
                lastCapture = nil
                picture = nil
                captureBlocked = true
            }
        }
    }
}
