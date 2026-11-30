"""Verify retained exact-main CI extracts and summarize existing observations; never run Godot."""
import hashlib
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parent
manifest = json.loads((ROOT / 'provenance.json').read_text())
assert manifest['source_commit'] == '259165077f0dce8a392601b1240e541b93119d9d'
assert manifest['workflow_run'] == 46246716129
for archive in manifest['artifacts']:
    for member in archive['members']:
        data = (ROOT / member['retained_path']).read_bytes()
        assert len(data) == member['bytes']
        assert hashlib.sha256(data).hexdigest() == member['sha256']
rows = []
for case in ('runway', 'trim'):
    pair = {}
    for backend in ('native', 'reference'):
        path = ROOT / '15305292047/jensen-das-ugly-stik-60' / case / f'repeat-01-backend-{backend}.json'
        data = json.loads(path.read_text())
        assert data['complete'] is True and data['failure'] == ''
        assert data['completed'] == {'warmup_ticks': 24, 'sample_ticks': 240}
        assert data['final_tick'] == data['input_reads'] == 264 and data['fingerprint_boundaries'] == 265
        assert data['backend']['requested'] == data['backend']['actual']['backend'] == ('gdscript_reference' if backend == 'reference' else 'native')
        if backend == 'native':
            assert data['backend']['native_stats'] == {'context_calls': 264, 'stage_calls': 1056, 'stage_ns': 0.0, 'timing': False}
        pair[backend] = data
        rows.append({'case': case, 'backend': backend, 'setup_ms': {k: v / 1000 for k, v in data['setup_usec'].items()}})
    assert pair['native']['fingerprint'] == pair['reference']['fingerprint']
for name in ('godot-82snhqzk','godot-nmh7wrn0'):
    folder = ROOT / '15305416802' / name
    report = json.loads((folder/'report.json').read_text())
    assert report['complete'] is True and report['ok'] is True and report['exit_code'] == 0
    assert hashlib.sha256((folder/'engine.log').read_bytes()).hexdigest() == report['log_sha256']
log = (ROOT/'15305416802/godot-82snhqzk/engine.log').read_text()
match = re.search(r'entry=(\d+)/(\d+) bytes, cold=([\d.]+) ms, hit=([\d.]+) ms',log)
assert match and '30 checks, 0 failures' in log
scenery = (ROOT/'15305416802/godot-nmh7wrn0/engine.log').read_text()
assert 'all scenery build checks passed' in scenery
assert '"build_ms": 565.943' in scenery and '"instances": 135.155' in scenery and '"fleet": 95.189' in scenery
result = {
    'format': 'openrc-main-revalidation-reduction-v1',
    'source_commit': manifest['source_commit'], 'workflow_run': manifest['workflow_run'],
    'classification': 'Reanalysis of old main CI; one observation per case/backend, no new measurements',
    'session_setup': rows,
    'collision_cache': {'entry_bytes': int(match[1]), 'budget_bytes': int(match[2]), 'cold_ms': float(match[3]), 'warm_ms': float(match[4]), 'checks': 30},
    'scenery': {'first_high_build_ms': 565.943, 'aggregate_instances_ms': 135.155, 'aggregate_fleet_ms': 95.189, 'scope': 'Synchronous headless test, audio/birds off; overlapping counters and uncontrolled warm state, not a physical frame'},
    'native_coverage': 'Stage/context calls only; old artifact has no native-integrated-tick counter',
}
(ROOT/'reduction.json').write_text(json.dumps(result,indent=2)+'\n')
print(json.dumps(result,indent=2))
