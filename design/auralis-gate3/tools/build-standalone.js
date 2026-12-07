#!/usr/bin/env node
/*
 * Builds the standalone prototype:
 *   prototype/standalone/auralis-prototype.html  one file, opens from disk (file://), works offline
 *   prototype/src/manifest.json                   list of sources for prototype/index.html
 * No dependencies beyond Node 18+. React 18 is vendored in prototype/runtime/vendor.
 */
const fs = require('fs');
const path = require('path');
const ROOT = path.resolve(__dirname, '..');
const SRC = path.join(ROOT, 'prototype', 'src');
const RT = path.join(ROOT, 'prototype', 'runtime');
const OUT = path.join(ROOT, 'prototype', 'standalone', 'auralis-prototype.html');

const files = {};
for (const f of fs.readdirSync(SRC).sort()) if (f.endsWith('.dc.html')) files[f] = fs.readFileSync(path.join(SRC, f), 'utf8');
const canvas = JSON.parse(fs.readFileSync(path.join(SRC, 'canvas.json'), 'utf8'));
fs.writeFileSync(path.join(SRC, 'manifest.json'), JSON.stringify({ files: Object.keys(files) }, null, 1) + '\n');

const read = (p) => fs.readFileSync(path.join(RT, p), 'utf8');
// Keep "</script" out of inline script bodies.
const safe = (s) => s.replace(/<\/script/gi, '<\\/script').replace(/<!--/g, '<\\!--');
const json = (o) => safe(JSON.stringify(o));

const html = `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Auralis — Gate 3 prototype</title>
<!-- Built by tools/build-standalone.js from prototype/src. Do not edit by hand. -->
</head>
<body>
<script>${safe(read('vendor/react.production.min.js'))}</script>
<script>${safe(read('vendor/react-dom.production.min.js'))}</script>
<script>window.__DC_FILES = ${json(files)}; window.__DC_CANVAS = ${json(canvas)};</script>
<script>${safe(read('dc-lite.js'))}</script>
<script>${safe(read('viewer.js'))}</script>
</body>
</html>
`;
fs.mkdirSync(path.dirname(OUT), { recursive: true });
fs.writeFileSync(OUT, html);
console.log('wrote', path.relative(ROOT, OUT), (html.length / 1024).toFixed(0) + ' KB,', Object.keys(files).length, 'source files');
