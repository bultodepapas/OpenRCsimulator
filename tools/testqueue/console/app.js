(() => {
  'use strict';

  const $ = (id) => document.getElementById(id);
  const demo = new URLSearchParams(window.location.search).get('demo') === '1';
  const state = { snapshot: null, paused: false, inFlight: false, failed: false, filter: 'all', query: '', selectedKey: null };

  function value(input, fallback = '—') {
    if (input === null || input === undefined || input === '') return fallback;
    if (typeof input === 'string' || typeof input === 'number' || typeof input === 'boolean') return String(input);
    try { return JSON.stringify(input); } catch (_) { return fallback; }
  }
  function element(tag, className, text) {
    const node = document.createElement(tag);
    if (className) node.className = className;
    if (text !== undefined) node.textContent = text;
    return node;
  }
  function append(parent, tag, className, text) {
    const node = element(tag, className, text);
    parent.appendChild(node);
    return node;
  }
  function count(input) {
    return typeof input === 'number' && Number.isFinite(input) ? new Intl.NumberFormat('en-US').format(input) : '—';
  }
  function time(input, full = false) {
    if (!input) return '—';
    const date = new Date(input);
    if (!Number.isFinite(date.getTime())) return value(input);
    const iso = date.toISOString();
    return full ? `${iso.slice(0, 10)} ${iso.slice(11, 19)} UTC` : iso.slice(11, 19);
  }
  function duration(input) {
    if (typeof input !== 'number' || !Number.isFinite(input)) return '—';
    return input >= 1000 ? `${(input / 1000).toFixed(2).replace(/0+$/, '').replace(/\.$/, '')} s` : `${input} ms`;
  }
  function collection(input) { return Array.isArray(input) ? input : []; }
  function matches(...fields) {
    return !state.query || fields.some((field) => value(field, '').toLowerCase().includes(state.query));
  }
  function tone(input) {
    const label = value(input, '').toLowerCase();
    if (/error|fail|fatal|critical|offline|unavailable|timeout|lost/.test(label)) return 'bad';
    if (/warn|degrad|busy|drain|pending|queue|incomplete|unverified|unconfirmed|unknown|blocked|rejected|stale/.test(label)) return 'warn';
    if (/ready|online|healthy|available|idle|running|success|complete|pass/.test(label)) return 'good';
    return '';
  }
  function isError(event) {
    return /error|fail|fatal|critical|timeout/i.test(`${value(event.level, '')} ${value(event.status, '')}`);
  }
  function eventKey(event, index) {
    return event.event_id === undefined || event.event_id === null || event.event_id === ''
      ? `${value(event.ts, '')}|${value(event.component, '')}|${value(event.event, '')}|${index}`
      : String(event.event_id);
  }
  function badge(label) {
    return element('span', `state-badge ${tone(label)}`.trim(), value(label));
  }
  function setSource(prefix, source) {
    const available = source && typeof source.available === 'boolean' ? source.available : null;
    const dot = $(`${prefix}-dot`);
    dot.className = `source-dot ${available === true ? 'available' : available === false ? 'unavailable' : 'unknown'}`;
    $(`${prefix}-status`).textContent = available === true ? 'Available' : available === false ? 'Unavailable' : 'Unknown';
    dot.parentElement.title = source && source.error ? value(source.error) : '';
  }
  function updateMode() {
    let label = 'CONNECTING';
    let className = 'connecting';
    let side = 'Waiting for snapshot';
    if (demo) { label = 'DEMO'; className = 'demo'; side = 'Sample data'; }
    else if (state.failed) { label = 'STALE'; className = 'stale'; side = state.snapshot ? 'Last snapshot retained' : 'Connection unavailable'; }
    else if (state.snapshot && state.snapshot.stale) { label = state.snapshot.observed_at ? 'STALE' : 'LOADING'; className = 'stale'; side = state.snapshot.observed_at ? 'Last readable observation' : 'Reading first snapshot'; }
    else if (state.paused) { label = 'PAUSED'; className = 'connecting'; side = 'Refresh paused'; }
    else if (state.snapshot) { label = 'LIVE'; className = 'live'; side = 'Receiving snapshots'; }
    $('mode-label').textContent = label;
    $('mode-pill').className = `mode-pill ${className}`;
    $('side-dot').className = `status-dot ${className}`;
    $('side-status').textContent = side;
    $('pause-label').textContent = state.paused ? 'Resume' : 'Pause';
    $('pause-icon').textContent = state.paused ? '▶' : 'Ⅱ';
    $('pause-button').setAttribute('aria-pressed', String(state.paused));
    $('pause-button').title = state.paused ? 'Resume automatic refresh' : 'Pause automatic refresh';
    $('refresh-note').textContent = demo ? 'Sample dataset · not connected' : state.paused ? 'Automatic refresh paused' : 'Refreshing every 3 seconds';
  }
  function setNotice(id, text) {
    const node = $(id);
    node.hidden = !text;
    node.textContent = text || '';
  }
  function empty(container, message) {
    container.replaceChildren(element('div', 'empty-state', message));
  }
  function renderMetrics(snapshot) {
    const summary = snapshot.summary && typeof snapshot.summary === 'object' ? snapshot.summary : {};
    $('metric-requests').textContent = count(summary.requests);
    $('metric-active').textContent = count(summary.active);
    $('metric-errors').textContent = count(summary.errors);
    $('metric-p95').textContent = duration(summary.p95_duration_ms);
    $('nav-requests').textContent = count(summary.requests);
    $('nav-errors').textContent = count(summary.errors);
    $('observed-time').textContent = snapshot.observed_at ? time(snapshot.observed_at, true) : 'Not provided';
    const sources = snapshot.sources && typeof snapshot.sources === 'object' ? snapshot.sources : {};
    setSource('logs', sources.logs);
    setSource('pool', sources.pool);
    const warnings = collection(snapshot.warnings).map((warning) => value(warning, '')).filter(Boolean);
    setNotice('warning-notice', warnings.length ? `Snapshot notice: ${warnings.join(' · ')}` : '');
  }
  function renderFleet(snapshot) {
    const hasFleet = Array.isArray(snapshot.fleet);
    const fleet = collection(snapshot.fleet);
    const visible = fleet.filter((host) => host && typeof host === 'object' && matches(host.id, host.platform, host.transport, host.address, host.state, host.reason));
    $('fleet-count').textContent = count(fleet.length);
    $('nav-fleet').textContent = count(fleet.length);
    const grid = $('fleet-grid');
    grid.replaceChildren();
    if (!visible.length) {
      empty(grid, !hasFleet ? 'Fleet data is not available in this snapshot.' : state.query ? 'No workers match your search.' : 'No workers in this snapshot.');
      return;
    }
    visible.forEach((host) => {
      const card = append(grid, 'article', 'fleet-card');
      const head = append(card, 'div', 'fleet-card-head');
      const identity = append(head, 'div', 'fleet-identity');
      append(identity, 'span', 'fleet-icon', '▤').setAttribute('aria-hidden', 'true');
      const names = append(identity, 'div');
      append(names, 'div', 'fleet-name', value(host.id, 'Unnamed worker'));
      append(names, 'div', 'fleet-platform', value(host.platform, 'Platform not provided'));
      head.appendChild(badge(host.state));
      append(card, 'div', 'fleet-address', [value(host.transport, ''), value(host.address, '')].filter(Boolean).join(' · ') || 'Address not provided');
      append(card, 'div', 'fleet-rule');
      const capacity = append(card, 'div', 'fleet-capacity');
      append(capacity, 'span', '', 'Running / capacity');
      append(capacity, 'strong', '', `${count(host.running)} / ${count(host.capacity)}`);
      if (host.reason) append(card, 'div', 'fleet-reason', value(host.reason));
    });
  }
  function renderRequests(snapshot) {
    const hasRequests = Array.isArray(snapshot.requests);
    const requests = collection(snapshot.requests);
    const rows = [];
    requests.forEach((request) => {
      if (!request || typeof request !== 'object') return;
      const jobs = collection(request.jobs);
      if (!jobs.length) rows.push({ request, job: {} });
      else jobs.forEach((job) => rows.push({ request, job: job && typeof job === 'object' ? job : {} }));
    });
    const visible = rows.filter(({ request, job }) => matches(request.request_id, request.state, request.supervisor_state, job.request_id, job.script, job.host, job.platform, job.phase, job.outcome, job.reason));
    $('requests-count').textContent = count(requests.length);
    const body = $('requests-body');
    body.replaceChildren();
    $('requests-empty').hidden = visible.length > 0;
    $('requests-empty').textContent = !hasRequests ? 'Request data is not available in this snapshot.' : state.query ? 'No requests match your search.' : 'No requests in this snapshot.';
    visible.forEach(({ request, job }) => {
      const row = append(body, 'tr');
      let cell = append(row, 'td');
      append(cell, 'strong', 'mono', value(request.request_id || job.request_id, 'Request ID unavailable'));
      append(cell, 'span', 'secondary', value(job.script, 'No job script provided'));
      cell = append(row, 'td');
      append(cell, 'strong', '', value(job.host, '—'));
      append(cell, 'span', 'secondary', value(job.platform));
      cell = append(row, 'td');
      append(cell, 'span', '', value(job.phase || request.supervisor_state || request.state));
      if (job.reason) append(cell, 'span', 'secondary', value(job.reason));
      cell = append(row, 'td');
      cell.appendChild(badge(job.outcome || request.state));
      cell = append(row, 'td');
      const updated = append(cell, 'span', 'mono', time(request.updated_at));
      updated.title = time(request.updated_at, true);
    });
  }
  function renderInspector(event) {
    $('inspector-empty').hidden = Boolean(event);
    $('inspector-detail').hidden = !event;
    if (!event) return;
    $('detail-title').textContent = value(event.event, 'Unnamed event');
    $('detail-meta').textContent = [time(event.ts, true), value(event.component, '')].filter((part) => part && part !== '—').join(' · ');
    try { $('detail-json').textContent = JSON.stringify(event, null, 2); }
    catch (_) { $('detail-json').textContent = 'Event record could not be displayed.'; }
  }
  function renderEvents(snapshot) {
    const hasEvents = Array.isArray(snapshot.events);
    const events = collection(snapshot.events).filter((event) => event && typeof event === 'object').map((event, index) => ({ event, key: eventKey(event, index), index }));
    events.sort((a, b) => {
      const aTime = Date.parse(a.event.ts);
      const bTime = Date.parse(b.event.ts);
      return (Number.isFinite(bTime) ? bTime : 0) - (Number.isFinite(aTime) ? aTime : 0) || a.index - b.index;
    });
    const searched = events.filter(({ event }) => matches(event.request_id, event.job_id, event.tool, event.source, event.target, event.transport, event.component, event.event, event.level, event.status, event.detail, event.correlation_id, event.rpc_id));
    const visible = state.filter === 'errors' ? searched.filter(({ event }) => isError(event)) : searched;
    $('events-count').textContent = count(events.length);
    $('all-count').textContent = count(searched.length);
    $('error-count').textContent = count(searched.filter(({ event }) => isError(event)).length);
    const list = $('event-list');
    list.replaceChildren();
    if (!visible.length) empty(list, !hasEvents ? 'Event data is not available in this snapshot.' : state.query ? 'No events match your search and filter.' : state.filter === 'errors' ? 'No error events in this snapshot.' : 'No events in this snapshot.');
    visible.forEach(({ event, key }) => {
      const row = append(list, 'button', `event-row${key === state.selectedKey ? ' selected' : ''}`);
      row.type = 'button';
      row.setAttribute('aria-label', `Inspect ${value(event.event, 'event')} at ${time(event.ts, true)}`);
      append(row, 'span', 'event-time', time(event.ts)).title = time(event.ts, true);
      const eventTone = isError(event) ? 'bad' : tone(event.level);
      append(row, 'span', `event-marker ${eventTone}`.trim()).setAttribute('aria-hidden', 'true');
      const main = append(row, 'span', 'event-main');
      append(main, 'span', 'event-name', value(event.event, 'Unnamed event'));
      const route = [value(event.source, ''), value(event.target, '')].filter(Boolean).join(' → ');
      append(main, 'span', 'event-sub', [value(event.component, ''), value(event.tool, ''), route, event.request_id ? `request ${value(event.request_id)}` : ''].filter(Boolean).join(' · ') || 'No additional context');
      append(row, 'span', `event-level ${eventTone}`.trim(), value(event.level, '—'));
      row.addEventListener('click', () => { state.selectedKey = key; renderEvents(state.snapshot); });
    });
    const selected = events.find(({ key }) => key === state.selectedKey);
    if (!selected) state.selectedKey = null;
    renderInspector(selected && selected.event);
  }
  function render() {
    if (!state.snapshot) return;
    renderMetrics(state.snapshot);
    renderFleet(state.snapshot);
    renderRequests(state.snapshot);
    renderEvents(state.snapshot);
    updateMode();
  }
  function makeDemo() {
    const now = Date.now();
    const ago = (seconds) => new Date(now - seconds * 1000).toISOString();
    return {
      schema_version: 1, mode: 'demo', observed_at: ago(0),
      summary: { events: 5, requests: 3, errors: 1, active: 2, p95_duration_ms: 1840 },
      sources: { logs: { available: true, files: 2, malformed_lines: 0, truncated: false }, pool: { available: true } },
      fleet: [
        { id: 'primis', platform: 'linux', transport: 'ssh', address: 'primis.local', state: 'ready', capacity: 4, running: 1 },
        { id: 'm1-lab', platform: 'macos', transport: 'ssh', address: 'm1-lab.local', state: 'ready', capacity: 2, running: 1 },
        { id: 'win-runner', platform: 'windows', transport: 'ssh', address: 'win-runner.local', state: 'idle', capacity: 2, running: 0 }
      ],
      requests: [
        { request_id: 'req-8f24a1', state: 'running', supervisor_state: 'running', source_frozen: true, updated_at: ago(8), jobs: [ { request_id: 'req-8f24a1', script: 'flight/test_replay.gd', phase: 'executing', host: 'primis', platform: 'linux', outcome: 'running' } ] },
        { request_id: 'req-7b19d3', state: 'running', supervisor_state: 'running', source_frozen: true, updated_at: ago(42), jobs: [ { request_id: 'req-7b19d3', script: 'aircraft/test_controls.gd', phase: 'executing', host: 'm1-lab', platform: 'macos', outcome: 'running' } ] },
        { request_id: 'req-2c30e8', state: 'completed', supervisor_state: 'completed', source_frozen: true, updated_at: ago(124), jobs: [ { request_id: 'req-2c30e8', script: 'sim/test_checkpoint.gd', phase: 'finished', host: 'primis', platform: 'linux', outcome: 'passed' } ] }
      ],
      events: [
        { schema_version: 1, event_id: 'demo-1', ts: ago(8), component: 'worker', event: 'job.progress', level: 'info', correlation_id: 'corr-8f24', tool: 'sim_test_status', request_id: 'req-8f24a1', job_id: 'job-01', source: 'primis', target: 'coordinator', transport: 'ssh', status: 'running', detail: { phase: 'executing', message: 'Worker reported progress' } },
        { schema_version: 1, event_id: 'demo-2', ts: ago(19), component: 'coordinator', event: 'job.dispatched', level: 'info', correlation_id: 'corr-8f24', tool: 'sim_test_run', request_id: 'req-8f24a1', job_id: 'job-01', source: 'coordinator', target: 'primis', duration_ms: 132, status: 'ok', detail: { platform: 'linux' } },
        { schema_version: 1, event_id: 'demo-3', ts: ago(51), component: 'mcp', event: 'tool.completed', level: 'info', correlation_id: 'corr-7b19', tool: 'sim_test_launch', request_id: 'req-7b19d3', source: 'mcp', target: 'coordinator', duration_ms: 786, status: 'ok', detail: { message: 'Request accepted' } },
        { schema_version: 1, event_id: 'demo-4', ts: ago(91), component: 'worker', event: 'worker.retry', level: 'error', correlation_id: 'corr-2c30', tool: 'sim_test_run', request_id: 'req-2c30e8', source: 'win-runner', target: 'coordinator', duration_ms: 1840, status: 'error', detail: { reason: 'Sample connection timeout' } },
        { schema_version: 1, event_id: 'demo-5', ts: ago(124), component: 'coordinator', event: 'job.completed', level: 'info', correlation_id: 'corr-2c30', tool: 'sim_test_run', request_id: 'req-2c30e8', source: 'primis', target: 'coordinator', duration_ms: 942, status: 'passed', detail: { outcome: 'passed' } }
      ], warnings: []
    };
  }
  async function refresh() {
    if (demo || state.paused || state.inFlight) return;
    state.inFlight = true;
    const controller = new AbortController();
    const timeout = window.setTimeout(() => controller.abort(), 8000);
    try {
      const response = await fetch('/api/snapshot', { cache: 'no-store', signal: controller.signal });
      if (!response.ok) throw new Error(`HTTP ${response.status}`);
      const snapshot = await response.json();
      if (!snapshot || typeof snapshot !== 'object' || Array.isArray(snapshot) || snapshot.schema_version !== 1 || snapshot.mode !== 'live') throw new Error('Unexpected snapshot format');
      state.snapshot = snapshot;
      state.failed = false;
      setNotice('connection-notice', '');
      render();
    } catch (error) {
      state.failed = true;
      const reason = error && error.name === 'AbortError' ? 'Request timed out' : value(error && error.message, 'Connection failed');
      setNotice('connection-notice', `${state.snapshot ? 'Refresh failed. Showing the last available snapshot.' : 'Unable to load the snapshot.'} ${reason}.`);
      if (!state.snapshot) {
        empty($('fleet-grid'), 'Fleet data is unavailable until a snapshot is received.');
        $('requests-empty').textContent = 'Requests are unavailable until a snapshot is received.';
        empty($('event-list'), 'Events are unavailable until a snapshot is received.');
      }
      updateMode();
    } finally {
      window.clearTimeout(timeout);
      state.inFlight = false;
    }
  }
  function setFilter(filter) {
    state.filter = filter;
    for (const name of ['all', 'errors']) {
      const selected = filter === name;
      const button = $(`filter-${name}`);
      button.classList.toggle('selected', selected);
      button.setAttribute('aria-pressed', String(selected));
    }
    if (state.snapshot) renderEvents(state.snapshot);
  }
  $('filter-all').addEventListener('click', () => setFilter('all'));
  $('filter-errors').addEventListener('click', () => setFilter('errors'));
  $('search').addEventListener('input', (event) => { state.query = event.target.value.trim().toLowerCase(); render(); });
  $('pause-button').addEventListener('click', () => {
    state.paused = !state.paused;
    updateMode();
    if (!state.paused) refresh();
  });
  document.addEventListener('keydown', (event) => {
    if (event.key === '/' && !event.ctrlKey && !event.metaKey && !event.altKey && !/^(INPUT|TEXTAREA|SELECT)$/.test(document.activeElement.tagName)) {
      event.preventDefault(); $('search').focus();
    }
  });
  document.querySelectorAll('[data-nav]').forEach((link) => link.addEventListener('click', () => {
    document.querySelectorAll('[data-nav]').forEach((item) => item.classList.remove('active'));
    link.classList.add('active');
    if (link.dataset.nav === 'errors') setFilter('errors');
    else if (link.dataset.nav === 'events') setFilter('all');
  }));

  if (demo) {
    $('demo-banner').hidden = false;
    $('pause-button').disabled = true;
    $('pause-button').title = 'Demo data does not refresh';
    state.snapshot = makeDemo();
    const blob = new Blob([state.snapshot.events.map((event) => JSON.stringify(event)).join('\n') + '\n'], { type: 'application/x-ndjson' });
    $('download').href = URL.createObjectURL(blob);
    $('download').download = 'openrc-demo-events.jsonl';
    render();
  } else {
    updateMode();
    refresh();
    window.setInterval(refresh, 3000);
  }
})();
