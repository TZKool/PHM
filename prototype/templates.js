window.TEMPLATES = [
 {
  "id": "coords_panel",
  "name": "经纬面板",
  "category": "经纬地址",
  "desc": "标准取证面板：经纬度、地址、时间、备注逐行可核查",
  "anchor": "BOTTOM_LEFT",
  "design": {
   "w": 820,
   "h": 340
  },
  "widthRatio": 0.66,
  "margin": 0.035,
  "bg": {
   "fill": "#B30B1220",
   "radius": 18,
   "padding": 26,
   "stroke": "#33FFFFFF",
   "strokeWidth": 2
  },
  "shadow": true,
  "elements": [
   {
    "type": "text",
    "text": "现场拍照",
    "x": 0,
    "y": 0,
    "size": 28,
    "color": "#93C5FD",
    "weight": 600
   },
   {
    "type": "text",
    "text": "LAT / LNG",
    "x": 520,
    "y": 3,
    "w": 218,
    "size": 18,
    "color": "#64748B",
    "align": "right"
   },
   {
    "type": "text",
    "field": "latValue",
    "x": 0,
    "y": 44,
    "size": 38,
    "color": "#FFFFFF"
   },
   {
    "type": "text",
    "field": "lngValue",
    "x": 0,
    "y": 92,
    "size": 38,
    "color": "#FFFFFF"
   },
   {
    "type": "line",
    "x": 0,
    "y": 148,
    "w": 716,
    "h": 2,
    "color": "#1FFFFFFF"
   },
   {
    "type": "text",
    "field": "address",
    "x": 0,
    "y": 160,
    "w": 716,
    "size": 32,
    "color": "#FFFFFF",
    "maxLines": 2,
    "autoShrink": true
   },
   {
    "type": "text",
    "field": "datetime",
    "x": 0,
    "y": 240,
    "w": 470,
    "size": 28,
    "color": "#FFFFFF",
    "mono": true
   },
   {
    "type": "text",
    "field": "verify",
    "x": 0,
    "y": 242,
    "w": 716,
    "size": 18,
    "color": "#7DD3FC",
    "align": "right"
   },
   {
    "type": "text",
    "field": "note",
    "x": 0,
    "y": 284,
    "w": 716,
    "size": 22,
    "color": "#94A3B8",
    "maxLines": 1
   }
  ]
 },
 {
  "id": "classic_bottom",
  "name": "经典·经纬",
  "category": "经纬地址",
  "desc": "大字时间 + 经纬度 + 地址，夜间与逆光场景可读性最佳",
  "anchor": "BOTTOM_LEFT",
  "design": {
   "w": 1000,
   "h": 340
  },
  "widthRatio": 0.72,
  "margin": 0.035,
  "bg": {
   "gradient": [
    "#00000000",
    "#B8000000"
   ],
   "radius": 0
  },
  "shadow": true,
  "elements": [
   {
    "type": "text",
    "align": "left",
    "weight": 700,
    "color": "#FFFFFF",
    "maxLines": 1,
    "field": "timeShort",
    "x": 0,
    "y": 0,
    "w": 420,
    "h": 140,
    "size": 120
   },
   {
    "type": "line",
    "color": "#FFD54F",
    "w": 6,
    "x": 430,
    "y": 16,
    "h": 100
   },
   {
    "type": "text",
    "align": "left",
    "weight": 500,
    "color": "#FFFFFF",
    "maxLines": 1,
    "field": "date",
    "x": 456,
    "y": 6,
    "size": 46
   },
   {
    "type": "text",
    "align": "left",
    "weight": 400,
    "color": "#E6FFFFFF",
    "maxLines": 1,
    "field": "weekdayWeather",
    "x": 456,
    "y": 66,
    "size": 44
   },
   {
    "type": "text",
    "align": "left",
    "weight": 400,
    "color": "#FFFFFF",
    "maxLines": 2,
    "field": "address",
    "x": 0,
    "y": 156,
    "w": 860,
    "size": 40,
    "autoShrink": true
   },
   {
    "type": "text",
    "align": "left",
    "weight": 400,
    "color": "#E8FFFFFF",
    "maxLines": 1,
    "field": "coords",
    "x": 0,
    "y": 266,
    "w": 700,
    "size": 26
   },
   {
    "type": "text",
    "align": "right",
    "weight": 400,
    "color": "#B3FFFFFF",
    "maxLines": 1,
    "field": "verify",
    "x": 0,
    "y": 300,
    "w": 1000,
    "size": 18
   }
  ]
 },
 {
  "id": "time_strip",
  "name": "时间条",
  "category": "打卡记录",
  "desc": "超大时间 + 黄色分隔线，强调「这一刻在现场」",
  "anchor": "BOTTOM_LEFT",
  "design": {
   "w": 900,
   "h": 380
  },
  "widthRatio": 0.72,
  "margin": 0.035,
  "bg": {
   "gradient": [
    "#00000000",
    "#CC000000"
   ],
   "radius": 0
  },
  "shadow": true,
  "elements": [
   {
    "type": "text",
    "align": "left",
    "weight": 700,
    "color": "#FFFFFF",
    "maxLines": 1,
    "field": "timeShort",
    "x": 0,
    "y": 0,
    "w": 340,
    "h": 140,
    "size": 110
   },
   {
    "type": "line",
    "color": "#FFC400",
    "w": 6,
    "x": 352,
    "y": 26,
    "h": 92
   },
   {
    "type": "text",
    "align": "left",
    "weight": 500,
    "color": "#FFFFFF",
    "maxLines": 1,
    "field": "date",
    "x": 378,
    "y": 10,
    "size": 50
   },
   {
    "type": "text",
    "align": "left",
    "weight": 400,
    "color": "#E6FFFFFF",
    "maxLines": 1,
    "field": "weekdayWeather",
    "x": 378,
    "y": 74,
    "size": 42
   },
   {
    "type": "text",
    "align": "left",
    "weight": 400,
    "color": "#FFFFFF",
    "maxLines": 2,
    "field": "address",
    "x": 0,
    "y": 168,
    "w": 860,
    "size": 40,
    "autoShrink": true
   },
   {
    "type": "text",
    "align": "left",
    "weight": 400,
    "color": "#B3FFFFFF",
    "maxLines": 1,
    "field": "coords",
    "x": 0,
    "y": 292,
    "w": 700,
    "size": 25
   },
   {
    "type": "text",
    "align": "right",
    "weight": 400,
    "color": "#80FFFFFF",
    "maxLines": 1,
    "field": "verify",
    "x": 0,
    "y": 324,
    "w": 860,
    "size": 18
   }
  ]
 },
 {
  "id": "card_top",
  "name": "打卡卡片",
  "category": "打卡记录",
  "desc": "浅色圆角卡片，适合办公、探店、日常记录",
  "anchor": "BOTTOM_LEFT",
  "design": {
   "w": 640,
   "h": 400
  },
  "widthRatio": 0.48,
  "margin": 0.035,
  "bg": {
   "fill": "#F5FFFFFF",
   "radius": 20,
   "padding": 24
  },
  "shadow": true,
  "textTheme": "dark",
  "elements": [
   {
    "type": "badge",
    "fill": "#2F80ED",
    "color": "#FFFFFF",
    "radius": 9,
    "size": 30,
    "paddingX": 14,
    "paddingY": 6,
    "weight": 700,
    "text": "打卡记录",
    "x": 0,
    "y": 0
   },
   {
    "type": "text",
    "align": "left",
    "weight": 700,
    "color": "#111827",
    "maxLines": 1,
    "field": "timeShort",
    "x": 0,
    "y": 68,
    "w": 380,
    "h": 120,
    "size": 100
   },
   {
    "type": "text",
    "align": "left",
    "weight": 400,
    "color": "#374151",
    "maxLines": 1,
    "field": "date",
    "x": 2,
    "y": 184,
    "size": 30
   },
   {
    "type": "text",
    "align": "left",
    "weight": 400,
    "color": "#111827",
    "maxLines": 2,
    "field": "address",
    "x": 2,
    "y": 226,
    "w": 560,
    "size": 28,
    "autoShrink": true
   },
   {
    "type": "text",
    "align": "left",
    "weight": 400,
    "color": "#9CA3AF",
    "maxLines": 1,
    "field": "verify",
    "x": 2,
    "y": 316,
    "w": 560,
    "size": 18
   }
  ]
 },
 {
  "id": "site_record",
  "name": "现场记录",
  "category": "经纬地址",
  "desc": "红色项目标签，工程、巡检、外勤取证常用",
  "anchor": "BOTTOM_LEFT",
  "design": {
   "w": 860,
   "h": 430
  },
  "widthRatio": 0.55,
  "margin": 0.035,
  "bg": {
   "gradient": [
    "#88000000",
    "#00000000"
   ],
   "radius": 12
  },
  "shadow": true,
  "elements": [
   {
    "type": "badge",
    "fill": "#E11D48",
    "color": "#FFFFFF",
    "radius": 10,
    "size": 34,
    "paddingX": 16,
    "paddingY": 8,
    "weight": 700,
    "field": "title",
    "x": 0,
    "y": 0
   },
   {
    "type": "text",
    "align": "left",
    "weight": 700,
    "color": "#FFFFFF",
    "maxLines": 1,
    "field": "timeShort",
    "x": 0,
    "y": 76,
    "w": 330,
    "h": 140,
    "size": 108
   },
   {
    "type": "line",
    "color": "#88FFFFFF",
    "w": 4,
    "x": 352,
    "y": 88,
    "h": 92
   },
   {
    "type": "text",
    "align": "left",
    "weight": 400,
    "color": "#FFFFFF",
    "maxLines": 1,
    "field": "date",
    "x": 378,
    "y": 72,
    "size": 42
   },
   {
    "type": "text",
    "align": "left",
    "weight": 400,
    "color": "#E6FFFFFF",
    "maxLines": 1,
    "field": "weekdayWeather",
    "x": 378,
    "y": 128,
    "size": 40
   },
   {
    "type": "text",
    "align": "left",
    "weight": 400,
    "color": "#FFFFFF",
    "maxLines": 2,
    "field": "address",
    "x": 0,
    "y": 212,
    "w": 700,
    "size": 36,
    "autoShrink": true
   },
   {
    "type": "text",
    "align": "left",
    "weight": 400,
    "color": "#CCFFFFFF",
    "maxLines": 1,
    "field": "coords",
    "x": 0,
    "y": 306,
    "w": 520,
    "size": 24
   },
   {
    "type": "text",
    "align": "right",
    "weight": 400,
    "color": "#B3FFFFFF",
    "maxLines": 1,
    "field": "verify",
    "x": 0,
    "y": 344,
    "w": 816,
    "size": 16
   }
  ]
 },
 {
  "id": "coord_grid",
  "name": "经纬网格",
  "category": "经纬地址",
  "desc": "深空底 + 青色坐标，测绘、无人机、科考风格",
  "anchor": "BOTTOM_LEFT",
  "design": {
   "w": 760,
   "h": 390
  },
  "widthRatio": 0.6,
  "margin": 0.035,
  "bg": {
   "fill": "#CC08111F",
   "radius": 10,
   "padding": 24,
   "stroke": "#6622D3EE",
   "strokeWidth": 2
  },
  "shadow": true,
  "elements": [
   {
    "type": "rect",
    "fill": "#00000000",
    "radius": 4,
    "x": 0,
    "y": 0,
    "w": 26,
    "h": 26,
    "stroke": "#22D3EE",
    "strokeWidth": 3
   },
   {
    "type": "text",
    "align": "left",
    "weight": 600,
    "color": "#22D3EE",
    "maxLines": 1,
    "text": "GEO / STAMP",
    "x": 38,
    "y": 0,
    "size": 22,
    "mono": true
   },
   {
    "type": "text",
    "align": "right",
    "weight": 400,
    "color": "#94A3B8",
    "maxLines": 1,
    "field": "timeShort",
    "x": 450,
    "y": 0,
    "w": 300,
    "size": 22,
    "mono": true
   },
   {
    "type": "text",
    "align": "left",
    "weight": 600,
    "color": "#E0F2FE",
    "maxLines": 1,
    "field": "latValue",
    "x": 0,
    "y": 56,
    "size": 42
   },
   {
    "type": "text",
    "align": "left",
    "weight": 600,
    "color": "#E0F2FE",
    "maxLines": 1,
    "field": "lngValue",
    "x": 0,
    "y": 112,
    "size": 42
   },
   {
    "type": "line",
    "color": "#3322D3EE",
    "w": 712,
    "x": 0,
    "y": 172,
    "h": 2
   },
   {
    "type": "text",
    "align": "left",
    "weight": 400,
    "color": "#CBD5E1",
    "maxLines": 2,
    "field": "address",
    "x": 0,
    "y": 188,
    "w": 712,
    "size": 28,
    "autoShrink": true
   },
   {
    "type": "text",
    "align": "left",
    "weight": 400,
    "color": "#64748B",
    "maxLines": 1,
    "field": "verify",
    "x": 0,
    "y": 312,
    "w": 712,
    "size": 16
   }
  ]
 },
 {
  "id": "clean_light",
  "name": "简约浅色",
  "category": "极简轻量",
  "desc": "白色半透明条，适合白墙、文件、静物等亮调画面",
  "anchor": "BOTTOM_LEFT",
  "design": {
   "w": 880,
   "h": 280
  },
  "widthRatio": 0.7,
  "margin": 0.035,
  "bg": {
   "fill": "#D9FFFFFF",
   "radius": 14,
   "padding": 22
  },
  "shadow": true,
  "textTheme": "dark",
  "elements": [
   {
    "type": "text",
    "align": "left",
    "weight": 700,
    "color": "#111827",
    "maxLines": 1,
    "field": "timeShort",
    "x": 0,
    "y": 0,
    "w": 200,
    "h": 80,
    "size": 72
   },
   {
    "type": "line",
    "color": "#2F80ED",
    "w": 4,
    "x": 210,
    "y": 12,
    "h": 56
   },
   {
    "type": "text",
    "align": "left",
    "weight": 400,
    "color": "#374151",
    "maxLines": 1,
    "field": "date",
    "x": 232,
    "y": 0,
    "size": 32
   },
   {
    "type": "text",
    "align": "left",
    "weight": 400,
    "color": "#6B7280",
    "maxLines": 1,
    "field": "weekdayWeather",
    "x": 232,
    "y": 40,
    "size": 28
   },
   {
    "type": "text",
    "align": "left",
    "weight": 400,
    "color": "#111827",
    "maxLines": 2,
    "field": "address",
    "x": 0,
    "y": 96,
    "w": 600,
    "size": 30,
    "autoShrink": true
   },
   {
    "type": "text",
    "align": "left",
    "weight": 400,
    "color": "#6B7280",
    "maxLines": 1,
    "field": "coords",
    "x": 0,
    "y": 198,
    "w": 560,
    "size": 19
   },
   {
    "type": "text",
    "align": "right",
    "weight": 400,
    "color": "#9CA3AF",
    "maxLines": 1,
    "field": "verify",
    "x": 0,
    "y": 200,
    "w": 636,
    "size": 15
   }
  ]
 },
 {
  "id": "minimal_right",
  "name": "极简右下",
  "category": "极简轻量",
  "desc": "小体量、不遮挡主体，适合人像与风景",
  "anchor": "BOTTOM_LEFT",
  "design": {
   "w": 460,
   "h": 280
  },
  "widthRatio": 0.46,
  "margin": 0.035,
  "bg": {
   "fill": "#4D000000",
   "radius": 12,
   "padding": 16
  },
  "shadow": true,
  "elements": [
   {
    "type": "text",
    "align": "left",
    "weight": 600,
    "color": "#FFFFFF",
    "maxLines": 1,
    "field": "timeShort",
    "x": 0,
    "y": 0,
    "w": 280,
    "h": 64,
    "size": 58
   },
   {
    "type": "text",
    "align": "left",
    "weight": 400,
    "color": "#E6FFFFFF",
    "maxLines": 1,
    "field": "date",
    "x": 0,
    "y": 66,
    "size": 26
   },
   {
    "type": "text",
    "align": "left",
    "weight": 400,
    "color": "#F2FFFFFF",
    "maxLines": 2,
    "field": "address",
    "x": 0,
    "y": 104,
    "w": 428,
    "size": 22,
    "autoShrink": true
   },
   {
    "type": "text",
    "align": "left",
    "weight": 400,
    "color": "#B3FFFFFF",
    "maxLines": 1,
    "field": "coords",
    "x": 0,
    "y": 178,
    "w": 428,
    "size": 17
   },
   {
    "type": "text",
    "align": "right",
    "weight": 400,
    "color": "#99FFFFFF",
    "maxLines": 1,
    "field": "verify",
    "x": 0,
    "y": 212,
    "w": 428,
    "size": 14
   }
  ]
 }
];
