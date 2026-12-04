/*!
 * canvas.js — canvas widget layer (HTML prototype / definition vehicle).
 *
 * Renders a scene spec (demos/*.json) on a full-window <canvas> and makes the
 * widgets interactive. This file defines the semantics that the Nim/SDL build
 * (sdl/nim/src/widgets.nim) mirrors 1:1 — keep the two in sync.
 *
 * Text input rides the native hidden <textarea> (summons the mobile keyboard,
 * gives caret/selection/arrows/IME for free); the canvas only renders it.
 */
(function () {
  'use strict';

  // ---- shared, mirrored helpers (keep in sync with widgets.nim) ----
  var FAMILY = 'sans-serif';        // Pango side uses "sans"
  var LINE_H = 1.3;                 // default line height multiplier

  function parseColor(hex) {
    var h = String(hex || '').trim().replace('#', '');
    if (h.length === 3) h = h[0] + h[0] + h[1] + h[1] + h[2] + h[2];
    var r = parseInt(h.substr(0, 2), 16) || 0;
    var g = parseInt(h.substr(2, 2), 16) || 0;
    var b = parseInt(h.substr(4, 2), 16) || 0;
    var a = h.length >= 8 ? (parseInt(h.substr(6, 2), 16) || 0) / 255 : 1;
    return { r: r, g: g, b: b, a: a };
  }
  function css(c) { return 'rgba(' + c.r + ',' + c.g + ',' + c.b + ',' + c.a + ')'; }

  function clamp(v, lo, hi) { return v < lo ? lo : (v > hi ? hi : v); }

  // Greedy word wrap (mirrored in widgets.nim).
  function wrap(text, maxW, measure) {
    var words = String(text).split(/\s+/).filter(Boolean);
    var lines = [], cur = '';
    for (var i = 0; i < words.length; i++) {
      var cand = cur ? cur + ' ' + words[i] : words[i];
      if (!cur || measure(cand).width <= maxW) cur = cand;
      else { lines.push(cur); cur = words[i]; }
    }
    if (cur) lines.push(cur);
    return lines.length ? lines : [''];
  }

  // ---- theme (mirrored in widgets.nim) ----
  var THEME = {
    boxBg: '#ffffff', boxBgA: 0.06,
    boxBorder: '#ffffff', boxBorderA: 0.20,
    focusBorder: '#5aa2ff',
    placeholder: '#e8eef7', placeholderA: 0.45,
    caret: '#e8eef7',
    selection: '#5aa2ff', selectionA: 0.40,
    buttonNormal: '#2e4159',
    buttonHover: '#3a5472',
    buttonPress: '#24324a',
    buttonLabel: '#f2f6fb',
    padX: 10, padY: 8
  };
  function tint(base, a) { var c = parseColor(base); c.a = a; return c; }

  // ---- app ----
  function CanvasWidgetApp(canvas, scene) {
    this.canvas = canvas;
    this.ctx = canvas.getContext('2d');
    this.scene = scene;
    this.cssW = 0; this.cssH = 0; this.dpr = 1;
    this.logW = 0; this.logH = 0; this.ox = 0; this.oy = 0; this.s = 1;
    this.widgets = [];
    this.focused = null;
    this.hasTouch = false;
    this.hasMouse = true;
    this.pointer = { x: 0, y: 0, down: false, dragging: null };
    this._raf = null;
    this._makeHiddenInput();
  }

  CanvasWidgetApp.prototype = {
    start: function () {
      var self = this;
      this._buildWidgets();
      this.resize();
      window.addEventListener('resize', function () { self.resize(); });
      window.addEventListener('orientationchange', function () { self.resize(); });
      this.canvas.addEventListener('pointerdown', function (e) { self._onDown(e); });
      this.canvas.addEventListener('pointermove', function (e) { self._onMove(e); });
      this.canvas.addEventListener('pointerup', function (e) { self._onUp(e); });
      this.canvas.addEventListener('pointercancel', function (e) { self._onUp(e); });
      this._loop();
    },

    // ---- widget model ----
    _buildWidgets: function () {
      var list = this.scene.widgets || [];
      this.widgets = list.map(function (w) {
        return {
          id: w.id, type: w.type,
          x: num(w.x, 0), y: num(w.y, 0), w: num(w.w, 0.2), h: num(w.h, 0.1),
          align: w.align || 'left',
          size: num(w.size, 14), color: w.color || '#ffffff',
          lineHeight: num(w.lineHeight, LINE_H),
          text: w.text || '', label: w.label || '',
          value: w.value || '', placeholder: w.placeholder || '',
          focused: false, hovered: false, pressed: false,
          selStart: 0, selEnd: 0, clicks: 0,
          rect: { x: 0, y: 0, w: 0, h: 0 }
        };
      });
      function num(v, d) { var n = parseFloat(v); return isNaN(n) ? d : n; }
    },

    // ---- layout ----
    resize: function () {
      var c = this.canvas;
      this.cssW = window.innerWidth || document.documentElement.clientWidth || 1;
      this.cssH = window.innerHeight || document.documentElement.clientHeight || 1;
      this.dpr = Math.min(window.devicePixelRatio || 1, 2);
      c.style.width = this.cssW + 'px';
      c.style.height = this.cssH + 'px';
      c.width = Math.max(1, Math.round(this.cssW * this.dpr));
      c.height = Math.max(1, Math.round(this.cssH * this.dpr));
      this._relayout();
      this._positionHiddenInput();
    },

    _relayout: function () {
      var sc = this.scene;
      var portrait = this.cssH > this.cssW;
      var logical = (sc.logical && (portrait ? sc.logical.portrait : sc.logical.landscape)) ||
        (sc.logical && sc.logical.landscape) || { w: 640, h: 480 };
      this.logW = logical.w; this.logH = logical.h;
      this.s = Math.min(this.cssW / this.logW, this.cssH / this.logH);
      this.ox = (this.cssW - this.logW * this.s) / 2;
      this.oy = (this.cssH - this.logH * this.s) / 2;
      for (var i = 0; i < this.widgets.length; i++) {
        var w = this.widgets[i];
        w.rect.x = w.x * this.logW;
        w.rect.y = w.y * this.logH;
        w.rect.w = w.w * this.logW;
        w.rect.h = w.h * this.logH;
      }
    },

    // ---- text helpers ----
    _setFont: function (w) { this.ctx.font = w.size + 'px ' + FAMILY; },
    _measure: function (w, text) {
      this._setFont(w);
      return this.ctx.measureText(text).width;
    },
    _linePx: function (w) { return w.size * w.lineHeight; },
    // ---- render ----
    render: function () {
      var ctx = this.ctx;
      ctx.setTransform(this.dpr, 0, 0, this.dpr, 0, 0);
      ctx.fillStyle = '#0d1117';   // letterbox bars
      ctx.fillRect(0, 0, this.cssW, this.cssH);
      ctx.translate(this.ox, this.oy);
      ctx.scale(this.s, this.s);
      ctx.fillStyle = this.scene.background || '#1a2230';
      ctx.fillRect(0, 0, this.logW, this.logH);
      for (var i = 0; i < this.widgets.length; i++) this._draw(this.widgets[i]);
    },

    _draw: function (w) {
      switch (w.type) {
        case 'text': this._drawLabel(w); break;
        case 'paragraph': this._drawParagraph(w); break;
        case 'text-field': this._drawField(w); break;
        case 'text-area': this._drawArea(w); break;
        case 'button': this._drawButton(w); break;
      }
    },

    _textLines: function (w) {
      var self = this;
      var lines = wrap(w.text, w.rect.w, function (t) { return { width: self._measure(w, t) }; });
      return lines.map(function (l) { return { text: l, width: self._measure(w, l) }; });
    },

    _drawTextLines: function (w, color) {
      var ctx = this.ctx;
      var lines = this._textLines(w);
      var lh = this._linePx(w);
      ctx.fillStyle = color;
      ctx.textBaseline = 'top';
      ctx.textAlign = 'left';
      this._setFont(w);
      for (var i = 0; i < lines.length; i++) {
        var x = w.rect.x;
        if (w.align === 'center') x = w.rect.x + (w.rect.w - lines[i].width) / 2;
        else if (w.align === 'right') x = w.rect.x + w.rect.w - lines[i].width;
        ctx.fillText(lines[i].text, x, w.rect.y + i * lh);
      }
    },

    _drawLabel: function (w) { this._drawTextLines(w, w.color); },
    _drawParagraph: function (w) { this._drawTextLines(w, w.color); },

    _roundRect: function (x, y, w, h, r) {
      var ctx = this.ctx;
      r = Math.max(0, Math.min(r, w / 2, h / 2));
      ctx.beginPath();
      ctx.moveTo(x + r, y);
      ctx.arcTo(x + w, y, x + w, y + h, r);
      ctx.arcTo(x + w, y + h, x, y + h, r);
      ctx.arcTo(x, y + h, x, y, r);
      ctx.arcTo(x, y, x + w, y, r);
      ctx.closePath();
    },

    _drawField: function (w) {
      var ctx = this.ctx;
      var r = w.rect, radius = Math.min(8, r.h / 2);
      this._roundRect(r.x, r.y, r.w, r.h, radius);
      ctx.fillStyle = css(tint(THEME.boxBg, THEME.boxBgA));
      ctx.fill();
      ctx.lineWidth = 1.5;
      ctx.strokeStyle = w.focused ? THEME.focusBorder : css(tint(THEME.boxBorder, THEME.boxBorderA));
      ctx.stroke();

      var text = w.value || w.placeholder;
      var isPlaceholder = !w.value;
      var innerX = r.x + THEME.padX;
      var innerY = r.y + (r.h - this._linePx(w)) / 2;
      var color = isPlaceholder ? css(tint(THEME.placeholder, THEME.placeholderA)) : w.color;
      this._setFont(w);
      this._drawSelection(w, innerX, innerY, this._linePx(w));
      ctx.fillStyle = color;
      ctx.textBaseline = 'top';
      ctx.textAlign = 'left';
      ctx.fillText(text, innerX, innerY);
      if (w.focused) this._drawCaret(w, innerX, innerY, this._linePx(w));
    },

    _drawArea: function (w) {
      var ctx = this.ctx;
      var r = w.rect, radius = Math.min(8, r.h / 2);
      this._roundRect(r.x, r.y, r.w, r.h, radius);
      ctx.fillStyle = css(tint(THEME.boxBg, THEME.boxBgA));
      ctx.fill();
      ctx.lineWidth = 1.5;
      ctx.strokeStyle = w.focused ? THEME.focusBorder : css(tint(THEME.boxBorder, THEME.boxBorderA));
      ctx.stroke();

      var text = w.value || w.placeholder;
      var isPlaceholder = !w.value;
      var innerX = r.x + THEME.padX;
      var innerY = r.y + THEME.padY;
      var color = isPlaceholder ? css(tint(THEME.placeholder, THEME.placeholderA)) : w.color;
      var maxW = r.w - THEME.padX * 2;
      var self = this;
      var lines = wrap(text, maxW, function (t) { return { width: self._measure(w, t) }; });
      var lh = this._linePx(w);

      ctx.save();
      this._roundRect(r.x, r.y, r.w, r.h, radius);
      ctx.clip();
      this._setFont(w);
      ctx.fillStyle = color;
      ctx.textBaseline = 'top';
      ctx.textAlign = 'left';
      for (var i = 0; i < lines.length; i++) {
        ctx.fillText(lines[i], innerX, innerY + i * lh);
      }
      this._drawSelection(w, innerX, innerY, lh);
      if (w.focused) this._drawCaret(w, innerX, innerY, lh);
      ctx.restore();
    },

    _drawSelection: function (w, x, y, h) {
      var a = Math.min(w.selStart, w.selEnd), b = Math.max(w.selStart, w.selEnd);
      if (a === b) return;
      var text = w.value || w.placeholder;
      var xa = x + this._measure(w, text.slice(0, a));
      var xb = x + this._measure(w, text.slice(0, b));
      this.ctx.fillStyle = css(tint(THEME.selection, THEME.selectionA));
      this.ctx.fillRect(xa, y, xb - xa, h);
    },

    _drawCaret: function (w, x, y, h) {
      var text = w.value || w.placeholder;
      var cx = x + this._measure(w, text.slice(0, w.selEnd));
      this.ctx.fillStyle = THEME.caret;
      this.ctx.fillRect(cx, y, 1.5, h);
    },

    _drawButton: function (w) {
      var ctx = this.ctx;
      var r = w.rect, radius = Math.min(10, r.h / 2);
      this._roundRect(r.x, r.y, r.w, r.h, radius);
      var bg = w.pressed ? THEME.buttonPress : (w.hovered ? THEME.buttonHover : THEME.buttonNormal);
      ctx.fillStyle = bg;
      ctx.fill();
      if (w.focused) {
        ctx.lineWidth = 1.5;
        ctx.strokeStyle = THEME.focusBorder;
        ctx.stroke();
      }
      this._setFont(w);
      ctx.fillStyle = THEME.buttonLabel;
      ctx.textBaseline = 'middle';
      ctx.textAlign = 'center';
      ctx.fillText(w.label, r.x + r.w / 2, r.y + r.h / 2);
    },
    // ---- input: pointer ----
    _toLogical: function (clientX, clientY) {
      return { x: (clientX - this.ox) / this.s, y: (clientY - this.oy) / this.s };
    },
    _hit: function (w, p) {
      var r = w.rect;
      return p.x >= r.x && p.x <= r.x + r.w && p.y >= r.y && p.y <= r.y + r.h;
    },
    _isEditable: function (w) { return w.type === 'text-field' || w.type === 'text-area'; },

    _onDown: function (e) {
      if (e.pointerType === 'touch') { this.hasTouch = true; this.hasMouse = false; }
      else this.hasMouse = true;
      var p = this._toLogical(e.clientX, e.clientY);
      this.pointer.down = true;
      this.pointer.x = p.x; this.pointer.y = p.y;
      var hitWidget = null;
      for (var i = 0; i < this.widgets.length; i++) {
        var w = this.widgets[i];
        if ((this._isEditable(w) || w.type === 'button') && this._hit(w, p)) { hitWidget = w; break; }
      }
      this._focus(hitWidget);
      if (hitWidget && hitWidget.type === 'button') {
        hitWidget.pressed = true;
        this.pointer.dragging = hitWidget;
      }
    },

    _onMove: function (e) {
      var p = this._toLogical(e.clientX, e.clientY);
      this.pointer.x = p.x; this.pointer.y = p.y;
      for (var i = 0; i < this.widgets.length; i++) {
        var w = this.widgets[i];
        if (w.type === 'button') {
          w.hovered = this.hasMouse && this._hit(w, p);
          if (this.pointer.dragging === w) w.pressed = this._hit(w, p);
        }
      }
    },

    _onUp: function (e) {
      var p = this._toLogical(e.clientX, e.clientY);
      var btn = this.pointer.dragging;
      if (btn && btn.type === 'button') {
        btn.pressed = false;
        if (this._hit(btn, p)) {
          btn.clicks++;
          btn.label = 'Clicked ' + btn.clicks;
        }
      }
      this.pointer.down = false;
      this.pointer.dragging = null;
    },

    _focus: function (w) {
      for (var i = 0; i < this.widgets.length; i++) this.widgets[i].focused = false;
      this.focused = w;
      if (w && this._isEditable(w)) {
        w.focused = true;
        w.selStart = w.value.length; w.selEnd = w.value.length;
        this._showHiddenInput(w);
      } else {
        this._hideHiddenInput();
      }
    },

    _cycleFocus: function (dir) {
      var idx = -1;
      if (this.focused) idx = this.widgets.indexOf(this.focused);
      var n = this.widgets.length;
      for (var k = 1; k <= n; k++) {
        var j = ((idx + dir * k) % n + n) % n;
        var w = this.widgets[j];
        if (this._isEditable(w) || w.type === 'button') { this._focus(w); return; }
      }
    },

    // ---- hidden <textarea> text-input funnel ----
    _makeHiddenInput: function () {
      var el = document.createElement('textarea');
      el.setAttribute('autocapitalize', 'off');
      el.setAttribute('autocorrect', 'off');
      el.setAttribute('spellcheck', 'false');
      el.style.position = 'fixed';
      el.style.opacity = '0.01';
      el.style.zIndex = '2147483647';
      el.style.background = 'transparent';
      el.style.border = '0';
      el.style.padding = '0';
      el.style.margin = '0';
      el.style.overflow = 'hidden';
      el.style.resize = 'none';
      el.style.display = 'none';
      document.body.appendChild(el);
      this.hiddenInput = el;
      var self = this;
      el.addEventListener('input', function () { self._onHiddenInput(); });
      el.addEventListener('keydown', function (ev) { self._onHiddenKeydown(ev); });
      el.addEventListener('keyup', function () { self._onHiddenInput(); });
      el.addEventListener('select', function () { self._onHiddenInput(); });
    },

    _positionHiddenInput: function () {
      var w = this.focused;
      if (!w || !this._isEditable(w)) return;
      var el = this.hiddenInput;
      var r = w.rect;
      el.style.left = (this.ox + r.x * this.s) + 'px';
      el.style.top = (this.oy + r.y * this.s) + 'px';
      el.style.width = (r.w * this.s) + 'px';
      el.style.height = (r.h * this.s) + 'px';
      el.style.fontSize = Math.max(1, w.size * this.s) + 'px';
    },

    _showHiddenInput: function (w) {
      var el = this.hiddenInput;
      var r = w.rect;
      el.style.left = (this.ox + r.x * this.s) + 'px';
      el.style.top = (this.oy + r.y * this.s) + 'px';
      el.style.width = (r.w * this.s) + 'px';
      el.style.height = (r.h * this.s) + 'px';
      el.style.fontSize = Math.max(1, w.size * this.s) + 'px';
      el.value = w.value;
      el.style.display = 'block';
      el.focus();
      var end = el.value.length;
      try { el.setSelectionRange(end, end); } catch (err) {}
    },

    _hideHiddenInput: function () {
      this.hiddenInput.style.display = 'none';
      this.hiddenInput.blur();
    },

    _onHiddenInput: function () {
      var w = this.focused;
      if (!w || !this._isEditable(w)) return;
      var el = this.hiddenInput;
      var v = el.value;
      if (w.type === 'text-field') v = v.replace(/\n/g, '');
      w.value = v;
      w.selStart = Math.min(el.selectionStart, v.length);
      w.selEnd = Math.min(el.selectionEnd, v.length);
    },

    _onHiddenKeydown: function (ev) {
      var w = this.focused;
      if (!w) return;
      if (ev.key === 'Tab') { ev.preventDefault(); this._cycleFocus(ev.shiftKey ? -1 : 1); }
      else if (ev.key === 'Enter' && w.type === 'text-field') { ev.preventDefault(); this._focus(null); }
      else if (ev.key === 'Escape') { ev.preventDefault(); this._focus(null); }
    },

    // ---- frame loop ----
    _loop: function () {
      var self = this;
      this.render();
      this._raf = requestAnimationFrame(function () { self._loop(); });
    }
  };



  window.CanvasWidgetApp = CanvasWidgetApp;
})();
