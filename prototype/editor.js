/* 模板可视化编辑器：在浏览器里直接改模板 JSON，所见即所得，保存到 localStorage。 */
(() => {
  "use strict";

  const FONT = '"MiSans","PingFang SC","Microsoft YaHei","Noto Sans SC",sans-serif';
  const MONO = '"SFMono-Regular",Consolas,"Liberation Mono",monospace';
  const STORAGE = "geostamp.editor.templates.v1";

  const SAMPLE = {
    time: "09:13:24",
    timeShort: "09:13",
    date: "2026-12-07",
    dateCN: "2026年12月7日",
    dateDot: "2026.12.07",
    weekday: "星期一",
    weekdayWeather: "星期一  晴  11℃",
    weather: "晴 11℃",
    address: "黑龙江省大庆市红岗区创业街道第五采油厂 · 生产维修大队",
    addressShort: "精确到 POI/楼栋",
    addressLabel: "地址",
    timeLabel: "时间",
    latValue: "纬度  46.272395°N",
    lngValue: "经度  124.860416°E",
    lat: "46.272395°N",
    lng: "124.860416°E",
    coords: "纬度 46.272395°N   经度 124.860416°E",
    datetime: "2026-12-07 09:13:24",
    verify: "防伪码 G7K2M4D9",
    title: "现场记录",
    note: "3 号楼钢筋验收",
    source: "高德地图 · 32m · 对比 5 源",
    device: "Phone 15 Pro",
    altitude: "海拔 142.3m",
    accuracy: "定位精度 ±8m",
  };

  const FIELD_GROUPS = [
    ["时间", ["time", "timeShort", "date", "dateCN", "dateDot", "weekday", "weekdayWeather", "weather"]],
    ["位置", ["address", "addressShort", "addressLabel", "timeLabel", "latValue", "lngValue", "lat", "lng", "coords", "datetime"]],
    ["其他", ["title", "note", "verify", "source", "device", "altitude", "accuracy"]],
  ];
  const FIELD_OPTIONS = FIELD_GROUPS.flatMap(([, fields]) => fields);

  const ANCHORS = [
    "TOP_LEFT", "TOP_CENTER", "TOP_RIGHT",
    "CENTER_LEFT", "CENTER", "CENTER_RIGHT",
    "BOTTOM_LEFT", "BOTTOM_CENTER", "BOTTOM_RIGHT",
  ];

  const clone = (value) => JSON.parse(JSON.stringify(value));
  const $ = (sel) => document.querySelector(sel);

  const canvas = $("#stageCanvas");
  const ctx = canvas.getContext("2d");

  let mine = loadMine();
  let all = [];
  let current = null;
  let original = null;
  let currentId = null;
  let selectedIndex = -1;
  let showBoxes = true;
  let drag = null;
  let toastTimer = null;

  /* ---------- 数据 ---------- */

  function loadMine() {
    try {
      const raw = localStorage.getItem(STORAGE);
      const parsed = raw ? JSON.parse(raw) : [];
      return Array.isArray(parsed) ? parsed : [];
    } catch {
      return [];
    }
  }

  function persistMine() {
    try {
      localStorage.setItem(STORAGE, JSON.stringify(mine));
    } catch {
      toast("无法写入 localStorage，本次修改只在当前页面有效");
    }
  }

  function rebuildAll(keepId) {
    all = [...clone(window.TEMPLATES || []), ...clone(mine)];
    buildSelect();
    if (keepId) {
      const found = all.find((t) => t.id === keepId);
      if (found) {
        currentId = keepId;
        $("#templateSelect").value = keepId;
        return;
      }
    }
    if (!currentId && all.length) currentId = all[0].id;
  }

  function isMine(id) {
    return mine.some((t) => t.id === id);
  }

  /* ---------- 画布绘制 ---------- */

  function roundRect(c, x, y, w, h, r) {
    const rr = Math.max(0, Math.min(r, w / 2, h / 2));
    c.beginPath();
    c.moveTo(x + rr, y);
    c.arcTo(x + w, y, x + w, y + h, rr);
    c.arcTo(x + w, y + h, x, y + h, rr);
    c.arcTo(x, y + h, x, y, rr);
    c.arcTo(x, y, x + w, y, rr);
    c.closePath();
  }

  function rgba(raw) {
    if (!raw) return "rgba(255,255,255,1)";
    let h = String(raw).replace("#", "");
    if (h.length === 3) h = h.split("").map((c) => c + c).join("");
    if (h.length === 6) h += "ff";
    if (h.length !== 8 || !/^[0-9a-f]+$/i.test(h)) return "rgba(255,255,255,1)";
    const n = parseInt(h, 16);
    return `rgba(${(n >>> 24) & 255},${(n >>> 16) & 255},${(n >>> 8) & 255},${((n & 255) / 255).toFixed(3)})`;
  }

  function splitColor(raw) {
    let h = String(raw || "#FFFFFF").replace("#", "");
    if (h.length === 3) h = h.split("").map((c) => c + c).join("");
    if (h.length === 6) h = "FF" + h;
    if (h.length !== 8 || !/^[0-9a-f]+$/i.test(h)) return { alpha: "FF", rgb: "#FFFFFF" };
    return { alpha: h.slice(0, 2).toUpperCase(), rgb: "#" + h.slice(2).toUpperCase() };
  }

  function joinColor(alpha, rgb) {
    return `#${alpha}${rgb.replace("#", "")}`;
  }

  function applyFont(el, size, shadow) {
    const weight = (el.weight ?? 400) >= 600 ? "700" : "400";
    ctx.font = `${weight} ${Math.max(4, size)}px ${el.mono ? MONO : FONT}`;
    ctx.textBaseline = "alphabetic";
    ctx.textAlign = "left";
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

  function measureFont(el, size) {
    const weight = (el.weight ?? 400) >= 600 ? "700" : "400";
    ctx.font = `${weight} ${Math.max(4, size)}px ${el.mono ? MONO : FONT}`;
  }

  function wrapText(text, maxWidth, maxLines) {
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

  function elementText(el) {
    return String(el.text ?? SAMPLE[el.field] ?? "");
  }

  function drawText(el, contentWidth, shadow, boxX, boxY) {
    const value = elementText(el);
    if (!value) return;
    let size = el.size ?? 36;
    const x = boxX + (el.x ?? 0);
    const top = boxY + (el.y ?? 0);
    const maxWidth = Math.max(20, (el.w ?? (contentWidth - (el.x ?? 0))));
    const maxLines = el.maxLines ?? 1;
    applyFont(el, size, shadow);
    let lines = wrapText(value, maxWidth, maxLines);
    if (el.autoShrink) {
      let guard = 0;
      while (lines.length > maxLines && guard < 10) {
        size *= 0.92;
        applyFont(el, size, shadow);
        lines = wrapText(value, maxWidth, maxLines);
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
    ctx.shadowOffsetY = 0;
  }

  function drawBadge(el, boxX, boxY) {
    const value = elementText(el);
    if (!value) return;
    const size = el.size ?? 34;
    applyFont(el, size, false);
    const padX = el.paddingX ?? 12;
    const padY = el.paddingY ?? 6;
    const w = ctx.measureText(value).width + padX * 2;
    const h = size + padY * 2;
    const x = boxX + (el.x ?? 0);
    const y = boxY + (el.y ?? 0);
    ctx.fillStyle = rgba(el.fill || "#E11D48");
    roundRect(ctx, x, y, w, h, el.radius ?? 10);
    ctx.fill();
    ctx.fillStyle = rgba(el.color || "#FFFFFF");
    ctx.fillText(value, x + padX, y + padY + size * 0.82);
  }

  function drawTemplateBody(template) {
    const W = template.design.w;
    const H = template.design.h;
    const pad = template.bg?.padding ?? 0;
    const bg = template.bg || {};

    ctx.save();
    roundRect(ctx, 0, 0, W, H, bg.radius ?? 0);
    ctx.clip();

    if (bg.gradient && bg.gradient.length) {
      const g = ctx.createLinearGradient(0, 0, 0, H);
      g.addColorStop(0, rgba(bg.gradient[0]));
      g.addColorStop(1, rgba(bg.gradient[bg.gradient.length - 1]));
      ctx.fillStyle = g;
      ctx.fillRect(0, 0, W, H);
    } else if (bg.fill) {
      ctx.fillStyle = rgba(bg.fill);
      ctx.fillRect(0, 0, W, H);
    }

    const boxX = pad;
    const boxY = pad;
    const contentW = W - pad * 2;
    const shadow = template.shadow !== false;

    for (const el of template.elements || []) {
      const type = el.type || "text";
      if (type === "line") {
        const lw = Math.max(el.w ?? el.size ?? 6, 1);
        const lh = Math.max(el.h ?? el.size ?? 6, 1);
        ctx.fillStyle = rgba(el.color || "#FFFFFF66");
        roundRect(ctx, boxX + (el.x ?? 0), boxY + (el.y ?? 0), lw, lh, Math.min(lw, lh) / 2);
        ctx.fill();
      } else if (type === "rect") {
        const rw = el.w ?? 40;
        const rh = el.h ?? 40;
        const rx = boxX + (el.x ?? 0);
        const ry = boxY + (el.y ?? 0);
        if (el.fill) {
          ctx.fillStyle = rgba(el.fill);
          roundRect(ctx, rx, ry, rw, rh, el.radius ?? 8);
          ctx.fill();
        }
        if (el.stroke) {
          ctx.strokeStyle = rgba(el.stroke);
          ctx.lineWidth = el.strokeWidth ?? 2;
          roundRect(ctx, rx, ry, rw, rh, el.radius ?? 8);
          ctx.stroke();
        }
      } else if (type === "badge") {
        drawBadge(el, boxX, boxY);
      } else {
        drawText(el, contentW, shadow, boxX, boxY);
      }
    }

    if (bg.stroke) {
      ctx.strokeStyle = rgba(bg.stroke);
      ctx.lineWidth = Math.max(1, bg.strokeWidth ?? 1);
      roundRect(ctx, 0, 0, W, H, bg.radius ?? 0);
      ctx.stroke();
    }
    ctx.restore();
  }

  function drawChecker(W, H) {
    const cell = 12;
    for (let y = 0; y < H; y += cell) {
      for (let x = 0; x < W; x += cell) {
        ctx.fillStyle = ((x / cell + y / cell) % 2 === 0) ? "#151c26" : "#10151d";
        ctx.fillRect(x, y, cell, cell);
      }
    }
  }

  function boundsOf(el) {
    const pad = current.bg?.padding ?? 0;
    const type = el.type || "text";
    const x = pad + (el.x ?? 0);
    const y = pad + (el.y ?? 0);
    if (type === "line") {
      return { x, y, w: Math.max(el.w ?? el.size ?? 6, 1), h: Math.max(el.h ?? el.size ?? 6, 1) };
    }
    if (type === "rect") {
      return { x, y, w: el.w ?? 40, h: el.h ?? 40 };
    }
    if (type === "badge") {
      const size = el.size ?? 34;
      measureFont(el, size);
      const w = ctx.measureText(elementText(el)).width + (el.paddingX ?? 12) * 2;
      return { x, y, w, h: size + (el.paddingY ?? 6) * 2 };
    }
    const size = el.size ?? 36;
    const contentW = current.design.w - pad * 2;
    const maxWidth = Math.max(20, el.w ?? (contentW - (el.x ?? 0)));
    measureFont(el, size);
    const lines = wrapText(elementText(el), maxWidth, el.maxLines ?? 1);
    const h = Math.max(1, lines.length) * size * 1.22;
    return { x, y, w: maxWidth, h };
  }

  function drawBoxes() {
    (current.elements || []).forEach((el, i) => {
      if (i === selectedIndex) return;
      const b = boundsOf(el);
      ctx.save();
      ctx.strokeStyle = "rgba(77,163,255,.38)";
      ctx.lineWidth = 1;
      ctx.setLineDash([4, 4]);
      ctx.strokeRect(b.x - 1, b.y - 1, b.w + 2, b.h + 2);
      ctx.setLineDash([]);
      ctx.fillStyle = "rgba(77,163,255,.75)";
      ctx.font = "10px " + MONO;
      ctx.fillText(String(i + 1), b.x - 1, b.y - 4);
      ctx.restore();
    });
  }

  function drawSelection() {
    if (selectedIndex < 0) return;
    const el = current.elements[selectedIndex];
    if (!el) return;
    const b = boundsOf(el);
    ctx.save();
    ctx.strokeStyle = "rgba(255,196,0,.95)";
    ctx.lineWidth = 1.6;
    ctx.setLineDash([7, 5]);
    ctx.strokeRect(b.x - 2, b.y - 2, b.w + 4, b.h + 4);
    ctx.setLineDash([]);
    ctx.fillStyle = "#FFC400";
    [[b.x, b.y], [b.x + b.w, b.y], [b.x, b.y + b.h], [b.x + b.w, b.y + b.h]].forEach(([x, y]) => {
      ctx.beginPath();
      ctx.arc(x, y, 3.4, 0, Math.PI * 2);
      ctx.fill();
    });
    ctx.restore();
  }

  function drawDesign() {
    if (!current) return;
    const W = current.design.w;
    const H = current.design.h;
    const dpr = Math.min(2, window.devicePixelRatio || 1);
    const pxW = Math.round(W * dpr);
    const pxH = Math.round(H * dpr);
    if (canvas.width !== pxW || canvas.height !== pxH) {
      canvas.width = pxW;
      canvas.height = pxH;
    }
    canvas.style.aspectRatio = `${W} / ${H}`;
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.clearRect(0, 0, W, H);
    drawChecker(W, H);
    drawTemplateBody(current);
    if (showBoxes) drawBoxes();
    drawSelection();
    $("#stageName").textContent = current.name || "未命名模板";
    $("#stageSize").textContent = `${W} × ${H}`;
    updateStageHint();
  }

  function updateStageHint() {
    const el = current.elements[selectedIndex];
    const hint = $("#stageHint");
    if (!el) {
      hint.textContent = `${(current.elements || []).length} 个元素`;
      return;
    }
    const b = boundsOf(el);
    hint.textContent = `x ${Math.round(el.x ?? 0)} · y ${Math.round(el.y ?? 0)} · ${Math.round(b.w)}×${Math.round(b.h)}`;
  }

  /* ---------- 命中与拖动 ---------- */

  function pointToDesign(ev) {
    const rect = canvas.getBoundingClientRect();
    return {
      x: (ev.clientX - rect.left) * (current.design.w / rect.width),
      y: (ev.clientY - rect.top) * (current.design.h / rect.height),
    };
  }

  function hitTest(pt) {
    const els = current.elements || [];
    for (let i = els.length - 1; i >= 0; i--) {
      const b = boundsOf(els[i]);
      if (pt.x >= b.x - 3 && pt.x <= b.x + b.w + 3 && pt.y >= b.y - 3 && pt.y <= b.y + b.h + 3) return i;
    }
    return -1;
  }

  canvas.addEventListener("pointerdown", (ev) => {
    if (ev.button !== 0) return;
    const pt = pointToDesign(ev);
    const index = hitTest(pt);
    if (index < 0) {
      selectedIndex = -1;
      drawDesign();
      buildInspector();
      buildElementList();
      return;
    }
    selectedIndex = index;
    const el = current.elements[index];
    drag = {
      index,
      startX: pt.x,
      startY: pt.y,
      origX: el.x ?? 0,
      origY: el.y ?? 0,
    };
    canvas.setPointerCapture(ev.pointerId);
    canvas.classList.add("dragging");
    drawDesign();
    buildInspector();
    buildElementList();
    ev.preventDefault();
  });

  canvas.addEventListener("pointermove", (ev) => {
    if (!drag || drag.index !== selectedIndex) return;
    const pt = pointToDesign(ev);
    const el = current.elements[selectedIndex];
    if (!el) return;
    const step = ev.shiftKey ? 1 : 1;
    el.x = Math.round((drag.origX + (pt.x - drag.startX)) / step) * step;
    el.y = Math.round((drag.origY + (pt.y - drag.startY)) / step) * step;
    syncNumberInputs();
    drawDesign();
    ev.preventDefault();
  });

  function endDrag(ev) {
    if (!drag) return;
    drag = null;
    canvas.classList.remove("dragging");
    try { canvas.releasePointerCapture(ev.pointerId); } catch { /* noop */ }
  }

  canvas.addEventListener("pointerup", endDrag);
  canvas.addEventListener("pointercancel", endDrag);

  /* ---------- 表单辅助 ---------- */

  function row(labelText, control) {
    const div = document.createElement("div");
    div.className = "row";
    const label = document.createElement("label");
    label.textContent = labelText;
    div.append(label, control);
    return div;
  }

  function textInput(value, onInput, type = "text") {
    const input = document.createElement("input");
    input.type = type;
    input.value = value ?? "";
    input.addEventListener("input", () => onInput(input.value));
    return input;
  }

  function numberInput(value, onInput, step = 1, min) {
    const input = document.createElement("input");
    input.type = "number";
    input.step = String(step);
    if (min !== undefined) input.min = String(min);
    input.value = Number.isFinite(value) ? String(value) : "";
    input.addEventListener("input", () => {
      const n = input.valueAsNumber;
      if (Number.isFinite(n)) onInput(n);
    });
    return input;
  }

  function selectInput(value, options, onChange) {
    const select = document.createElement("select");
    for (const option of options) {
      if (Array.isArray(option)) {
        const group = document.createElement("optgroup");
        group.label = option[0];
        for (const item of option[1]) {
          const opt = document.createElement("option");
          opt.value = item;
          opt.textContent = item;
          group.appendChild(opt);
        }
        select.appendChild(group);
      } else {
        const opt = document.createElement("option");
        opt.value = option.value ?? option;
        opt.textContent = option.label ?? option;
        select.appendChild(opt);
      }
    }
    select.value = value ?? "";
    if (select.value === "" && select.options.length) select.selectedIndex = 0;
    select.addEventListener("change", () => onChange(select.value));
    return select;
  }

  function checkInput(checked, onChange, labelText) {
    const label = document.createElement("label");
    label.className = "check";
    const input = document.createElement("input");
    input.type = "checkbox";
    input.checked = !!checked;
    input.addEventListener("change", () => onChange(input.checked));
    label.append(input, document.createTextNode(labelText));
    return label;
  }

  function colorInput(get, set) {
    const pair = document.createElement("div");
    pair.className = "color-pair";
    const text = document.createElement("input");
    text.type = "text";
    text.value = get() ?? "";
    text.spellcheck = false;
    const picker = document.createElement("input");
    picker.type = "color";
    picker.value = splitColor(get()).rgb;
    text.addEventListener("input", () => {
      set(text.value.trim());
      picker.value = splitColor(text.value).rgb;
      drawDesign();
    });
    picker.addEventListener("input", () => {
      const alpha = splitColor(text.value).alpha;
      const raw = joinColor(alpha, picker.value);
      text.value = raw;
      set(raw);
      drawDesign();
    });
    pair.append(text, picker);
    return pair;
  }

  /* ---------- 属性面板 ---------- */

  function buildInspector() {
    const host = $("#inspector");
    host.innerHTML = "";
    if (!current) return;
    if (!current.bg) current.bg = {};

    /* 模板级 */
    const templateGroup = document.createElement("div");
    templateGroup.className = "inspector-group";
    templateGroup.innerHTML = "<h3>模板</h3>";
    templateGroup.append(
      row("名称", textInput(current.name, (v) => { current.name = v; $("#stageName").textContent = v || "未命名模板"; })),
      row("分类", textInput(current.category, (v) => { current.category = v; })),
      row("锚点", selectInput(current.anchor || "BOTTOM_LEFT", ANCHORS, (v) => { current.anchor = v; })),
      row("宽度比", numberInput(current.widthRatio ?? 0.9, (v) => { current.widthRatio = v; }, 0.01, 0.1)),
      row("边距", numberInput(current.margin ?? 0.03, (v) => { current.margin = v; }, 0.01, 0)),
      row("画布宽", numberInput(current.design.w, (v) => { current.design.w = Math.max(100, Math.round(v)); drawDesign(); buildInspector(); }, 1, 100)),
      row("画布高", numberInput(current.design.h, (v) => { current.design.h = Math.max(60, Math.round(v)); drawDesign(); buildInspector(); }, 1, 60)),
      row("背景", selectInput(bgMode(), [
        { value: "fill", label: "纯色" },
        { value: "gradient", label: "纵向渐变" },
        { value: "none", label: "透明" },
      ], (v) => {
        current.bg = current.bg || {};
        if (v === "fill") {
          delete current.bg.gradient;
          if (!current.bg.fill) current.bg.fill = "#000000B3";
        } else if (v === "gradient") {
          delete current.bg.fill;
          if (!current.bg.gradient) current.bg.gradient = ["#00000000", "#B8000000"];
        } else {
          delete current.bg.fill;
          delete current.bg.gradient;
        }
        drawDesign();
        buildInspector();
      })),
    );

    if (bgMode() === "fill") {
      templateGroup.append(row("底色", colorInput(() => current.bg.fill, (v) => { current.bg.fill = v; })));
    } else if (bgMode() === "gradient") {
      templateGroup.append(
        row("渐变起", colorInput(() => current.bg.gradient[0], (v) => { current.bg.gradient[0] = v; })),
        row("渐变止", colorInput(() => current.bg.gradient[current.bg.gradient.length - 1], (v) => { current.bg.gradient[current.bg.gradient.length - 1] = v; })),
      );
    }

    templateGroup.append(
      row("圆角", numberInput(current.bg.radius ?? 0, (v) => { current.bg.radius = v; }, 1, 0)),
      row("内边距", numberInput(current.bg.padding ?? 0, (v) => { current.bg.padding = v; drawDesign(); }, 1, 0)),
      row("描边色", colorInput(() => current.bg.stroke || "#33FFFFFF", (v) => { current.bg.stroke = v; })),
      row("描边宽", numberInput(current.bg.strokeWidth ?? 1, (v) => { current.bg.strokeWidth = v; }, 0.5, 0)),
      row("阴影", checkInput(current.shadow !== false, (v) => { current.shadow = v; drawDesign(); }, "文字阴影")),
    );
    host.appendChild(templateGroup);

    /* 元素级 */
    const el = current.elements?.[selectedIndex];
    if (!el) {
      const empty = document.createElement("div");
      empty.className = "empty";
      empty.textContent = "未选中元素。点击画布上的水印元素，或在左侧列表里选择。";
      host.appendChild(empty);
      return;
    }

    const group = document.createElement("div");
    group.className = "inspector-group";
    group.innerHTML = "<h3>元素</h3>";

    const type = el.type || "text";
    group.append(
      row("类型", selectInput(type, [
        { value: "text", label: "文本" },
        { value: "badge", label: "徽章" },
        { value: "line", label: "线" },
        { value: "rect", label: "矩形" },
      ], (v) => {
        el.type = v;
        if (v === "text" || v === "badge") {
          el.text = el.text ?? "新文本";
          el.size = el.size ?? 32;
          el.color = el.color ?? "#FFFFFF";
        }
        if (v === "badge") {
          el.fill = el.fill ?? "#E11D48";
          el.paddingX = el.paddingX ?? 12;
          el.paddingY = el.paddingY ?? 6;
          el.radius = el.radius ?? 10;
        }
        if (v === "line") {
          delete el.field; delete el.text;
          el.w = el.w ?? 200;
          el.h = el.h ?? 2;
          el.color = el.color ?? "#FFFFFF66";
        }
        if (v === "rect") {
          el.w = el.w ?? 120;
          el.h = el.h ?? 60;
          el.fill = el.fill ?? "#FFFFFF22";
          el.radius = el.radius ?? 8;
        }
        drawDesign(); buildInspector(); buildElementList();
      })),
      row("x", numberInput(el.x ?? 0, (v) => { el.x = v; drawDesign(); })),
      row("y", numberInput(el.y ?? 0, (v) => { el.y = v; drawDesign(); })),
    );

    if (type === "rect" || type === "line" || type === "badge") {
      if (type !== "badge") {
        group.append(
          row("宽", numberInput(el.w ?? (type === "line" ? 200 : 40), (v) => { el.w = v; drawDesign(); })),
          row("高", numberInput(el.h ?? (type === "line" ? 2 : 40), (v) => { el.h = v; drawDesign(); })),
        );
      }
    }

    if (type !== "line") {
      group.append(row("字号", numberInput(el.size ?? 32, (v) => { el.size = v; drawDesign(); }, 1, 4)));
    }

    if (type === "text" || type === "badge") {
      const useField = !!el.field;
      group.append(
        row("内容", selectInput(useField ? "field" : "static", [
          { value: "static", label: "静态文案" },
          { value: "field", label: "绑定字段" },
        ], (v) => {
          if (v === "field") {
            delete el.text;
            if (!el.field) el.field = "address";
          } else {
            delete el.field;
            if (!el.text) el.text = "新文本";
          }
          drawDesign(); buildInspector(); buildElementList();
        })),
      );
      if (useField) {
        group.append(row("字段", selectInput(el.field, FIELD_GROUPS, (v) => { el.field = v; drawDesign(); buildElementList(); })));
      } else {
        group.append(row("文案", textInput(el.text ?? "", (v) => { el.text = v; drawDesign(); buildElementList(); })));
      }
      group.append(row("颜色", colorInput(() => el.color || "#FFFFFF", (v) => { el.color = v; })));
      if (type === "text") {
        group.append(
          row("字重", selectInput(String(el.weight ?? 400), [
            { value: "400", label: "常规 400" },
            { value: "600", label: "中粗 600" },
            { value: "700", label: "粗体 700" },
          ], (v) => { el.weight = Number(v); drawDesign(); })),
          row("对齐", selectInput(el.align || "left", [
            { value: "left", label: "左对齐" },
            { value: "center", label: "居中" },
            { value: "right", label: "右对齐" },
          ], (v) => { el.align = v; drawDesign(); })),
          row("最大行", numberInput(el.maxLines ?? 1, (v) => { el.maxLines = Math.max(1, Math.round(v)); drawDesign(); }, 1, 1)),
          row("宽度", numberInput(el.w ?? 0, (v) => { el.w = v; drawDesign(); }, 1, 1)),
          row("自动缩字", checkInput(!!el.autoShrink, (v) => { el.autoShrink = v; drawDesign(); }, "超行缩小")),
          row("等宽字体", checkInput(!!el.mono, (v) => { el.mono = v; drawDesign(); }, "数字对齐")),
        );
      }
      if (type === "badge") {
        group.append(
          row("底色", colorInput(() => el.fill || "#E11D48", (v) => { el.fill = v; })),
          row("左右内距", numberInput(el.paddingX ?? 12, (v) => { el.paddingX = v; drawDesign(); }, 1, 0)),
          row("上下内距", numberInput(el.paddingY ?? 6, (v) => { el.paddingY = v; drawDesign(); }, 1, 0)),
          row("圆角", numberInput(el.radius ?? 10, (v) => { el.radius = v; drawDesign(); }, 1, 0)),
        );
      }
    }

    if (type === "line") {
      group.append(row("颜色", colorInput(() => el.color || "#FFFFFF66", (v) => { el.color = v; })));
    }

    if (type === "rect") {
      group.append(
        row("填充", colorInput(() => el.fill || "#FFFFFF22", (v) => { el.fill = v; })),
        row("圆角", numberInput(el.radius ?? 8, (v) => { el.radius = v; drawDesign(); }, 1, 0)),
        row("描边色", colorInput(() => el.stroke || "#FFFFFF44", (v) => { el.stroke = v; })),
        row("描边宽", numberInput(el.strokeWidth ?? 1, (v) => { el.strokeWidth = v; drawDesign(); }, 0.5, 0)),
      );
    }

    host.appendChild(group);
  }

  function bgMode() {
    if (current.bg?.gradient?.length) return "gradient";
    if (current.bg?.fill) return "fill";
    return "none";
  }

  function syncNumberInputs() {
    const el = current.elements[selectedIndex];
    if (!el) return;
    const rows = $("#inspector").querySelectorAll(".row");
    for (const rowEl of rows) {
      const label = rowEl.querySelector("label")?.textContent;
      const input = rowEl.querySelector('input[type="number"]');
      if (!input) continue;
      if (label === "x") input.value = String(Math.round(el.x ?? 0));
      if (label === "y") input.value = String(Math.round(el.y ?? 0));
    }
  }

  /* ---------- 左侧：模板与元素 ---------- */

  function buildSelect() {
    const select = $("#templateSelect");
    select.innerHTML = "";
    const builtin = all.filter((t) => !isMine(t.id));
    const custom = all.filter((t) => isMine(t.id));
    const groups = [["内置模板", builtin], ["我的模板", custom]];
    for (const [label, list] of groups) {
      if (!list.length) continue;
      const group = document.createElement("optgroup");
      group.label = label;
      for (const t of list) {
        const option = document.createElement("option");
        option.value = t.id;
        option.textContent = t.name || t.id;
        group.appendChild(option);
      }
      select.appendChild(group);
    }
    if (currentId) select.value = currentId;
  }

  function buildElementList() {
    const list = $("#elementList");
    list.innerHTML = "";
    const els = current.elements || [];
    $("#elementCount").textContent = `${els.length} 个`;
    els.forEach((el, i) => {
      const li = document.createElement("li");
      li.className = i === selectedIndex ? "active" : "";
      const type = document.createElement("span");
      type.className = "type";
      type.textContent = ({ text: "T", badge: "B", line: "—", rect: "▭" })[el.type || "text"];
      const label = document.createElement("span");
      label.className = "label";
      label.textContent = summaryOf(el);
      const order = document.createElement("span");
      order.className = "order";
      order.append(
        miniButton("↑", () => moveElement(i, -1)),
        miniButton("↓", () => moveElement(i, 1)),
        miniButton("×", () => removeElement(i)),
      );
      li.append(type, label, order);
      li.addEventListener("click", (ev) => {
        if (ev.target.closest("button")) return;
        selectedIndex = i;
        drawDesign();
        buildInspector();
        buildElementList();
      });
      list.appendChild(li);
    });
  }

  function summaryOf(el) {
    const type = el.type || "text";
    if (type === "line") return "分隔线";
    if (type === "rect") return "矩形";
    const value = el.field ? `字段 · ${el.field}` : (el.text || "空文案");
    return value;
  }

  function miniButton(text, onClick) {
    const button = document.createElement("button");
    button.type = "button";
    button.textContent = text;
    button.addEventListener("click", (ev) => {
      ev.stopPropagation();
      onClick();
    });
    return button;
  }

  function moveElement(index, delta) {
    const target = index + delta;
    const els = current.elements;
    if (target < 0 || target >= els.length) return;
    [els[index], els[target]] = [els[target], els[index]];
    selectedIndex = target;
    drawDesign();
    buildInspector();
    buildElementList();
  }

  function removeElement(index) {
    current.elements.splice(index, 1);
    selectedIndex = -1;
    drawDesign();
    buildInspector();
    buildElementList();
  }

  function addElement(type) {
    const pad = current.bg?.padding ?? 0;
    const base = { x: pad + 8, y: pad + (current.elements.length ? current.elements[current.elements.length - 1].y + 44 : 0) };
    let el;
    if (type === "text") {
      el = { type: "text", text: "新文本", x: base.x, y: base.y, w: Math.max(120, current.design.w - pad * 2 - 16), size: 32, color: "#FFFFFF", weight: 400, maxLines: 1 };
    } else if (type === "badge") {
      el = { type: "badge", text: "标签", x: base.x, y: base.y, size: 24, fill: "#E11D48", color: "#FFFFFF", paddingX: 12, paddingY: 6, radius: 10 };
    } else if (type === "line") {
      el = { type: "line", x: base.x, y: base.y, w: Math.max(200, current.design.w - pad * 2 - 16), h: 2, color: "#FFFFFF66" };
    } else {
      el = { type: "rect", x: base.x, y: base.y, w: 120, h: 60, fill: "#FFFFFF22", radius: 8, stroke: "#FFFFFF44", strokeWidth: 1 };
    }
    current.elements = current.elements || [];
    current.elements.push(el);
    selectedIndex = current.elements.length - 1;
    drawDesign();
    buildInspector();
    buildElementList();
  }

  /* ---------- 顶部动作 ---------- */

  function selectTemplate(id) {
    const found = all.find((t) => t.id === id);
    if (!found) return;
    currentId = id;
    current = clone(found);
    original = clone(found);
    selectedIndex = current.elements?.length ? 0 : -1;
    drawDesign();
    buildInspector();
    buildElementList();
  }

  function saveAs() {
    const name = window.prompt("给这套模板起个名字", `${current.name || "未命名"} 副本`);
    if (!name || !name.trim()) return;
    const copy = clone(current);
    copy.id = "custom_" + Date.now().toString(36);
    copy.name = name.trim();
    copy.category = copy.category || "我的模板";
    copy.desc = copy.desc || "在模板编辑器中创建";
    mine.push(copy);
    persistMine();
    currentId = copy.id;
    rebuildAll(copy.id);
    current = clone(copy);
    original = clone(copy);
    selectedIndex = copy.elements?.length ? 0 : -1;
    drawDesign();
    buildInspector();
    buildElementList();
    toast("已保存到本机浏览器");
  }

  function updateMine() {
    if (!isMine(currentId)) {
      toast("当前是内置模板，请用「另存」创建自己的模板");
      return;
    }
    const index = mine.findIndex((t) => t.id === currentId);
    if (index < 0) return;
    mine[index] = clone(current);
    persistMine();
    rebuildAll(currentId);
    original = clone(current);
    toast("已更新我的模板");
  }

  function resetTemplate() {
    if (!original) return;
    current = clone(original);
    selectedIndex = current.elements?.length ? 0 : -1;
    drawDesign();
    buildInspector();
    buildElementList();
    toast("已还原到载入时的版本");
  }

  function downloadJson() {
    const text = JSON.stringify(current, null, 2);
    const blob = new Blob([text], { type: "application/json" });
    const url = URL.createObjectURL(blob);
    const a = document.createElement("a");
    a.href = url;
    a.download = `${current.id || "template"}.json`;
    a.click();
    setTimeout(() => URL.revokeObjectURL(url), 2000);
    toast("已下载模板 JSON");
  }

  async function copyJson() {
    const text = JSON.stringify(current, null, 2);
    try {
      await navigator.clipboard.writeText(text);
      toast("模板 JSON 已复制");
    } catch {
      const area = document.createElement("textarea");
      area.value = text;
      area.style.position = "fixed";
      area.style.opacity = "0";
      document.body.appendChild(area);
      area.select();
      try {
        document.execCommand("copy");
        toast("模板 JSON 已复制");
      } catch {
        toast("复制失败，请用「下载 JSON」");
      }
      area.remove();
    }
  }

  function toast(text) {
    const el = $("#toast");
    el.textContent = text;
    el.classList.add("show");
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => el.classList.remove("show"), 2200);
  }

  /* ---------- 启动 ---------- */

  rebuildAll(mine[0]?.id);
  const first = all[0];
  if (first) {
    currentId = currentId || first.id;
    current = clone(all.find((t) => t.id === currentId) || first);
    original = clone(current);
    selectedIndex = current.elements?.length ? 0 : -1;
  }

  $("#templateSelect").addEventListener("change", (ev) => selectTemplate(ev.target.value));
  $("#btnSaveAs").addEventListener("click", saveAs);
  $("#btnSaveAs2").addEventListener("click", saveAs);
  $("#btnUpdate").addEventListener("click", updateMine);
  $("#btnReset").addEventListener("click", resetTemplate);
  $("#btnExport").addEventListener("click", downloadJson);
  $("#btnCopy").addEventListener("click", copyJson);
  $("#chkBoxes").addEventListener("change", (ev) => {
    showBoxes = ev.target.checked;
    drawDesign();
  });

  document.querySelectorAll(".ed-add").forEach((button) => {
    button.addEventListener("click", () => addElement(button.dataset.add));
  });

  window.addEventListener("resize", () => drawDesign());

  if (current) {
    buildSelect();
    buildElementList();
    buildInspector();
    drawDesign();
  } else {
    toast("没有找到模板数据");
  }
})();