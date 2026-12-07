/* 经纬水印交互原型：渲染规则与 Android 端 WatermarkRenderer 对齐。 */
(() => {
  "use strict";

  const FONT = '"MiSans","PingFang SC","Microsoft YaHei","Noto Sans SC",sans-serif';
  const MONO = '"SFMono-Regular",Consolas,"Liberation Mono",monospace';

  const state = {
    templateId: "coords_panel",
    scale: 1,
    offsetX: 0,
    offsetY: 0,
    opacity: 1,
    fontScale: 1,
    coordFormat: "DECIMAL",
    showSeconds: true,
    title: "现场记录",
    weather: "晴",
    temperature: "11",
    note: "3 号楼钢筋验收",
    provider: "amap",
    lat: 46.272395,
    lng: 124.860416,
    selected: true,
    enabled: new Set(["amap", "tencent", "baidu", "tianditu", "osm"]),
  };

  const PLACES = {
    amap: {
      name: "高德地图", address: "大庆市红岗区第五采油厂 · 生产维修大队",
      precision: "精确到 POI/楼栋", source: "高德地图 · 32m · 对比 5 源", coordSys: "GCJ-02", quota: "5000 次/日",
    },
    tencent: {
      name: "腾讯位置服务", address: "黑龙江省大庆市红岗区创业街道第五采油厂",
      precision: "精确到 POI", source: "腾讯位置服务 · 48m · 对比 5 源", coordSys: "GCJ-02", quota: "6000 次/日",
    },
    baidu: {
      name: "百度地图", address: "大庆市红岗区杏树岗镇第五采油厂",
      precision: "精确到街道", source: "百度地图 · 65m · 对比 5 源", coordSys: "BD-09", quota: "300 次/日",
    },
    tianditu: {
      name: "天地图", address: "黑龙江省大庆市红岗区",
      precision: "精确到区县", source: "天地图 · 对比 5 源", coordSys: "CGCS2000", quota: "≈7000 次/日",
    },
    osm: {
      name: "OpenStreetMap", address: "黑龙江省大庆市红岗区",
      precision: "精确到区县", source: "OpenStreetMap · 仅兜底", coordSys: "WGS84", quota: "1 次/秒",
    },
  };

  const TEMPLATES = window.TEMPLATES || [];
  const byId = (id) => TEMPLATES.find((t) => t.id === id);
  const $ = (sel) => document.querySelector(sel);
  const $$ = (sel) => Array.from(document.querySelectorAll(sel));

  const WEEK = ["星期日", "星期一", "星期二", "星期三", "星期四", "星期五", "星期六"];
  const TAKEN = { time: "09:13:24", date: "2026-12-07", weekday: "星期一", weekdayWeather: "星期一  晴  11℃" };

  /* ---------- 数值与格式化 ---------- */
  const fmt = (v, d = 6) => Number(v).toFixed(d);
  const pad2 = (n) => String(n).padStart(2, "0");
  const dms = (v, isLat) => {
    const dir = isLat ? (v >= 0 ? "N" : "S") : (v >= 0 ? "E" : "W");
    const a = Math.abs(v);
    const d = Math.floor(a);
    const mFull = (a - d) * 60;
    const m = Math.floor(mFull);
    const s = (mFull - m) * 60;
    return `${d}°${pad2(m)}'${s.toFixed(1)}"${dir}`;
  };
  const latText = () => (state.coordFormat === "DMS" ? dms(state.lat, true) : `${fmt(state.lat)}°N`);
  const lngText = () => (state.coordFormat === "DMS" ? dms(state.lng, false) : `${fmt(state.lng)}°E`);
  const timeText = () => (state.showSeconds ? TAKEN.time : "09:13");

  function buildData() {
    const place = PLACES[state.provider] || PLACES.amap;
    const address = place.address;
    return {
      time: timeText(),
      timeShort: "09:13",
      date: TAKEN.date,
      dateCN: "2026年12月7日",
      dateDot: "2026.12.07",
      weekday: TAKEN.weekday,
      weekdayWeather: [TAKEN.weekday, state.weather, state.temperature ? state.temperature + "℃" : ""].filter(Boolean).join("  "),
      weather: [state.weather, state.temperature ? state.temperature + "℃" : ""].filter(Boolean).join(" "),
      address,
      addressShort: place.precision,
      addressLabel: "地址",
      timeLabel: "时间",
      latValue: `纬度  ${latText()}`,
      lngValue: `经度  ${lngText()}`,
      lat: latText(),
      lng: lngText(),
      coords: `纬度 ${latText()}   经度 ${lngText()}`,
      datetime: `${TAKEN.date} ${TAKEN.time}`,
      verify: "防伪码 G7K2M4D9",
      title: state.title || "现场记录",
      note: state.note || "",
      source: place.source,
      device: "Phone 15 Pro",
      altitude: "海拔 142.3m",
      accuracy: "定位精度 ±8m",
    };
  }

  /* ---------- 颜色与几何 ---------- */
  function rgba(raw) {
    if (!raw) return "rgba(255,255,255,1)";
    let h = raw.replace("#", "");
    if (h.length === 3) h = h.split("").map((c) => c + c).join("");
    if (h.length === 6) h += "ff";
    const n = parseInt(h, 16);
    return `rgba(${(n >>> 24) & 255},${(n >>> 16) & 255},${(n >>> 8) & 255},${((n & 255) / 255).toFixed(3)})`;
  }

  function roundRect(ctx, x, y, w, h, r) {
    const rr = Math.min(r, w / 2, h / 2);
    ctx.beginPath();
    ctx.moveTo(x + rr, y);
    ctx.arcTo(x + w, y, x + w, y + h, rr);
    ctx.arcTo(x + w, y + h, x, y + h, rr);
    ctx.arcTo(x, y + h, x, y, rr);
    ctx.arcTo(x, y, x + w, y, rr);
    ctx.closePath();
  }

  function placement(template, style, W, H) {
    const boxW = W * (template.widthRatio ?? 0.9) * (style.scale ?? 1);
    const boxH = (boxW / template.design.w) * template.design.h;
    const margin = W * (template.margin ?? 0.03);
    const a = template.anchor || "BOTTOM_LEFT";
    const left = a.includes("LEFT");
    const right = a.includes("RIGHT");
    const top = a.startsWith("TOP");
    const center = a.startsWith("CENTER");
    const x = left ? margin : right ? W - boxW - margin : (W - boxW) / 2;
    const y = top ? margin : center ? (H - boxH) / 2 : H - boxH - margin;
    return {
      x: x + (style.offsetX ?? 0) * W,
      y: y + (style.offsetY ?? 0) * H,
      width: boxW,
      height: boxH,
    };
  }

  /* ---------- 水印绘制 ---------- */
  function textPaint(ctx, el, size, shadow) {
    const weight = (el.weight ?? 400) >= 600 ? "700" : "400";
    ctx.font = `${weight} ${Math.max(4, size)}px ${el.mono ? MONO : FONT}`;
    ctx.textBaseline = "alphabetic";
    if (shadow) {
      ctx.shadowColor = "rgba(0,0,0,.62)";
      ctx.shadowBlur = size * 0.06 + 1;
      ctx.shadowOffsetY = size * 0.02 + 1;
    } else {
      ctx.shadowColor = "transparent";
      ctx.shadowBlur = 0;
      ctx.shadowOffsetY = 0;
    }
  }

  function wrapText(ctx, text, maxWidth, maxLines) {
    if (ctx.measureText(text).width <= maxWidth) return [text];
    const lines = [];
    let cur = "";
    for (const ch of text) {
      if (ctx.measureText(cur + ch).width > maxWidth && cur) {
        lines.push(cur);
        cur = ch;
        if (lines.length >= maxLines) break;
      } else {
        cur += ch;
      }
    }
    if (lines.length < maxLines && cur) lines.push(cur);
    return lines.slice(0, maxLines);
  }

  function drawText(ctx, el, data, s, contentWidth, shadow, boxX, boxY) {
    const value = el.text ?? data[el.field] ?? "";
    if (!value) return;
    let size = (el.size ?? 36) * s;
    const usedFontSizeScale = state.fontScale;
    size *= usedFontSizeScale;
    const x = boxX + (el.x ?? 0) * s;
    const top = boxY + (el.y ?? 0) * s;
    const maxWidth = ((el.w ?? (contentWidth / s - (el.x ?? 0))) * s);
    textPaint(ctx, el, size, shadow);
    let lines = wrapText(ctx, String(value), maxWidth, el.maxLines ?? 1);
    if (el.autoShrink) {
      let guard = 0;
      while (lines.length > (el.maxLines ?? 1) && guard < 10) {
        size *= 0.92;
        textPaint(ctx, el, size, shadow);
        lines = wrapText(ctx, String(value), maxWidth, el.maxLines ?? 1);
        guard++;
      }
    }
    const lineHeight = size * 1.22;
    ctx.fillStyle = rgba(el.color || "#FFFFFF");
    lines.forEach((line, i) => {
      const w = ctx.measureText(line).width;
      const lx = el.align === "right" ? x + maxWidth - w : el.align === "center" ? x + (maxWidth - w) / 2 : x;
      ctx.fillText(line, lx, top + size * 0.9 + i * lineHeight);
    });
    ctx.shadowColor = "transparent";
    ctx.shadowBlur = 0;
  }

  function drawBadge(ctx, el, data, s, boxX, boxY) {
    const value = el.text ?? data[el.field] ?? "";
    if (!value) return;
    const size = (el.size ?? 34) * s * state.fontScale;
    textPaint(ctx, el, size, false);
    const w = ctx.measureText(String(value)).width + (el.paddingX ?? 0) * s * 2;
    const h = size + (el.paddingY ?? 0) * s * 2;
    const x = boxX + (el.x ?? 0) * s;
    const y = boxY + (el.y ?? 0) * s;
    ctx.fillStyle = rgba(el.fill || "#E11D48");
    roundRect(ctx, x, y, w, h, (el.radius ?? 10) * s);
    ctx.fill();
    ctx.fillStyle = rgba(el.color || "#FFFFFF");
    ctx.fillText(String(value), x + (el.paddingX ?? 0) * s, y + (el.paddingY ?? 0) * s + size * 0.82);
  }

  function drawWatermark(ctx, template, data, style, W, H) {
    const p = placement(template, style, W, H);
    const s = p.width / template.design.w;
    const pad = (template.bg.padding ?? 0) * s;
    const alpha = style.opacity ?? 1;

    ctx.save();
    ctx.globalAlpha = alpha;
    ctx.beginPath();
    // 背景（含圆角裁切）
    const radius = (template.bg.radius ?? 0) * s;
    roundRect(ctx, p.x, p.y, p.width, p.height, radius);
    ctx.clip();

    const bg = template.bg || {};
    if (bg.gradient) {
      const g = ctx.createLinearGradient(0, p.y, 0, p.y + p.height);
      g.addColorStop(0, rgba(bg.gradient[0]));
      g.addColorStop(1, rgba(bg.gradient[bg.gradient.length - 1]));
      ctx.fillStyle = g;
      ctx.fillRect(p.x, p.y, p.width, p.height);
    } else if (bg.fill) {
      ctx.fillStyle = rgba(bg.fill);
      ctx.fillRect(p.x, p.y, p.width, p.height);
    }

    const boxX = p.x + pad;
    const boxY = p.y + pad;
    const contentW = p.width - pad * 2;

    for (const el of template.elements || []) {
      const type = el.type || "text";
      if (type === "line") {
        const lw = Math.max(el.w ?? el.size ?? 6, 1) * s;
        const lh = Math.max(el.h ?? el.size ?? 6, 1) * s;
        const lx = boxX + (el.x ?? 0) * s;
        const ly = boxY + (el.y ?? 0) * s;
        ctx.fillStyle = rgba(el.color || "#FFFFFF66");
        roundRect(ctx, lx, ly, lw, lh, Math.min(lw, lh) / 2);
        ctx.fill();
      } else if (type === "rect") {
        const rw = (el.w ?? 40) * s;
        const rh = (el.h ?? 40) * s;
        const rx = boxX + (el.x ?? 0) * s;
        const ry = boxY + (el.y ?? 0) * s;
        if (el.fill) {
          ctx.fillStyle = rgba(el.fill);
          roundRect(ctx, rx, ry, rw, rh, (el.radius ?? 8) * s);
          ctx.fill();
        }
        if (el.stroke) {
          ctx.strokeStyle = rgba(el.stroke);
          ctx.lineWidth = (el.strokeWidth ?? 2) * s;
          roundRect(ctx, rx, ry, rw, rh, (el.radius ?? 8) * s);
          ctx.stroke();
        }
      } else if (type === "badge") {
        drawBadge(ctx, el, data, s, boxX, boxY);
      } else {
        drawText(ctx, el, data, s, contentW, template.shadow !== false, boxX, boxY);
      }
    }

    if (bg.stroke) {
      ctx.strokeStyle = rgba(bg.stroke);
      ctx.lineWidth = Math.max(1, (bg.strokeWidth ?? 1) * s);
      roundRect(ctx, p.x, p.y, p.width, p.height, radius);
      ctx.stroke();
    }
    ctx.restore();

    // 选中态
    if (style.selected) {
      ctx.save();
      ctx.setLineDash([9, 7]);
      ctx.strokeStyle = "rgba(255,196,0,.9)";
      ctx.lineWidth = 1.6;
      roundRect(ctx, p.x - 2, p.y - 2, p.width + 4, p.height + 4, 10);
      ctx.stroke();
      ctx.setLineDash([]);
      ctx.fillStyle = "#FFC400";
      [[p.x, p.y], [p.x + p.width, p.y], [p.x, p.y + p.height], [p.x + p.width, p.y + p.height]].forEach(([x, y]) => {
        ctx.beginPath();
        ctx.arc(x, y, 4, 0, Math.PI * 2);
        ctx.fill();
      });
      ctx.restore();
    }
    return p;
  }

  /* ---------- 画布与照片 ---------- */
  const stage = $("#stageCanvas");
  const stageCtx = stage.getContext("2d");
  let photo = new Image();
  let photoReady = false;
  let viewW = 1, viewH = 1, dpr = 1;
  let lastPlacement = null;

  photo.onload = () => {
    photoReady = true;
    resizeStage();
    buildTemplateStrip();
    renderAll();
  };
  photo.src = "assets/scene.jpg";

  function resizeStage() {
    const rect = stage.getBoundingClientRect();
    dpr = Math.min(window.devicePixelRatio || 1, 2.5);
    viewW = rect.width;
    viewH = rect.height;
    stage.width = Math.max(1, Math.round(viewW * dpr));
    stage.height = Math.max(1, Math.round(viewH * dpr));
    drawStage();
  }

  function drawPhotoCover(ctx, img, W, H) {
    const scale = Math.max(W / img.width, H / img.height);
    const w = img.width * scale;
    const h = img.height * scale;
    ctx.drawImage(img, (W - w) / 2, (H - h) / 2, w, h);
  }

  function drawStage() {
    const W = viewW, H = viewH;
    stageCtx.setTransform(dpr, 0, 0, dpr, 0, 0);
    stageCtx.clearRect(0, 0, W, H);
    stageCtx.fillStyle = "#0a0e14";
    stageCtx.fillRect(0, 0, W, H);
    if (!photoReady) return;
    drawPhotoCover(stageCtx, photo, W, H);
    const template = byId(state.templateId);
    if (!template) return;
    lastPlacement = drawWatermark(stageCtx, template, buildData(), state, W, H);
  }

  /* ---------- 缩略图 ---------- */
  function renderThumb(canvas, template) {
    const W = canvas.width, H = canvas.height;
    const ctx = canvas.getContext("2d");
    ctx.clearRect(0, 0, W, H);
    if (photoReady) {
      drawPhotoCover(ctx, photo, W, H);
    } else {
      ctx.fillStyle = "#2a3038";
      ctx.fillRect(0, 0, W, H);
    }
    const style = { ...state, templateId: template.id, scale: 0.84, offsetX: 0, offsetY: 0, selected: false };
    drawWatermark(ctx, template, buildData(), style, W, H);
  }

  function buildTemplateStrip() {
    const rows = $$(".tpl-row");
    rows.forEach((row) => {
      row.innerHTML = "";
      const cat = row.dataset.cat;
      TEMPLATES.filter((t) => t.category === cat).forEach((t) => {
        const item = document.createElement("div");
        item.className = "tpl-item" + (t.id === state.templateId ? " active" : "");
        item.dataset.id = t.id;
        const thumb = document.createElement("div");
        thumb.className = "tpl-thumb";
        const c = document.createElement("canvas");
        c.width = 140;
        c.height = 192;
        thumb.appendChild(c);
        const label = document.createElement("span");
        label.textContent = t.name;
        item.appendChild(thumb);
        item.appendChild(label);
        item.addEventListener("click", () => selectTemplate(t.id));
        row.appendChild(item);
        requestAnimationFrame(() => renderThumb(c, t));
      });
    });
  }

  function refreshActiveThumb() {
    const active = document.querySelector(".tpl-item.active");
    if (!active) return;
    const t = byId(active.dataset.id);
    if (t) {
      const c = active.querySelector("canvas");
      if (c) renderThumb(c, t);
    }
  }

  function selectTemplate(id) {
    state.templateId = id;
    state.offsetX = 0;
    state.offsetY = 0;
    state.scale = 1;
    $$(".tpl-item").forEach((el) => el.classList.toggle("active", el.dataset.id === id));
    const t = byId(id);
    if (t) $("#tplName").textContent = t.name;
    renderAll();
  }

  /* ---------- 全局刷新 ---------- */
  function renderAll() {
    drawStage();
    refreshActiveThumb();
    updateDetail();
  }

  function updateDetail() {
    const p = PLACES[state.provider];
    $("#detailPrecision").textContent = `${p.precision} · 对比 5 源`;
    $("#detailCoords").textContent = `纬度 ${fmt(state.lat)}  经度 ${fmt(state.lng)}`;
    $("#detailAddress").textContent = p.address;
    $("#geoText").textContent = p.source;
    $("#geoBadge").className = "geo-badge";
  }

  /* ---------- 交互：拖动 / 缩放 / 长按 ---------- */
  let pointers = new Map();
  let dragStart = null;
  let pinchStart = null;
  let longPressTimer = null;
  let moved = false;

  function localPoint(ev) {
    const r = stage.getBoundingClientRect();
    return { x: ev.clientX - r.left, y: ev.clientY - r.top };
  }

  function insideWatermark(pt) {
    if (!lastPlacement) return false;
    const p = lastPlacement;
    return pt.x >= p.x - 8 && pt.x <= p.x + p.width + 8 && pt.y >= p.y - 8 && pt.y <= p.y + p.height + 8;
  }

  stage.addEventListener("pointerdown", (ev) => {
    stage.setPointerCapture(ev.pointerId);
    pointers.set(ev.pointerId, localPoint(ev));
    const pt = localPoint(ev);
    moved = false;
    if (pointers.size === 1) {
      dragStart = { pt, offsetX: state.offsetX, offsetY: state.offsetY, inside: insideWatermark(pt) };
      if (dragStart.inside) {
        state.selected = true;
        clearTimeout(longPressTimer);
        longPressTimer = setTimeout(() => {
          if (!moved) openNoteDialog();
        }, 550);
      } else {
        state.selected = false;
      }
      renderAll();
    } else if (pointers.size === 2) {
      clearTimeout(longPressTimer);
      const [a, b] = Array.from(pointers.values());
      pinchStart = { dist: Math.hypot(a.x - b.x, a.y - b.y), scale: state.scale };
    }
  });

  stage.addEventListener("pointermove", (ev) => {
    if (!pointers.has(ev.pointerId)) return;
    pointers.set(ev.pointerId, localPoint(ev));
    if (pointers.size === 2 && pinchStart) {
      const [a, b] = Array.from(pointers.values());
      const dist = Math.hypot(a.x - b.x, a.y - b.y);
      state.scale = clamp(pinchStart.scale * (dist / Math.max(1, pinchStart.dist)), 0.45, 2.2);
      syncScaleUI();
      drawStage();
      return;
    }
    if (!dragStart || !dragStart.inside) return;
    const dx = localPoint(ev).x - dragStart.pt.x;
    const dy = localPoint(ev).y - dragStart.pt.y;
    if (Math.abs(dx) + Math.abs(dy) > 4) {
      moved = true;
      clearTimeout(longPressTimer);
    }
    state.offsetX = clamp(dragStart.offsetX + dx / viewW, -0.45, 0.45);
    state.offsetY = clamp(dragStart.offsetY + dy / viewH, -0.45, 0.45);
    drawStage();
  });

  function endPointer(ev) {
    pointers.delete(ev.pointerId);
    clearTimeout(longPressTimer);
    if (pointers.size < 2) pinchStart = null;
    if (pointers.size === 0) {
      dragStart = null;
      moved = false;
      refreshActiveThumb();
    }
  }
  stage.addEventListener("pointerup", endPointer);
  stage.addEventListener("pointercancel", endPointer);

  stage.addEventListener("wheel", (ev) => {
    ev.preventDefault();
    state.scale = clamp(state.scale * (1 - ev.deltaY * 0.0012), 0.45, 2.2);
    syncScaleUI();
    drawStage();
    refreshActiveThumb();
  }, { passive: false });

  function clamp(v, min, max) { return Math.min(max, Math.max(min, v)); }

  /* ---------- 面板 ---------- */
  $$("#tabs .tab").forEach((tab) => {
    tab.addEventListener("click", () => {
      $$("#tabs .tab").forEach((t) => t.classList.toggle("active", t === tab));
      ["templates", "style", "content"].forEach((name) => {
        $("#panel-" + name).hidden = name !== tab.dataset.panel;
      });
    });
  });

  const sliders = [
    ["scale", "scaleVal", (v) => state.scale = v, () => state.scale * 100, 1],
    ["opacity", "opacityVal", (v) => state.opacity = v, () => state.opacity * 100, 100],
    ["fontScale", "fontScaleVal", (v) => state.fontScale = v, () => state.fontScale * 100, 100],
  ];
  sliders.forEach(([id, labelId, set, get, div]) => {
    const input = $("#" + id);
    input.value = Math.round(get());
    input.addEventListener("input", () => {
      set(Number(input.value) / div);
      $("#" + labelId).textContent = Math.round(get()) + "%";
      renderAll();
    });
  });

  function syncScaleUI() {
    $("#scale").value = Math.round(state.scale * 100);
    $("#scaleVal").textContent = Math.round(state.scale * 100) + "%";
  }

  $("#fmtDecimal").addEventListener("click", () => setFormat("DECIMAL"));
  $("#fmtDms").addEventListener("click", () => setFormat("DMS"));
  function setFormat(f) {
    state.coordFormat = f;
    $("#fmtDecimal").classList.toggle("active", f === "DECIMAL");
    $("#fmtDms").classList.toggle("active", f === "DMS");
    renderAll();
  }
  $("#showSeconds").addEventListener("change", (e) => {
    state.showSeconds = e.target.checked;
    renderAll();
  });
  $("#resetPos").addEventListener("click", () => {
    state.offsetX = 0;
    state.offsetY = 0;
    state.scale = 1;
    syncScaleUI();
    renderAll();
  });
  $("#resetAll").addEventListener("click", () => {
    state.scale = 1;
    state.offsetX = 0;
    state.offsetY = 0;
    state.opacity = 1;
    state.fontScale = 1;
    $("#scale").value = 100; $("#scaleVal").textContent = "100%";
    $("#opacity").value = 100; $("#opacityVal").textContent = "100%";
    $("#fontScale").value = 100; $("#fontScaleVal").textContent = "100%";
    renderAll();
  });

  $("#titleInput").addEventListener("input", (e) => { state.title = e.target.value; renderAll(); });
  $("#weatherInput").addEventListener("input", (e) => { state.weather = e.target.value; renderAll(); });
  $("#tempInput").addEventListener("input", (e) => { state.temperature = e.target.value; renderAll(); });
  $("#noteInput").addEventListener("input", (e) => { state.note = e.target.value; renderAll(); });
  $("#providerSelect").addEventListener("change", (e) => {
    state.provider = e.target.value;
    resolveAddress();
  });

  function resolveAddress() {
    const loading = $("#loading");
    loading.hidden = false;
    $("#geoBadge").className = "geo-badge loading";
    $("#geoText").textContent = "正在比对多个地图服务…";
    setTimeout(() => {
      loading.hidden = true;
      updateDetail();
      renderAll();
      toast(`${PLACES[state.provider].name} · ${PLACES[state.provider].precision}`);
    }, 720);
  }
  $("#btnResolve").addEventListener("click", resolveAddress);

  /* ---------- 弹窗 ---------- */
  function openNoteDialog() {
    $("#noteDialog").hidden = false;
    $("#noteDialogInput").value = state.note;
    $("#noteDialogInput").focus();
  }
  function closeNoteDialog() { $("#noteDialog").hidden = true; }
  $("#noteConfirm").addEventListener("click", () => {
    state.note = $("#noteDialogInput").value.slice(0, 60);
    $("#noteInput").value = state.note;
    closeNoteDialog();
    renderAll();
    toast("备注已更新");
  });
  $("#noteCancel").addEventListener("click", closeNoteDialog);
  $("#noteDialog").addEventListener("click", (e) => { if (e.target.id === "noteDialog") closeNoteDialog(); });

  function openCoordDialog() {
    $("#coordDialog").hidden = false;
    $("#latInput").value = fmt(state.lat);
    $("#lngInput").value = fmt(state.lng);
  }
  $("#btnCoords").addEventListener("click", openCoordDialog);
  $("#coordCancel").addEventListener("click", () => { $("#coordDialog").hidden = true; });
  $("#coordDialog").addEventListener("click", (e) => { if (e.target.id === "coordDialog") $("#coordDialog").hidden = true; });
  $("#coordConfirm").addEventListener("click", () => {
    const lat = Number($("#latInput").value);
    const lng = Number($("#lngInput").value);
    if (!Number.isFinite(lat) || !Number.isFinite(lng) || Math.abs(lat) > 90 || Math.abs(lng) > 180) {
      toast("坐标格式不正确");
      return;
    }
    state.lat = lat;
    state.lng = lng;
    $("#coordDialog").hidden = true;
    resolveAddress();
  });

  /* ---------- 设置 ---------- */
  const sheet = $("#sheetMask");
  $("#btnSettings").addEventListener("click", () => { buildProviderList(); sheet.hidden = false; });
  $("#closeSheet").addEventListener("click", () => { sheet.hidden = true; });
  $("#sheetDone").addEventListener("click", () => { sheet.hidden = true; toast("设置已保存在本机"); });
  sheet.addEventListener("click", (e) => { if (e.target === sheet) sheet.hidden = true; });

  function buildProviderList() {
    const list = $("#providerList");
    list.innerHTML = "";
    Object.entries(PLACES).forEach(([id, p]) => {
      const row = document.createElement("div");
      row.className = "provider";
      row.innerHTML = `
        <div class="provider-top">
          <div><b>${p.name}</b><small>${p.coordSys} · 个人 ${p.quota}</small></div>
          <label class="switch"><input type="checkbox" ${state.enabled.has(id) ? "checked" : ""}/> 启用</label>
        </div>
        <div class="key-row"><input placeholder="${id === "tianditu" ? "TK" : "API Key"}" /><button>保存</button></div>`;
      row.querySelector('input[type="checkbox"]').addEventListener("change", (e) => {
        if (e.target.checked) state.enabled.add(id); else state.enabled.delete(id);
        toast(`${p.name}已${e.target.checked ? "启用" : "停用"}`);
      });
      row.querySelector("button").addEventListener("click", () => toast("原型不保存真实 Key"));
      list.appendChild(row);
    });
  }

  /* ---------- 导出 ---------- */
  $("#btnExport").addEventListener("click", () => {
    if (!photoReady) return;
    const template = byId(state.templateId);
    const W = photo.naturalWidth;
    const H = photo.naturalHeight;
    const c = document.createElement("canvas");
    c.width = W;
    c.height = H;
    const ctx = c.getContext("2d");
    ctx.drawImage(photo, 0, 0, W, H);
    const exportStyle = { ...state, selected: false };
    drawWatermark(ctx, template, buildData(), exportStyle, W, H);
    c.toBlob((blob) => {
      if (!blob) { toast("导出失败"); return; }
      const a = document.createElement("a");
      a.href = URL.createObjectURL(blob);
      a.download = "GeoStamp_20261207_091324.png";
      a.click();
      setTimeout(() => URL.revokeObjectURL(a.href), 4000);
      toast(`已导出 ${W}×${H} 水印照片`);
    }, "image/png");
  });

  /* ---------- 更换照片 ---------- */
  const fileInput = document.createElement("input");
  fileInput.type = "file";
  fileInput.accept = "image/*";
  fileInput.style.display = "none";
  document.body.appendChild(fileInput);
  $("#btnPhoto").addEventListener("click", () => fileInput.click());
  fileInput.addEventListener("change", () => {
    const f = fileInput.files && fileInput.files[0];
    if (!f) return;
    const url = URL.createObjectURL(f);
    photo = new Image();
    photo.onload = () => {
      photoReady = true;
      renderAll();
      buildTemplateStrip();
      buildTemplateStrip();
      toast("已更换照片（原型不读取新图 EXIF）");
    };
    photo.src = url;
  });

  /* ---------- toast ---------- */
  let toastTimer = null;
  function toast(text) {
    let el = document.querySelector(".toast");
    if (!el) {
      el = document.createElement("div");
      el.className = "toast";
      document.body.appendChild(el);
    }
    el.textContent = text;
    el.classList.add("show");
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => el.classList.remove("show"), 2200);
  }

  /* ---------- 启动 ---------- */
  window.addEventListener("resize", resizeStage);
  if (window.ResizeObserver) new ResizeObserver(resizeStage).observe(stage);

  buildTemplateStrip();
  const initial = byId(state.templateId);
  if (initial) $("#tplName").textContent = initial.name;

  // 首屏点击水印才显示选中框，避免一开始就抢眼
  state.selected = false;

  window.addEventListener("load", () => {
    resizeStage();
    renderAll();
    setTimeout(() => { $("#hint").style.opacity = "0"; }, 6000);
  });
})();