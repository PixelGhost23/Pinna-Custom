/*
 * dc-lite.js — a small, self-contained renderer for the .dc.html design-component
 * format used by the Auralis Gate 3 prototype. It needs React 18 (UMD) on the page
 * and the source files in window.__DC_FILES as { "Name.dc.html": "<!doctype html>…" }.
 *
 * Written for this design package; it implements exactly what the prototype uses:
 *   {{ dotted.path }} holes (no expressions), whole-value attribute holes (functions,
 *   numbers, objects), interpolated attribute strings, <sc-if value>, <sc-for list as>,
 *   <dc-import name> child components (kebab-case attributes become camelCase props),
 *   <helmet> styles hoisted to <head>, and a `class Component extends DCLogic` whose
 *   renderVals() returns the template inputs. React class lifecycle and setState work.
 *
 *   window.DCLite.mount(element, "App.dc.html", props)
 *   window.DCLite.warnings  — undefined paths seen while rendering (for tests)
 */
(function () {
  'use strict';
  var R = window.React;
  var cache = {};
  var warnings = [];
  var styled = {};
  var HOLE = /\{\{\s*([^}]+?)\s*\}\}/g;
  var WHOLE = /^\s*\{\{\s*([^}]+?)\s*\}\}\s*$/;
  var SVG_NS = 'http://www.w3.org/2000/svg';

  function camel(s) { return s.replace(/-([a-z])/g, function (_, c) { return c.toUpperCase(); }); }
  function warn(m) { if (warnings.length < 500) warnings.push(m); }

  function look(p, scope) {
    p = p.trim();
    if (p === 'true') return true;
    if (p === 'false') return false;
    if (p === 'null') return null;
    if (/^-?\d+(\.\d+)?$/.test(p)) return +p;
    if (/^'.*'$/.test(p)) return p.slice(1, -1);
    var v = scope, parts = p.split('.');
    for (var i = 0; i < parts.length; i++) {
      if (v == null) { warn('undefined path ' + p); return undefined; }
      v = v[parts[i]];
    }
    if (v === undefined) warn('undefined ' + p);
    return v;
  }
  function interp(s, scope) {
    return s.replace(HOLE, function (_, p) { var v = look(p, scope); return v == null ? '' : String(v); });
  }
  function styleObj(s) {
    var o = {};
    String(s).split(';').forEach(function (d) {
      var i = d.indexOf(':'); if (i < 0) return;
      var k = d.slice(0, i).trim(), v = d.slice(i + 1).trim(); if (!k) return;
      o[k.indexOf('--') === 0 ? k : camel(k.replace(/^-webkit-/, 'webkit-'))] = v;
    });
    return o;
  }
  var RENAME = { 'class': 'className', 'for': 'htmlFor', maxlength: 'maxLength', tabindex: 'tabIndex', readonly: 'readOnly', viewbox: 'viewBox', preserveaspectratio: 'preserveAspectRatio' };

  function attrs(el, scope) {
    var pr = {};
    for (var i = 0; i < el.attributes.length; i++) {
      var a = el.attributes[i], n = a.name, raw = a.value, m = raw.match(WHOLE);
      if (n.indexOf('hint-') === 0) continue;
      var v = m ? look(m[1], scope) : interp(raw, scope);
      if (RENAME[n]) n = RENAME[n];
      else if (/^on[a-z]/.test(n)) {
        n = 'on' + n[2].toUpperCase() + n.slice(3);
        n = n.replace(/^on(pointer|mouse|key|touch)(\w)/i, function (x, a1, b) { return 'on' + a1[0].toUpperCase() + a1.slice(1).toLowerCase() + b.toUpperCase(); });
        if (typeof v !== 'function') { warn('handler is not a function: ' + raw); v = undefined; }
      } else if (n === 'style') v = styleObj(v);
      else if (n.indexOf('-') > 0 && n.indexOf('aria-') !== 0 && n.indexOf('data-') !== 0) n = camel(n);
      if (n === 'value' && el.tagName.toLowerCase() === 'input') pr.onChange = pr.onChange || function () {};
      if (n === 'checked') { v = !!v && v !== 'false'; pr.onChange = pr.onChange || function () {}; }
      if (n === 'disabled') v = !!v && v !== 'false';
      pr[n] = v;
    }
    return pr;
  }
  function kids(node, scope, key) {
    var out = [];
    node.childNodes.forEach(function (c, i) {
      var r = render(c, scope, key + '.' + i);
      if (Array.isArray(r)) out.push.apply(out, r); else if (r !== null && r !== undefined) out.push(r);
    });
    return out;
  }
  function frag(key, children) { return R.createElement.apply(R, [R.Fragment, { key: key }].concat(children)); }
  function render(n, scope, key) {
    if (n.nodeType === 3) { var t = n.textContent; return t.indexOf('{{') >= 0 ? interp(t, scope) : t; }
    if (n.nodeType !== 1) return null;
    var tag = n.namespaceURI === SVG_NS ? n.tagName : n.tagName.toLowerCase();
    if (tag === 'sc-if') {
      var cond = look(n.getAttribute('value').match(WHOLE)[1], scope);
      return cond ? frag(key, kids(n, scope, key)) : null;
    }
    if (tag === 'sc-for') {
      var list = look(n.getAttribute('list').match(WHOLE)[1], scope) || [];
      var as = n.getAttribute('as');
      if (!Array.isArray(list)) { warn('sc-for list is not an array: ' + n.getAttribute('list')); list = []; }
      return frag(key, list.map(function (it, i) {
        var s = Object.assign({}, scope); s[as] = it; s.$index = i;
        return frag(i, kids(n, s, key + 'f' + i));
      }));
    }
    if (tag === 'dc-import') {
      var p = attrs(n, scope), nm = p.name; delete p.name; p.key = key;
      return R.createElement(component(nm + '.dc.html'), p);
    }
    var pr = attrs(n, scope); pr.key = key;
    return R.createElement.apply(R, [tag, pr].concat(kids(n, scope, key)));
  }
  function component(file) {
    if (cache[file]) return cache[file];
    var src = (window.__DC_FILES || {})[file];
    if (!src) throw new Error('dc-lite: missing ' + file);
    var doc = new DOMParser().parseFromString(src, 'text/html');
    var root = doc.querySelector('x-dc');
    var helmet = root.querySelector('helmet');
    if (helmet) {
      if (!styled[file]) {
        helmet.querySelectorAll('style,link').forEach(function (s) { document.head.appendChild(document.importNode(s, true)); });
        styled[file] = true;
      }
      helmet.remove();
    }
    var script = doc.querySelector('script[data-dc-script]');
    var DCLogic = function (props) { R.Component.call(this, props); this.state = {}; };
    DCLogic.prototype = Object.create(R.Component.prototype);
    DCLogic.prototype.constructor = DCLogic;
    DCLogic.prototype.render = function () { return frag('r', kids(root, this.renderVals(), 'r')); };
    var C = new Function('DCLogic', script.textContent + '\n;return Component;')(DCLogic);
    C.displayName = file.replace('.dc.html', '');
    cache[file] = C;
    return C;
  }
  function mount(el, file, props) {
    var root = ReactDOM.createRoot(el);
    root.render(R.createElement(component(file), props || {}));
    return root;
  }
  window.DCLite = { mount: mount, component: component, warnings: warnings };
})();
