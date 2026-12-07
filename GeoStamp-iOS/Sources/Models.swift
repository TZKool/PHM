import Foundation

// MARK: - 模板模型（与安卓端 JSON 完全同构，字段缺失时用相同默认值）

enum Anchor: String, Codable, CaseIterable {
    case topLeft = "TOP_LEFT"
    case topCenter = "TOP_CENTER"
    case topRight = "TOP_RIGHT"
    case centerLeft = "CENTER_LEFT"
    case center = "CENTER"
    case centerRight = "CENTER_RIGHT"
    case bottomLeft = "BOTTOM_LEFT"
    case bottomCenter = "BOTTOM_CENTER"
    case bottomRight = "BOTTOM_RIGHT"
}

enum CoordFormat: String, Codable {
    case decimal = "DECIMAL"
    case dms = "DMS"
}

struct TemplateDesign: Codable {
    var w: Float = 1000
    var h: Float = 300

    init(w: Float = 1000, h: Float = 300) { self.w = w; self.h = h }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        w = try c.decodeIfPresent(Float.self, forKey: .w) ?? 1000
        h = try c.decodeIfPresent(Float.self, forKey: .h) ?? 300
    }

    enum CodingKeys: String, CodingKey { case w, h }
}

struct TemplateBg: Codable {
    var fill: String?
    var gradient: [String]?
    var radius: Float = 0
    var padding: Float = 0
    var stroke: String?
    var strokeWidth: Float = 0

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        fill = try c.decodeIfPresent(String.self, forKey: .fill)
        gradient = try c.decodeIfPresent([String].self, forKey: .gradient)
        radius = try c.decodeIfPresent(Float.self, forKey: .radius) ?? 0
        padding = try c.decodeIfPresent(Float.self, forKey: .padding) ?? 0
        stroke = try c.decodeIfPresent(String.self, forKey: .stroke)
        strokeWidth = try c.decodeIfPresent(Float.self, forKey: .strokeWidth) ?? 0
    }

    enum CodingKeys: String, CodingKey { case fill, gradient, radius, padding, stroke, strokeWidth }
}

struct Element: Codable {
    var type: String
    var field: String?
    var text: String?
    var x: Float = 0
    var y: Float = 0
    var w: Float?
    var h: Float?
    var size: Float = 36
    var color: String = "#FFFFFF"
    var weight: Int = 400
    var align: String = "left"
    var maxLines: Int = 1
    var autoShrink: Bool = false
    var mono: Bool = false
    var radius: Float = 12
    var paddingX: Float = 0
    var paddingY: Float = 0
    var fill: String?
    var stroke: String?
    var strokeWidth: Float = 0
    var letterSpacing: Float = 0

    init(
        type: String, field: String? = nil, text: String? = nil,
        x: Float = 0, y: Float = 0, w: Float? = nil, h: Float? = nil,
        size: Float = 36, color: String = "#FFFFFF", weight: Int = 400,
        align: String = "left", maxLines: Int = 1, autoShrink: Bool = false,
        mono: Bool = false, radius: Float = 12, paddingX: Float = 0, paddingY: Float = 0,
        fill: String? = nil, stroke: String? = nil, strokeWidth: Float = 0,
        letterSpacing: Float = 0
    ) {
        self.type = type
        self.field = field
        self.text = text
        self.x = x; self.y = y; self.w = w; self.h = h
        self.size = size; self.color = color; self.weight = weight
        self.align = align; self.maxLines = maxLines; self.autoShrink = autoShrink
        self.mono = mono; self.radius = radius; self.paddingX = paddingX; self.paddingY = paddingY
        self.fill = fill; self.stroke = stroke; self.strokeWidth = strokeWidth
        self.letterSpacing = letterSpacing
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        type = try c.decode(String.self, forKey: .type)
        field = try c.decodeIfPresent(String.self, forKey: .field)
        text = try c.decodeIfPresent(String.self, forKey: .text)
        x = try c.decodeIfPresent(Float.self, forKey: .x) ?? 0
        y = try c.decodeIfPresent(Float.self, forKey: .y) ?? 0
        w = try c.decodeIfPresent(Float.self, forKey: .w)
        h = try c.decodeIfPresent(Float.self, forKey: .h)
        size = try c.decodeIfPresent(Float.self, forKey: .size) ?? 36
        color = try c.decodeIfPresent(String.self, forKey: .color) ?? "#FFFFFF"
        weight = try c.decodeIfPresent(Int.self, forKey: .weight) ?? 400
        align = try c.decodeIfPresent(String.self, forKey: .align) ?? "left"
        maxLines = try c.decodeIfPresent(Int.self, forKey: .maxLines) ?? 1
        autoShrink = try c.decodeIfPresent(Bool.self, forKey: .autoShrink) ?? false
        mono = try c.decodeIfPresent(Bool.self, forKey: .mono) ?? false
        radius = try c.decodeIfPresent(Float.self, forKey: .radius) ?? 12
        paddingX = try c.decodeIfPresent(Float.self, forKey: .paddingX) ?? 0
        paddingY = try c.decodeIfPresent(Float.self, forKey: .paddingY) ?? 0
        fill = try c.decodeIfPresent(String.self, forKey: .fill)
        stroke = try c.decodeIfPresent(String.self, forKey: .stroke)
        strokeWidth = try c.decodeIfPresent(Float.self, forKey: .strokeWidth) ?? 0
        letterSpacing = try c.decodeIfPresent(Float.self, forKey: .letterSpacing) ?? 0
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(type, forKey: .type)
        try c.encodeIfPresent(field, forKey: .field)
        try c.encodeIfPresent(text, forKey: .text)
        try c.encode(x, forKey: .x)
        try c.encode(y, forKey: .y)
        try c.encodeIfPresent(w, forKey: .w)
        try c.encodeIfPresent(h, forKey: .h)
        try c.encode(size, forKey: .size)
        try c.encode(color, forKey: .color)
        try c.encode(weight, forKey: .weight)
        try c.encode(align, forKey: .align)
        try c.encode(maxLines, forKey: .maxLines)
        try c.encode(autoShrink, forKey: .autoShrink)
        try c.encode(mono, forKey: .mono)
        try c.encode(radius, forKey: .radius)
        try c.encode(paddingX, forKey: .paddingX)
        try c.encode(paddingY, forKey: .paddingY)
        try c.encodeIfPresent(fill, forKey: .fill)
        try c.encodeIfPresent(stroke, forKey: .stroke)
        try c.encode(strokeWidth, forKey: .strokeWidth)
        try c.encode(letterSpacing, forKey: .letterSpacing)
    }

    enum CodingKeys: String, CodingKey {
        case type, field, text, x, y, w, h, size, color, weight, align
        case maxLines, autoShrink, mono, radius, paddingX, paddingY, fill, stroke, strokeWidth, letterSpacing
    }
}

struct Template: Codable {
    var id: String
    var name: String
    var category: String
    var desc: String = ""
    var anchor: Anchor = .bottomLeft
    var design: TemplateDesign = TemplateDesign()
    var widthRatio: Float = 0.9
    var margin: Float = 0.03
    var bg: TemplateBg = TemplateBg()
    var shadow: Bool = true
    var textTheme: String = "light"
    var elements: [Element] = []

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        category = try c.decode(String.self, forKey: .category)
        desc = try c.decodeIfPresent(String.self, forKey: .desc) ?? ""
        anchor = try c.decodeIfPresent(Anchor.self, forKey: .anchor) ?? .bottomLeft
        design = try c.decodeIfPresent(TemplateDesign.self, forKey: .design) ?? TemplateDesign()
        widthRatio = try c.decodeIfPresent(Float.self, forKey: .widthRatio) ?? 0.9
        margin = try c.decodeIfPresent(Float.self, forKey: .margin) ?? 0.03
        bg = try c.decodeIfPresent(TemplateBg.self, forKey: .bg) ?? TemplateBg()
        shadow = try c.decodeIfPresent(Bool.self, forKey: .shadow) ?? true
        textTheme = try c.decodeIfPresent(String.self, forKey: .textTheme) ?? "light"
        elements = try c.decodeIfPresent([Element].self, forKey: .elements) ?? []
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(category, forKey: .category)
        try c.encode(desc, forKey: .desc)
        try c.encode(anchor, forKey: .anchor)
        try c.encode(design, forKey: .design)
        try c.encode(widthRatio, forKey: .widthRatio)
        try c.encode(margin, forKey: .margin)
        try c.encode(bg, forKey: .bg)
        try c.encode(shadow, forKey: .shadow)
        try c.encode(textTheme, forKey: .textTheme)
        try c.encode(elements, forKey: .elements)
    }

    enum CodingKeys: String, CodingKey {
        case id, name, category, desc, anchor, design, widthRatio, margin, bg, shadow, textTheme, elements
    }

    init(id: String, name: String, category: String, anchor: Anchor, design: TemplateDesign,
         widthRatio: Float, margin: Float, bg: TemplateBg, shadow: Bool, elements: [Element]) {
        self.id = id; self.name = name; self.category = category
        self.anchor = anchor; self.design = design
        self.widthRatio = widthRatio; self.margin = margin
        self.bg = bg; self.shadow = shadow; self.elements = elements
    }
}

struct WatermarkStyle {
    var templateId: String
    var scale: Float = 1
    var offsetX: Float = 0        // 相对图片宽度
    var offsetY: Float = 0        // 相对图片高度
    var opacity: Float = 1
    var fontScale: Float = 1
    var coordFormat: CoordFormat = .decimal
    var showSeconds: Bool = true
    var note: String = ""
    var title: String = ""
    var overrides: [String: String] = [:]
}

// MARK: - 照片元信息

struct PhotoMeta {
    var latitude: Double?
    var longitude: Double?
    var altitude: Double?
    var accuracyMeters: Float?
    var takenAtMs: Int64?
    var model: String?
    var lens: String?
    var width: Int = 0
    var height: Int = 0
    var hasGps: Bool = false
    var gpsFromNeighbor: Bool = false

    var lat: Double { latitude ?? 0 }
    var lng: Double { longitude ?? 0 }
}

enum GeoState: Equatable {
    case idle, loading, done, noGps, error
}

// MARK: - 逆地理结果

struct GeoPlace {
    var providerId: String
    var providerName: String
    var address: String?
    var poi: String?
    var province: String?
    var city: String?
    var district: String?
    var township: String?
    var street: String?
    var number: String?
    var level: String?
    var distance: Int?
    var coordSys: String = "GCJ-02"
    var latencyMs: Int = 0

    /// 粒度评分：门牌 > POI > 街道 > 乡镇 > 区县 > 城市，用于多源择优。
    func score() -> Int {
        var s = 10
        if let a = address, !a.isEmpty { s += 10 }
        if let v = city, !v.isEmpty { s += 5 }
        if let v = district, !v.isEmpty { s += 8 }
        if let v = township, !v.isEmpty { s += 10 }
        if let v = street, !v.isEmpty { s += 15 }
        if let v = number, !v.isEmpty { s += 25 }
        if let v = poi, !v.isEmpty { s += 20 }
        if let d = distance { s += min(max(30 - d / 50, 0), 25) }
        if let l = level, l.contains("门牌") || l.contains("兴趣点") || l.contains("POI") { s += 10 }
        return s
    }
}

struct GeoReport {
    var best: GeoPlace?
    var alternatives: [GeoPlace] = []
    var mergedAddress: String?
    var precisionLabel: String = "未解析"
    var sourceLabel: String = ""

    var hasResult: Bool { best != nil }
}

// MARK: - 服务元信息

struct ProviderInfo: Identifiable {
    let id: String
    let name: String
    let coordSys: String
    let quota: String
    let note: String
    let appliesAbroad: Bool
    /// OSM 不需要 Key，其余四家都必须配置，否则直接给出明确提示而不是静默失败。
    var requiresKey: Bool { id != Providers.osm }
}

enum Providers {
    static let amap = "amap"
    static let tencent = "tencent"
    static let baidu = "baidu"
    static let tianditu = "tianditu"
    static let osm = "osm"

    static let all: [ProviderInfo] = [
        ProviderInfo(id: amap, name: "高德地图", coordSys: "GCJ-02", quota: "个人 5000 次/日 · QPS 3", note: "POI/门牌最全，城市精度优先", appliesAbroad: false),
        ProviderInfo(id: tencent, name: "腾讯位置服务", coordSys: "GCJ-02", quota: "个人 6000 次/日 · QPS 5", note: "地址语义好，周边 POI 丰富", appliesAbroad: false),
        ProviderInfo(id: baidu, name: "百度地图", coordSys: "BD-09", quota: "个人 300 次/日 · QPS 3", note: "可直接传 WGS84，适合低配额兜底", appliesAbroad: false),
        ProviderInfo(id: tianditu, name: "天地图", coordSys: "CGCS2000", quota: "约 7000 次/日（以控制台为准）", note: "官方测绘底图，境外不可用", appliesAbroad: false),
        ProviderInfo(id: osm, name: "OpenStreetMap", coordSys: "WGS84", quota: "公共实例 1 次/秒", note: "免 Key，全球可用，国内精度一般", appliesAbroad: true),
    ]

    static func info(_ id: String) -> ProviderInfo? { all.first { $0.id == id } }
}
