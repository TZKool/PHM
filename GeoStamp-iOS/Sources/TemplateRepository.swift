import Foundation

/// 模板仓库：bundle 里 Resources/templates 目录下的 JSON。
/// 新增水印样式不需要发版改代码，只要放一个 JSON。
final class TemplateRepository {

    private let order = [
        "coords_panel", "classic_bottom", "time_strip", "card_top",
        "site_record", "coord_grid", "clean_light", "minimal_right",
    ]
    private var cached: [Template]?

    func load() -> [Template] {
        if let cached = cached { return cached }
        var parsed: [Template] = []
        // 文件夹引用时在 templates/ 子目录，平铺时在 bundle 根目录，两处都找
        var urls = Bundle.main.urls(forResourcesWithExtension: "json", subdirectory: "templates") ?? []
        if urls.isEmpty {
            urls = Bundle.main.urls(forResourcesWithExtension: "json", subdirectory: nil) ?? []
        }
        for url in urls {
            if let data = try? Data(contentsOf: url),
               let t = try? JSONDecoder().decode(Template.self, from: data) {
                parsed.append(t)
            }
        }
        if parsed.isEmpty {
            if let url = Bundle.main.url(forResource: "coords_panel", withExtension: "json"),
               let data = try? Data(contentsOf: url),
               let t = try? JSONDecoder().decode(Template.self, from: data) {
                parsed = [t]
            }
        }
        let sorted = parsed.sorted { a, b in
            index(of: a.id) < index(of: b.id)
        }
        let result = sorted.isEmpty ? fallback() : sorted
        cached = result
        return result
    }

    func find(_ id: String) -> Template? {
        load().first { $0.id == id }
    }

    private func index(of id: String) -> Int {
        let i = order.firstIndex(of: id)
        return i ?? 99
    }

    /// 极端情况下 bundle 丢失的兜底，保证编辑页不至于空白。
    private func fallback() -> [Template] {
        return [
        Template(
            id: "fallback", name: "基础经纬", category: "经纬地址",
            anchor: .bottomLeft,
            design: TemplateDesign(w: 1000, h: 300),
            widthRatio: 0.9, margin: 0.03,
            bg: TemplateBg(), shadow: true,
            elements: [
                Element(type: "text", field: "time", x: 0, y: 0, size: 110, weight: 700),
                Element(type: "text", field: "date", x: 0, y: 120, size: 40),
                Element(type: "text", field: "address", x: 0, y: 180, w: 860, size: 36, maxLines: 2),
                Element(type: "text", field: "coords", x: 0, y: 250, size: 26, mono: true),
            ]
        )
        ]
    }
}
