// Run the unmodified site download script with a temporary in-memory DOM and no network.
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const assert = require('node:assert/strict');

const script = fs.readFileSync(path.resolve(process.argv[2] || '.', 'site/downloads.js'), 'utf8');
const tag = 'v0.5.3';
const base = 'https://github.com/bultodepapas/OpenRCsimulator/releases/download/' +
  tag + '/openrc-simulator-' + tag + '-windows-x86_64';

function dispatch(suffix, urls, token = 'windows', shared = null) {
  const selector = token === null ? '?install=windows' : '?download=' + token;
  const search = selector + '&release=' + tag + suffix;
  const buttons = [];
  const navigation = [];
  const timers = new Set();
  const links = urls.map(href => ({
    href, style: {}, focus() {}, addEventListener() {}, parentElement: {before() {}}
  }));
  const document = {
    querySelectorAll: () => links, addEventListener() {}, documentElement: {lang: 'en'},
    createElement: tag => ({
      setAttribute() {}, after() {},
      addEventListener(event, fn) {
        if (tag === 'button' && event === 'click') buttons.push(fn);
      }
    }),
    getElementById: () => ({scrollIntoView() {}})
  };
  vm.runInNewContext(script, {
    document, window: {addEventListener() {}}, URL, URLSearchParams,
    history: {state: null, replaceState() {}},
    location: {hostname: 'bultodepapas.github.io', assign: url => navigation.push(url),
      search, href: 'https://bultodepapas.github.io/OpenRCsimulator/en.html' + search + '#sample'},
    navigator: shared && {userAgent: 'iPhone', share: async data => { shared.push(data.url); }},
    setTimeout: fn => { timers.add(fn); return fn; }, clearTimeout: fn => timers.delete(fn)
  }, {timeout: 4000});
  for (const timer of timers) timer();
  if (shared) {
    assert.equal(buttons.length, 1);
    buttons[0]();
  }
  return navigation;
}

const zip = base + '.zip';
const setup = base + '-setup.exe';
if (process.argv[3] === '--handoff') {
  const choices = [zip, setup];
  for (const [suffix, urls, expected] of [
    ['', choices, []],
    ['', [zip], []],
    ['&download=windows', choices, [zip]]
  ]) {
    const result = dispatch(suffix, urls, null);
    assert.deepEqual(result, expected);
    console.log('OBSERVED install=windows' + suffix, urls.length, 'links, automatic navigation',
      result.length ? path.basename(result[0]) : 'none');
  }
} else if (process.argv[3] === '--review') {
  const choices = [zip, setup];
  assert.deepEqual(dispatch('&kind=setup&kind=portable', choices), [zip]);
  assert.deepEqual(dispatch('', choices, 'windows-setup'), []);
  const shared = [];
  assert.deepEqual(dispatch('&private_note=example', choices, 'windows', shared), []);
  assert.equal(shared.length, 1);
  const url = new URL(shared[0]);
  assert.equal(url.searchParams.get('private_note'), 'example');
  assert.equal(url.hash, '#sample');
  console.log('CONTROL legacy duplicate kind starts ZIP, unknown windows-setup token remains idle');
  console.log('CONTROL legacy mobile share retains an unrelated query and fragment');
} else {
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
}
