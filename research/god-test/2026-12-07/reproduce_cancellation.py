#!/usr/bin/env python3
"""Mocked owned-startup cancellation probe; no real child, Godot, or network."""
import argparse
from contextlib import redirect_stderr, redirect_stdout
import io
import json
from pathlib import Path
import sys
import tempfile
from types import SimpleNamespace
from unittest import mock

parser = argparse.ArgumentParser()
parser.add_argument('--repo', type=Path, required=True)
parser.add_argument('--work-dir', type=Path, required=True)
args = parser.parse_args()
repo, work = args.repo.resolve(), args.work_dir.resolve()
work.mkdir(parents=True, exist_ok=True)
sys.path[:0] = [str(repo / 'tools/godtest'), str(repo)]
import godtest
import runner
from tools.debug import debugctl


def run_case(base, interrupt):
    base.mkdir()
    source = base / 'source'
    (source / 'app').mkdir(parents=True)
    engine = base / 'engine'
    engine.write_bytes(b'fixture engine')
    suite = base / 'suite'
    sessions = base / 'sessions'
    pointer = base / 'current.json'
    calls, captures, killed = [], {}, []
    identity = {'files': {}, 'digest': 'fixture', 'commit': 'fixture'}
    snapshot = {'root': str(source)}
    def popen(*_args, **_kwargs):
        return SimpleNamespace(pid=12000 + len(calls), poll=lambda: None)
    def wait_ready(_timeout, process, _port, _log):
        if interrupt and len(calls) == 1:
            raise KeyboardInterrupt()
        runner.write_json(calls[-1] / 'runtime.json', {'complete': True})
        return {'result': {'pid': process.pid}}
    def stop(_args):
        print(json.dumps({'stopped': True, 'forced': False, 'launcher_exit_code': 0}))
        return 0
    def do_run(manifest, output, **_kwargs):
        calls.append(output)
        path, capture = runner.run(manifest, output, godot=str(engine), snapshot=snapshot)
        captures[str(path)] = capture
        return path, capture
    def fake_report(path, **_kwargs):
        capture = captures[str(path)]
        success = not capture['failure']
        return {'run_dir': str(path), 'scenario': 'startup', 'aircraft': 'jensen-das-ugly-stik-60',
                'execution': capture['state'], 'data': 'valid' if success else 'ineligible',
                'coverage': 'complete' if success else 'partial', 'flight': 'not_run',
                'performance': 'not_qualified', 'issues': [capture['failure']] if not success else [],
                'rendered': False, 'requested_headless': True, 'rendering': {'status': 'not_requested'}}
    stdout, stderr = io.StringIO(), io.StringIO()
    with mock.patch.object(runner.sys, 'platform', 'linux'), \
         mock.patch.object(runner.platform, 'platform', return_value='Linux fixture'), \
         mock.patch.object(runner.platform, 'machine', return_value='fixture'), \
         mock.patch.object(runner, 'source_identity', return_value=identity), \
         mock.patch.object(runner, 'check_frozen', return_value=[]), \
         mock.patch.object(runner, '_bridge', return_value=debugctl), \
         mock.patch.object(debugctl.admission, 'enabled', return_value=False), \
         mock.patch.object(debugctl, 'reserve_port', return_value=49001), \
         mock.patch.object(debugctl, 'SESSIONS', sessions), \
         mock.patch.object(debugctl, 'CURRENT', pointer), \
         mock.patch.object(debugctl, '_OWNED_PROCESSES', {}), \
         mock.patch.object(debugctl.subprocess, 'Popen', side_effect=popen), \
         mock.patch.object(debugctl, 'wait_ready', side_effect=wait_ready), \
         mock.patch.object(debugctl, 'stop', side_effect=stop), \
         mock.patch.object(debugctl, 'kill_group', side_effect=lambda pid: killed.append(pid)), \
         mock.patch.object(godtest, 'run', side_effect=do_run), \
         mock.patch.object(godtest, 'report', side_effect=fake_report), \
         redirect_stdout(stdout), redirect_stderr(stderr):
        code = godtest.main(['campaign', 'startup', 'startup', '--headless', '--out', str(suite)])
    index = json.loads((suite / 'suite.json').read_text())
    return {'interrupted_first_readiness': interrupt, 'cli_exit': code, 'started_cases': len(calls),
            'first_child_kill_called': bool(killed), 'suite_complete': index['complete'],
            'first_execution_failure': captures[str(calls[0])]['failure'],
            'stderr': stderr.getvalue().splitlines()}


with tempfile.TemporaryDirectory(prefix='godtest-cancel-', dir=work) as name:
    root = Path(name).resolve()
    control = run_case(root / 'control', False)
    interrupt = run_case(root / 'interrupt', True)
    reproduced = (control['cli_exit'] == 0 and control['started_cases'] == 2 and
                  interrupt['cli_exit'] == 1 and interrupt['started_cases'] == 2 and
                  interrupt['first_child_kill_called'] and interrupt['suite_complete'])
    print(json.dumps({'control': control, 'interrupted': interrupt, 'reproduced': reproduced,
                      'no_real_child_or_godot': True}, indent=2, sort_keys=True))
    raise SystemExit(0 if reproduced else 1)
