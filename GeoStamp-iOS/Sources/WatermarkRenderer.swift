import UIKit
import CoreGraphics
import CoreText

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

    /// 勾选但模板里没有对应元素的内容项，追加为水印底部的额外行。
    struct ExtraLine {
        let field: String
        let text: String
    }

    static func extraLines(template: Template, data: WatermarkData) -> [ExtraLine] {
        let used = Set(template.elements.compactMap { $0.field })
        var out: [ExtraLine] = []
        for item in ContentItem.all {
            if data.style.hiddenKeys.contains(item.id) { continue }
            // 模板已经展示过这一项（含经纬度合体写法）就不重复追加
            let shown = item.fields.contains { used.contains($0) }
                || ((item.id == "latitude" || item.id == "longitude") && used.contains("coords"))
            if shown { continue }
            for f in item.fields {
                let text = data.resolve(f)
                if !text.isEmpty {
                    out.append(ExtraLine(field: f, text: text))
                    break
                }
            }
        }
        return out
    }

    static func extraHeightDesign(template: Template, lines: Int) -> CGFloat {
        guard lines > 0 else { return 0 }
        let base = cg(template.design.w) * 0.030
        return base * 0.55 + CGFloat(lines) * base * 1.35
    }

    static func customLineCount(style: WatermarkStyle) -> Int {
        style.customLines.filter { !$0.isEmpty }.count
    }

    /// 带额外行的定位（预览、选中框、导出共用，保证三者一致）。
    static func placement(template: Template, style: WatermarkStyle, data: WatermarkData, imageWidth: CGFloat, imageHeight: CGFloat) -> Placement {
        let lines = extraLines(template: template, data: data).count + customLineCount(style: style)
        return placement(
            template: template, style: style,
            imageWidth: imageWidth, imageHeight: imageHeight,
            extraDesignHeight: extraHeightDesign(template: template, lines: lines)
        )
    }

    static func placement(template: Template, style: WatermarkStyle, imageWidth: CGFloat, imageHeight: CGFloat, extraDesignHeight: CGFloat = 0) -> Placement {
        let margin = imageWidth * cg(template.margin)
        // 水印尺寸严格按图片宽度等比缩放：同一模板在 1080 预览与 4096 导出上相对大小一致。
        // 再用安全边距与半屏高度兜底，避免极端宽高比时溢出画面。
        let ratio = min(max(cg(template.widthRatio), 0.2), 0.98)
        var boxWidth = imageWidth * ratio * cg(style.scale)
        boxWidth = min(boxWidth, max(imageWidth - margin * 2, imageWidth * 0.2))
        var boxHeight = boxWidth / cg(template.design.w) * (cg(template.design.h) + extraDesignHeight)
        boxHeight = min(boxHeight, imageHeight * 0.6)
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

        // 先平移到水印原点再画背景：否则 fill/gradient/stroke 会落在图片左上角并被 clip 裁掉
        context.translateBy(x: placement.x, y: placement.y)
        drawBackground(context, template: template, placement: placement, scale: scale)
        context.translateBy(x: padding, y: padding)
        let contentWidth = placement.width - padding * 2
        // 未勾选的内容行不再占位：后续元素整体上移收拢，勾选变化立即可见
        var shiftY: CGFloat = 0
        for element in template.elements {
            if !data.isVisible(element.field) {
                if element.type == "text" {
                    shiftY += cgf(element.size) * 1.35
                }
                continue
            }
            drawElement(context, element: element, template: template, data: data, style: style, scale: scale, contentWidth: contentWidth, shiftY: shiftY)
        }

        // 勾选但模板没有对应元素的内容：按顺序追加在模板内容下方
        let extras = extraLines(template: template, data: data)
        if !extras.isEmpty {
            let base = cg(template.design.w) * 0.030
            let color = extraTextColor(template: template)
            var y = cg(template.design.h) - shiftY + base * 0.55
            for line in extras {
                let el = Element(
                    type: "text", field: nil, text: line.text,
                    x: 0, y: Float(y),
                    w: Float(cg(template.design.w) - cg(template.bg.padding) * 2),
                    size: Float(base * 0.9), color: color, weight: 400,
                    align: "left", maxLines: 1, autoShrink: true
                )
                drawElement(context, element: el, template: template, data: data, style: style, scale: scale, contentWidth: contentWidth)
                y += base * 1.35
            }
        }
        // 用户自定义行：接在自动追加行之后
        if !style.customLines.isEmpty {
            let base = cg(template.design.w) * 0.030
            let color = extraTextColor(template: template)
            var y = cg(template.design.h) - shiftY + base * 0.55 + CGFloat(extras.count) * base * 1.35
            for line in style.customLines where !line.isEmpty {
                let el = Element(
                    type: "text", field: nil, text: line,
                    x: 0, y: Float(y),
                    w: Float(cg(template.design.w) - cg(template.bg.padding) * 2),
                    size: Float(base * 0.9), color: color, weight: 400,
                    align: "left", maxLines: 1, autoShrink: true
                )
                drawElement(context, element: el, template: template, data: data, style: style, scale: scale, contentWidth: contentWidth)
                y += base * 1.35
            }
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
        contentWidth: CGFloat,
        shiftY: CGFloat = 0
    ) {
        switch element.type {
        case "line":
            let w = max(element.w ?? element.size, 1)
            let h = max(element.h ?? element.size, 1)
            let rect = CGRect(x: cgf(element.x) * scale, y: (cgf(element.y) - shiftY) * scale,
                              width: cgf(w) * scale, height: cgf(h) * scale)
            context.setFillColor(parseColor(element.color))
            fillRoundRect(context, rect: rect, radius: min(rect.width, rect.height) / 2)
        case "rect":
            let w = element.w ?? 40
            let h = element.h ?? 40
            let rect = CGRect(x: cgf(element.x) * scale, y: (cgf(element.y) - shiftY) * scale,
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
            drawBadge(context, element: element, data: data, style: style, scale: scale, shiftY: shiftY)
        default:
            drawText(context, element: element, template: template, data: data, style: style, scale: scale, contentWidth: contentWidth, shiftY: shiftY)
        }
    }

private static func drawBadge(_ context: CGContext, element: Element, data: WatermarkData, style: WatermarkStyle, scale: CGFloat, shiftY: CGFloat = 0) {
        let label = element.text ?? data.resolve(element.field)
        if label.isEmpty { return }
        let textSize = cgf(element.size) * scale * cgf(style.fontScale)
        let font = makeFont(element: element, size: textSize)
        let attrs = makeAttrs(element: element, font: font, color: uiColor(element.color))
        let textWidth = measure(label, attrs: attrs)
        let padX = cgf(element.paddingX) * scale
        let padY = cgf(element.paddingY) * scale
        let rect = CGRect(
            x: cgf(element.x) * scale, y: (cgf(element.y) - shiftY) * scale,
            width: textWidth + padX * 2, height: textSize + padY * 2
        )
        let radius = cgf(element.radius) * scale
        if let fill = element.fill {
            context.setFillColor(parseColor(fill))
            fillRoundRect(context, rect: rect, radius: radius)
        }
        drawCoreText(
            label, attrs: attrs,
            baseline: CGPoint(x: rect.minX + padX, y: rect.minY + padY + textSize * 0.82),
            shadow: nil, context: context
        )
    }

    private static func drawText(
        _ context: CGContext,
        element: Element,
        template: Template,
        data: WatermarkData,
        style: WatermarkStyle,
        scale: CGFloat,
        contentWidth: CGFloat,
        shiftY: CGFloat = 0
    ) {
        let value = element.text ?? data.resolve(element.field)
        if value.isEmpty { return }

        var textSize = cgf(element.size) * scale * cgf(style.fontScale)
        let boxX = cgf(element.x) * scale
        let boxTop = (cgf(element.y) - shiftY) * scale
        let explicitWidth: CGFloat? = element.w.map { cgf($0) }
        // 可用宽度按内容区裁一刀：模板里若把文字框写超出内边距，字会被面板 clip 切掉尾巴
        let available = contentWidth / scale - cg(element.x)
        let boxWidth = min(explicitWidth ?? available, available)
        let maxWidth = max(boxWidth * scale, 40)

        let maxLines = max(element.maxLines, 1)
        var font = makeFont(element: element, size: textSize)
        var attrs = makeAttrs(element: element, font: font, color: uiColor(element.color))
        var lines: [String]

        if maxLines == 1 {
            // 单行字段（时间、日期、经纬度）绝不折行截字：超宽就缩字号，和安卓端一致
            if element.autoShrink {
                var guardCount = 0
                while measure(value, attrs: attrs) > maxWidth && guardCount < 14 {
                    textSize *= 0.92
                    font = makeFont(element: element, size: textSize)
                    attrs = makeAttrs(element: element, font: font, color: uiColor(element.color))
                    guardCount += 1
                }
            }
            lines = [value]
        } else {
            lines = wrap(value, attrs: attrs, maxWidth: maxWidth, maxLines: maxLines)
            if element.autoShrink {
                var guardCount = 0
                while lines.count > maxLines && guardCount < 10 {
                    textSize *= 0.92
                    font = makeFont(element: element, size: textSize)
                    attrs = makeAttrs(element: element, font: font, color: uiColor(element.color))
                    lines = wrap(value, attrs: attrs, maxWidth: maxWidth, maxLines: maxLines)
                    guardCount += 1
                }
            }
        }

        let shadowSpec: (offset: CGSize, blur: CGFloat, color: CGColor)? = template.shadow
            ? (CGSize(width: 0, height: textSize * 0.02 + 1), textSize * 0.06 + 1, UIColor(white: 0, alpha: 0.55).cgColor)
            : nil
        let lineHeight = textSize * 1.22

        for (index, line) in lines.enumerated() {
            let lineWidth = measure(line, attrs: attrs)
            let x: CGFloat
            switch element.align {
            case "center": x = boxX + (maxWidth - lineWidth) / 2
            case "right": x = boxX + maxWidth - lineWidth
            default: x = boxX
            }
            // 与安卓端一致：baseline = boxTop + 0.82*size + index*lineHeight
            let baseline = boxTop + textSize * 0.82 + CGFloat(index) * lineHeight
            drawCoreText(
                line, attrs: attrs,
                baseline: CGPoint(x: x, y: baseline),
                shadow: shadowSpec, context: context
            )
        }
    }

    private static func makeFont(element: Element, size: CGFloat) -> UIFont {
        let weight: UIFont.Weight = element.weight >= 600 ? .bold : .regular
        if element.mono {
            return UIFont.monospacedSystemFont(ofSize: size, weight: weight)
        }
        return UIFont.systemFont(ofSize: size, weight: weight)
    }

    private static func makeAttrs(element: Element, font: UIFont, color: UIColor) -> [NSAttributedString.Key: Any] {
        var attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        if element.letterSpacing != 0 {
            attrs[.kern] = cgf(element.letterSpacing)
        }
        return attrs
    }

    /// 用 CoreText 量宽：线程安全，可在后台渲染。
    private static func measure(_ text: String, attrs: [NSAttributedString.Key: Any]) -> CGFloat {
        guard !text.isEmpty else { return 0 }
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs))
        var ascent: CGFloat = 0
        var descent: CGFloat = 0
        var leading: CGFloat = 0
        let width = CTLineGetTypographicBounds(line, &ascent, &descent, &leading)
        return CGFloat(width)
    }

    /// 用 CoreText 画一行文字：UIKit 的 `NSString.draw` 只能主线程，
    /// 后台渲染会静默丢字（只剩背景）。CoreText 线程安全，预览/缩略图/导出共用。
    private static func drawCoreText(
        _ text: String,
        attrs: [NSAttributedString.Key: Any],
        baseline: CGPoint,
        shadow: (offset: CGSize, blur: CGFloat, color: CGColor)?,
        context: CGContext
    ) {
        guard !text.isEmpty else { return }
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs))
        context.saveGState()
        if let shadow = shadow {
            context.setShadow(offset: shadow.offset, blur: shadow.blur, color: shadow.color)
        }
        context.textMatrix = .identity
        context.translateBy(x: baseline.x, y: baseline.y)
        // UIKit 画布 y 向下，CoreText 需要 y 向上：翻转后按基线绘制
        context.scaleBy(x: 1, y: -1)
        CTLineDraw(line, context)
        context.restoreGState()
    }

    /// 中英混排的简单折行：优先在空格处断，超宽才逐字断开；最多 maxLines 行。
    private static func wrap(_ text: String, attrs: [NSAttributedString.Key: Any], maxWidth: CGFloat, maxLines: Int) -> [String] {
        if text.isEmpty { return [] }
        if measure(text, attrs: attrs) <= maxWidth {
            return [text]
        }
        var result: [String] = []
        var current = ""
        for ch in text {
            current.append(ch)
            if measure(current, attrs: attrs) > maxWidth {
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
            let placement = placement(template: template, style: style, data: data, imageWidth: imageSize.width, imageHeight: imageSize.height)
            draw(context: ctx.cgContext, template: template, data: data, style: style, placement: placement)
        }
    }

    /// 文字属性必须用 UIColor：UIKit 文本绘制会向颜色对象发消息，
    /// 直接塞 CGColor（CF 类型）会抛 `-[__NSCFType set]: unrecognized selector` 崩溃。
    static func uiColor(_ raw: String) -> UIColor {
        UIColor(cgColor: parseColor(raw))
    }

    /// 额外行文字颜色：浅色卡片模板用深色字，深色模板用浅色字。
    static func extraTextColor(template: Template) -> String {
        if let fill = template.bg.fill {
            let comps = UIColor(cgColor: parseColor(fill)).cgColor.components ?? []
            if comps.count >= 3 {
                let lum = 0.299 * comps[0] + 0.587 * comps[1] + 0.114 * comps[2]
                if lum > 0.6 { return "#111827E6" }
            }
        }
        return "#FFFFFFE6"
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
