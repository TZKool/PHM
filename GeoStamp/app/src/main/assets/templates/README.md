# 水印模板说明

每个 JSON 一套水印，渲染器 `WatermarkRenderer` 直接读取，不需要改代码。

- 坐标基于 `design.w` 逻辑画布，整体等比缩放到图片宽度 × `widthRatio` × 用户缩放。
- `anchor`：九宫格（TOP_LEFT … BOTTOM_RIGHT）。
- 元素类型：`text` / `badge` / `line` / `rect`。
- `field` 绑定 `WatermarkData.resolve()`；`text` 为静态文案。
- `maxLines` + `autoShrink` 控制长地址；`mono` 使用等宽字体。
- 颜色统一为安卓原生顺序：`#RRGGBB` 或 `#AARRGGBB`（前两位是透明度，不是末尾）。
- `bg.gradient` 为纵向渐变。
