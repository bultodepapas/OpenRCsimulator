// Run the unmodified site download script with a temporary in-memory DOM and no network.
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const assert = require('node:assert/strict');

const script = fs.readFileSync(path.resolve(process.argv[2] || '.', 'site/downloads.js'), 'utf8');
const tag = 'v0.5.3';
const base = 'https://github.com/bultodepapas/OpenRCsimulator/releases/download/' +
  tag + '/openrc-simulator-' + tag + '-windows-x86_64';

function dispatch(suffix, urls) {
  const navigation = [];
  const timers = new Set();
  const links = urls.map(href => ({
    href, style: {}, focus() {}, addEventListener() {}, parentElement: {before() {}}
  }));
  const document = {
    querySelectorAll: () => links, addEventListener() {}, documentElement: {lang: 'en'},
    createElement: () => ({setAttribute() {}}),
    getElementById: () => ({scrollIntoView() {}})
  };
  vm.runInNewContext(script, {
    document, window: {addEventListener() {}}, URL, URLSearchParams,
    history: {state: null, replaceState() {}},
    location: {hostname: 'bultodepapas.github.io', assign: url => navigation.push(url),
      search: '?download=windows&release=' + tag + suffix},
    setTimeout: fn => { timers.add(fn); return fn; }, clearTimeout: fn => timers.delete(fn)
  }, {timeout: 4000});
  for (const timer of timers) timer();
  return navigation;
}

const zip = base + '.zip';
const setup = base + '-setup.exe';
for (const [suffix, urls, expected] of [
  ['', [zip], [zip]],
  ['&kind=setup', [zip, setup], [zip]],
  ['&kind=setup', [setup], []]
]) {
  const result = dispatch(suffix, urls);
  assert.deepEqual(result, expected);
  console.log('PASS', suffix || 'legacy', urls.length, 'link(s), automatic navigation',
    result.length ? path.basename(result[0]) : 'none');
}
