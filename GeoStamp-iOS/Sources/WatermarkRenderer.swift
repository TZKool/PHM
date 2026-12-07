import UIKit
import CoreGraphics

/// 水印在图片坐标系中的位置与尺寸。
struct Placement {
    var x: CGFloat
    var y: CGFloat
    var width: CGFloat
    var height: CGFloat

    var rect: CGRect { CGRect(x: x, y: y, width: width, height: height) }
}

private func cg(_ f: Float) -> CGFloat { CGFloat(f) }

/// 与安卓端 WatermarkRenderer 同一套几何与样式规则：
/// 模板坐标基于 design.w 的逻辑画布，整体等比缩放，预览与导出所见即所得。
/// 渲染始终发生在 UIGraphicsImageRenderer 上下文里（原点左上、y 向下），与安卓 Canvas 一致。
enum WatermarkRenderer {

    static func placement(template: Template, style: WatermarkStyle, imageWidth: CGFloat, imageHeight: CGFloat) -> Placement {
        let boxWidth = imageWidth * cg(template.widthRatio) * cg(style.scale)
        let boxHeight = boxWidth / cg(template.design.w) * cg(template.design.h)
        let margin = imageWidth * cg(template.margin)
        let baseX: CGFloat
        switch template.anchor {
        case .topLeft, .centerLeft, .bottomLeft: baseX = margin
        case .topCenter, .center, .bottomCenter: baseX = (imageWidth - boxWidth) / 2
        default: baseX = imageWidth - boxWidth - margin
        }
        let baseY: CGFloat
        switch template.anchor {
        case .topLeft, .topCenter, .topRight: baseY = margin
        case .centerLeft, .center, .centerRight: baseY = (imageHeight - boxHeight) / 2
        default: baseY = imageHeight - boxHeight - margin
        }
        return Placement(
            x: baseX + cg(style.offsetX) * imageWidth,
            y: baseY + cg(style.offsetY) * imageHeight,
            width: boxWidth,
            height: boxHeight
        )
    }

    static func draw(context: CGContext, template: Template, data: WatermarkData, style: WatermarkStyle, placement: Placement) {
        let scale = placement.width / cg(template.design.w)
        let padding = cg(template.bg.padding) * scale

        context.saveGState()
        context.clip(to: placement.rect)
        context.setAlpha(cgf(style.opacity))

        drawBackground(context, template: template, placement: placement, scale: scale)

        context.translateBy(x: placement.x + padding, y: placement.y + padding)
        let contentWidth = placement.width - padding * 2
        for element in template.elements {
            drawElement(context, element: element, template: template, data: data, style: style, scale: scale, contentWidth: contentWidth)
        }
        context.restoreGState()
    }

    private static func cgf(_ f: Float) -> CGFloat { CGFloat(f) }

    // MARK: 背景

    private static func drawBackground(_ context: CGContext, template: Template, placement: Placement, scale: CGFloat) {
        let bg = template.bg
        let rect = CGRect(x: 0, y: 0, width: placement.width, height: placement.height)
        if bg.fill != nil || (bg.gradient?.count ?? 0) >= 2 {
            if let fill = bg.fill {
                context.setFillColor(parseColor(fill))
                fillRoundRect(context, rect: rect, radius: cg(bg.radius) * scale)
            }
            if let colors = bg.gradient, colors.count >= 2 {
                if let space = CGColorSpace(name: CGColorSpace.sRGB),
                   let gradient = CGGradient(
                       colorsSpace: space,
                       colors: colors.map { parseColor($0) } as CFArray,
                       locations: nil
                   ) {
                    context.saveGState()
                    clipRoundRect(context, rect: rect, radius: cg(bg.radius) * scale)
                    context.drawLinearGradient(
                        gradient,
                        start: CGPoint(x: 0, y: 0),
                        end: CGPoint(x: 0, y: placement.height),
                        options: []
                    )
                    context.restoreGState()
                }
            }
        }
        if let stroke = bg.stroke, bg.strokeWidth > 0 {
            let inset = cg(bg.strokeWidth) * scale / 2
            let strokeRect = rect.insetBy(dx: inset, dy: inset)
            context.setStrokeColor(parseColor(stroke))
            context.setLineWidth(cg(bg.strokeWidth) * scale)
            strokeRoundRect(context, rect: strokeRect, radius: cg(bg.radius) * scale - inset)
        }
    }

    private static func roundPath(_ rect: CGRect, radius: CGFloat) -> CGPath {
        UIBezierPath(roundedRect: rect, cornerRadius: max(radius, 0)).cgPath
    }

    private static func fillRoundRect(_ context: CGContext, rect: CGRect, radius: CGFloat) {
        if radius > 0 {
            context.addPath(roundPath(rect, radius: radius))
            context.fillPath()
        } else {
            context.fill(rect)
        }
    }

    private static func clipRoundRect(_ context: CGContext, rect: CGRect, radius: CGFloat) {
        if radius > 0 {
            context.addPath(roundPath(rect, radius: radius))
            context.clip()
        } else {
            context.clip(to: rect)
        }
    }

    private static func strokeRoundRect(_ context: CGContext, rect: CGRect, radius: CGFloat) {
        if radius > 0 {
            context.addPath(roundPath(rect, radius: max(radius, 0)))
            context.strokePath()
        } else {
            context.stroke(rect)
        }
    }

    // MARK: 元素

    private static func drawElement(
        _ context: CGContext,
        element: Element,
        template: Template,
        data: WatermarkData,
        style: WatermarkStyle,
        scale: CGFloat,
        contentWidth: CGFloat
    ) {
        switch element.type {
        case "line":
            let w = max(element.w ?? element.size, 1)
            let h = max(element.h ?? element.size, 1)
            let rect = CGRect(x: cgf(element.x) * scale, y: cgf(element.y) * scale,
                              width: cgf(w) * scale, height: cgf(h) * scale)
            context.setFillColor(parseColor(element.color))
            fillRoundRect(context, rect: rect, radius: min(rect.width, rect.height) / 2)
        case "rect":
            let w = element.w ?? 40
            let h = element.h ?? 40
            let rect = CGRect(x: cgf(element.x) * scale, y: cgf(element.y) * scale,
                              width: cgf(w) * scale, height: cgf(h) * scale)
            let radius = cgf(element.radius) * scale
            if let fill = element.fill {
                context.setFillColor(parseColor(fill))
                fillRoundRect(context, rect: rect, radius: radius)
            }
            if let stroke = element.stroke {
                context.setStrokeColor(parseColor(stroke))
                context.setLineWidth(cgf(element.strokeWidth) * scale)
                strokeRoundRect(context, rect: rect, radius: radius)
            }
        case "badge":
            drawBadge(context, element: element, data: data, style: style, scale: scale)
        default:
            drawText(context, element: element, template: template, data: data, style: style, scale: scale, contentWidth: contentWidth)
        }
    }

    private static func drawBadge(_ context: CGContext, element: Element, data: WatermarkData, style: WatermarkStyle, scale: CGFloat) {
        let label = element.text ?? data.resolve(element.field)
        if label.isEmpty { return }
        let textSize = cgf(element.size) * scale * cgf(style.fontScale)
        let font = makeFont(element: element, size: textSize)
        let attrs = textAttributes(element: element, font: font, color: uiColor(element.color), templateShadow: false, textSize: textSize)
        let textWidth = (label as NSString).size(withAttributes: attrs).width
        let padX = cgf(element.paddingX) * scale
        let padY = cgf(element.paddingY) * scale
        let rect = CGRect(
            x: cgf(element.x) * scale, y: cgf(element.y) * scale,
            width: textWidth + padX * 2, height: textSize + padY * 2
        )
        let radius = cgf(element.radius) * scale
        if let fill = element.fill {
            context.setFillColor(parseColor(fill))
            fillRoundRect(context, rect: rect, radius: radius)
        }
        var drawAttrs = attrs
        drawAttrs[.foregroundColor] = uiColor(element.color)
        (label as NSString).draw(at: CGPoint(x: rect.minX + padX, y: rect.minY + padY), withAttributes: drawAttrs)
    }

    private static func drawText(
        _ context: CGContext,
        element: Element,
        template: Template,
        data: WatermarkData,
        style: WatermarkStyle,
        scale: CGFloat,
        contentWidth: CGFloat
    ) {
        let value = element.text ?? data.resolve(element.field)
        if value.isEmpty { return }

        var textSize = cgf(element.size) * scale * cgf(style.fontScale)
        let boxX = cgf(element.x) * scale
        let boxTop = cgf(element.y) * scale
        let explicitWidth: CGFloat? = element.w.map { cgf($0) }
        let boxWidth = explicitWidth ?? (contentWidth / scale - cg(element.x))
        let maxWidth = max(boxWidth * scale, 40)

        var font = makeFont(element: element, size: textSize)
        var lines = wrap(value, font: font, maxWidth: maxWidth, maxLines: element.maxLines)
        if element.autoShrink {
            var guardCount = 0
            while lines.count > element.maxLines && guardCount < 10 {
                textSize *= 0.92
                font = makeFont(element: element, size: textSize)
                lines = wrap(value, font: font, maxWidth: maxWidth, maxLines: element.maxLines)
                guardCount += 1
            }
        }

        let shadow = template.shadow
        let lineHeight = textSize * 1.22
        for (index, line) in lines.enumerated() {
            let attrs = textAttributes(element: element, font: font, color: uiColor(element.color), templateShadow: shadow, textSize: textSize)
            let lineWidth = (line as NSString).size(withAttributes: attrs).width
            let x: CGFloat
            switch element.align {
            case "center": x = boxX + (maxWidth - lineWidth) / 2
            case "right": x = boxX + maxWidth - lineWidth
            default: x = boxX
            }
            // 与安卓端一致：baseline = boxTop + 0.82*size + index*lineHeight
            let baseline = boxTop + textSize * 0.82 + CGFloat(index) * lineHeight
            (line as NSString).draw(at: CGPoint(x: x, y: baseline - font.ascender), withAttributes: attrs)
        }
    }

    private static func makeFont(element: Element, size: CGFloat) -> UIFont {
        let weight: UIFont.Weight = element.weight >= 600 ? .bold : .regular
        if element.mono {
            return UIFont.monospacedSystemFont(ofSize: size, weight: weight)
        }
        return UIFont.systemFont(ofSize: size, weight: weight)
    }

    private static func textAttributes(element: Element, font: UIFont, color: UIColor, templateShadow: Bool, textSize: CGFloat) -> [NSAttributedString.Key: Any] {
        var attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        if element.letterSpacing != 0 {
            attrs[.kern] = cgf(element.letterSpacing)
        }
        if templateShadow {
            attrs[.shadow] = {
                let s = NSShadow()
                s.shadowColor = UIColor(white: 0, alpha: 0.55)
                s.shadowOffset = CGSize(width: 0, height: textSize * 0.02 + 1)
                s.shadowBlurRadius = textSize * 0.06 + 1
                return s
            }()
        }
        return attrs
    }

    /// 中英混排的简单折行：优先在空格处断，超宽才逐字断开；最多 maxLines 行。
    private static func wrap(_ text: String, font: UIFont, maxWidth: CGFloat, maxLines: Int) -> [String] {
        if text.isEmpty { return [] }
        let attrs: [NSAttributedString.Key: Any] = [.font: font]
        if (text as NSString).size(withAttributes: attrs).width <= maxWidth {
            return [text]
        }
        var result: [String] = []
        var current = ""
        for ch in text {
            current.append(ch)
            if (current as NSString).size(withAttributes: attrs).width > maxWidth {
                if ch == " " || ch == "·" || ch == "，" || ch == "," {
                    result.append(current.trimmingCharacters(in: .whitespaces))
                    current = ""
                } else {
                    let cut = current.count - 1
                    if cut > 0 {
                        let idx = current.index(current.startIndex, offsetBy: cut)
                        result.append(String(current[..<idx]))
                        current = String(current[idx...])
                    }
                }
                if result.count >= maxLines { break }
            }
        }
        if result.count < maxLines && !current.isEmpty {
            result.append(current.trimmingCharacters(in: .whitespaces))
        }
        return Array(result.prefix(maxLines))
    }

    /// 只渲染水印层（透明背景，尺寸与预览图一致），供实时预览叠加。
    static func renderWatermarkOnly(template: Template, data: WatermarkData, style: WatermarkStyle, imageSize: CGSize) -> UIImage? {
        guard imageSize.width > 0, imageSize.height > 0 else { return nil }
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        fmt.opaque = false
        return UIGraphicsImageRenderer(size: imageSize, format: fmt).image { ctx in
            let placement = placement(template: template, style: style, imageWidth: imageSize.width, imageHeight: imageSize.height)
            draw(context: ctx.cgContext, template: template, data: data, style: style, placement: placement)
        }
    }

    /// 文字属性必须用 UIColor：UIKit 文本绘制会向颜色对象发消息，
    /// 直接塞 CGColor（CF 类型）会抛 `-[__NSCFType set]: unrecognized selector` 崩溃。
    static func uiColor(_ raw: String) -> UIColor {
        UIColor(cgColor: parseColor(raw))
    }

    static func parseColor(_ raw: String) -> CGColor {
        func comp(_ hex: String) -> CGColor? {
            let s = hex.trimmingCharacters(in: .whitespaces)
            guard s.hasPrefix("#") else { return nil }
            let body = String(s.dropFirst())
            if body.count == 6 {
                let v = UInt64(body, radix: 16) ?? 0
                return CGColor(srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
            }
            if body.count == 8 {
                let v = UInt64(body, radix: 16) ?? 0
                // 安卓顺序 #AARRGGBB：前两位是透明度
                return CGColor(srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: CGFloat((v >> 24) & 0xFF) / 255)
            }
            return nil
        }
        return comp(raw) ?? CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
    }
}
