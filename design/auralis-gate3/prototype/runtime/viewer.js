/*
 * viewer.js — board picker for the Auralis design package.
 * Needs dc-lite.js, window.__DC_FILES (all .dc.html sources) and window.__DC_CANVAS
 * (the parsed canvas.json). URL parameters:
 *   ?board=App.dc.html            which board to open (default: the interactive prototype)
 *   &theme=light|dark  &size=375|393|440  &screen=home|sound|…  &scenario=…  &chrome=false
 *   &sheet=save|io|add|text  &alert=unverified  &still=true   (passed to the board as props)
 *   &bar=0                        hide the picker bar (for clean screenshots)
 */
(function () {
  'use strict';
  var canvas = window.__DC_CANVAS || { pages: [], boards: {} };
  var q = new URLSearchParams(location.search);
  var board = q.get('board') || 'App.dc.html';
  if (!window.__DC_FILES[board]) board = 'App.dc.html';
  var PASS = ['theme', 'size', 'screen', 'scenario', 'chrome', 'sheet', 'alert', 'still'];
  var props = {};
  PASS.forEach(function (k) {
    if (!q.has(k)) return;
    var v = q.get(k);
    props[k] = v === 'true' ? true : v === 'false' ? false : (k === 'size' ? +v : v);
  });
  var showBar = q.get('bar') !== '0';
  var meta = canvas.boards[board] || {};

  document.body.style.margin = '0';
  document.body.style.background = '#0E1012';

  if (showBar) {
    var bar = document.createElement('div');
    bar.setAttribute('role', 'navigation');
    bar.setAttribute('aria-label', 'Design boards');
    bar.style.cssText = 'position:sticky;top:0;z-index:1000;display:flex;align-items:center;gap:12px;flex-wrap:wrap;padding:10px 16px;background:rgba(14,16,18,0.92);backdrop-filter:blur(12px);-webkit-backdrop-filter:blur(12px);border-bottom:1px solid rgba(255,255,255,0.08);font:500 14px -apple-system,BlinkMacSystemFont,"SF Pro Text",Inter,system-ui,sans-serif;color:#ECEEF0';
    var title = document.createElement('span');
    title.textContent = 'Auralis · Gate 3';
    title.style.cssText = 'font-weight:600;color:#5BD3E3';
    var label = document.createElement('label');
    label.textContent = 'Board ';
    label.style.cssText = 'display:flex;align-items:center;gap:8px;color:#9AA3AB';
    var sel = document.createElement('select');
    sel.style.cssText = 'font:inherit;color:#ECEEF0;background:#1A1D20;border:1px solid rgba(255,255,255,0.14);border-radius:8px;padding:6px 8px;max-width:70vw';
    var pages = canvas.pages.slice();
    pages.forEach(function (pg) {
      var group = document.createElement('optgroup');
      group.label = pg.name;
      (canvas.order || Object.keys(canvas.boards)).forEach(function (f) {
        var b = canvas.boards[f];
        if (!b || b.page !== pg.id || !window.__DC_FILES[f]) return;
        var o = document.createElement('option');
        o.value = f; o.textContent = (b.title || f) + (b.is_interactive ? '  ▶' : '');
        if (f === board) o.selected = true;
        group.appendChild(o);
      });
      if (group.children.length) sel.appendChild(group);
    });
    sel.addEventListener('change', function () { location.search = '?board=' + encodeURIComponent(sel.value); });
    label.appendChild(sel);
    var hint = document.createElement('span');
    hint.style.cssText = 'color:#737B82;font-weight:400';
    hint.textContent = meta.is_interactive ? 'Interactive · simulated data, no Bluetooth' : 'Static board';
    bar.appendChild(title); bar.appendChild(label); bar.appendChild(hint);
    document.body.appendChild(bar);
  }

  var wrap = document.createElement('div');
  var fill = meta.expand === 'fill';
  wrap.style.cssText = fill ? 'width:100%' : 'display:flex;justify-content:center;min-width:max-content;padding:' + (board === 'App.dc.html' ? '24px' : '0') + ' 0';
  var host = document.createElement('div');
  host.id = 'dcroot';
  if (!fill && meta.w) host.style.width = meta.w + 'px';
  wrap.appendChild(host);
  document.body.appendChild(wrap);
  document.title = (meta.title || board) + ' — Auralis Gate 3';
  window.DCLite.mount(host, board, props);
})();
