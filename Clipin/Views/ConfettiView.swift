import AppKit
import SwiftUI

/// 授权完成撒花。CAEmitterLayer 一次爆发，1.2s 后自动停止，
/// 减少动态效果时由调用方跳过，不在这里判断。
final class ConfettiNSView: NSView {
    private let emitter = CAEmitterLayer()

    override func layout() {
        super.layout()
        emitter.frame = bounds
        emitter.emitterPosition = CGPoint(x: bounds.midX, y: bounds.midY)
        emitter.emitterSize = bounds.size
    }

    func burst() {
        wantsLayer = true
        if emitter.superlayer == nil {
            layer?.addSublayer(emitter)
        }
        // 上一次爆发结束时把 birthRate 归零；重新授权时必须复位，否则第二次撒花静默。
        emitter.birthRate = 1
        emitter.emitterShape = .rectangle
        emitter.renderMode = .additive

        let colors: [NSColor] = [.systemBlue, .systemGreen, .systemPink, .systemOrange, .systemPurple]
        emitter.emitterCells = colors.map { color in
            let cell = CAEmitterCell()
            cell.contents = Self.particleImage(color: color)
            cell.birthRate = 120
            cell.lifetime = 1.2
            cell.velocity = 180
            cell.velocityRange = 80
            cell.emissionRange = .pi * 2
            cell.scale = 0.5
            cell.scaleRange = 0.2
            cell.spin = 3
            cell.spinRange = 2
            cell.alphaSpeed = -1.2
            return cell
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            self?.emitter.birthRate = 0
        }
    }

    private static func particleImage(color: NSColor) -> CGImage? {
        let size = NSSize(width: 8, height: 8)
        let image = NSImage(size: size)
        image.lockFocus()
        color.setFill()
        NSBezierPath(ovalIn: NSRect(origin: .zero, size: size)).fill()
        image.unlockFocus()
        return image.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }
}

/// token 驱动：SwiftUI 会重复调用 updateNSView，靠 token 去重保证一次授权只爆一次。
struct ConfettiView: NSViewRepresentable {
    var burstToken: Int

    func makeNSView(context: Context) -> ConfettiNSView {
        ConfettiNSView()
    }

    func updateNSView(_ nsView: ConfettiNSView, context: Context) {
        guard context.coordinator.lastToken != burstToken else { return }
        context.coordinator.lastToken = burstToken
        if burstToken > 0 { nsView.burst() }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var lastToken = 0
    }
}
