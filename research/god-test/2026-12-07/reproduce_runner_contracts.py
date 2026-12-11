#!/usr/bin/env python3
"""Portable GOD TEST audit probes; no Godot, network, GPU, or real child process.

Usage:
  python reproduce_runner_contracts.py --repo /path/to/OpenRCsimulator --work-dir /scratch

All generated files live in a temporary directory under --work-dir and are removed
when the script exits. Launch behavior is exercised with mocked Popen and bridge
operations. Output is one JSON object. Exit 0 means every control passed and every
listed defect reproduced at the supplied revision.
"""
from __future__ import annotations

import argparse
from contextlib import redirect_stdout
import copy
import errno
import hashlib
import io
import json
from pathlib import Path
import sys
import tempfile
from types import SimpleNamespace
from unittest import mock


def arguments():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--repo', type=Path, required=True)
    parser.add_argument('--work-dir', type=Path, required=True,
                        help='Existing or new scratch directory for disposable fixtures')
    return parser.parse_args()


def main():
    args = arguments()
    repo = args.repo.expanduser().resolve()
    work = args.work_dir.expanduser().resolve()
    if not (repo / 'tools/godtest/runner.py').is_file():
        raise SystemExit('--repo does not name an OpenRCsimulator checkout')
    work.mkdir(parents=True, exist_ok=True)
    sys.path[:0] = [str(repo / 'tools/godtest'), str(repo)]
    import catalog
    import godtest
    import runner
    import test_godtest
    import test_tour_report
    import tour_report
    from analysis import report
    from tools.debug import debugctl

    def digest(value):
        return hashlib.sha256(json.dumps(value, sort_keys=True).encode()).hexdigest()

    def quiet_cli(path):
        output = io.StringIO()
        with redirect_stdout(output):
            code = godtest.main(['report', '--brief', str(path)])
        return {'exit_code': code, 'headline': output.getvalue().splitlines()[0]}

    def suite_probe(root):
        suite = root / 'fleet'
        suite.mkdir()
        plan = godtest.plan(godtest.parser().parse_args(['fleet', '--phase', 'startup', '--headless']))
        entries = []
        for number, manifest in enumerate(plan, 1):
            child = suite / f'{number:03d}-{manifest["id"]}'
            test_godtest.artifacts(child, rendered=False)
            runner.write_json(child / 'manifest.requested.json', manifest)
            runner.write_json(child / 'manifest.resolved.json', {**manifest, 'output_dir': str(child)})
            reduced = report(child, write=False)
            if not godtest._case_success(reduced):
                raise AssertionError(f'valid suite control rejected: {reduced["issues"]}')
            entries.append({key: reduced[key] for key in ('run_dir', 'scenario', 'aircraft', 'execution',
                                                           'data', 'coverage', 'flight', 'performance', 'issues')})
        index = {'format': 'openrc-godtest-suite-v1', 'suite': 'fleet',
                 'planned_cases': plan, 'complete': True, 'cases': entries}
        runner.write_json(suite / 'suite.json', index)
        control = quiet_cli(suite)
        index['cases'] = entries[:1]
        runner.write_json(suite / 'suite.json', index)
        missing = quiet_cli(suite)
        index['cases'] = [entries[0]] * len(entries)
        runner.write_json(suite / 'suite.json', index)
        duplicated = quiet_cli(suite)
        return {'planned_count': len(plan), 'control': control, 'one_case': missing,
                'same_child_repeated': duplicated,
                'reproduced': len(plan) > 1 and all(x['exit_code'] == 0 for x in (control, missing, duplicated))}

    def snapshot_probe(root):
        fixture = root / 'snapshot'
        source = fixture / 'source'
        (source / 'app/.godot/imported').mkdir(parents=True)
        (source / 'app/project.godot').write_bytes(b'[application]\nconfig/name="fixture"\n')
        (source / 'app/behavior.gd').write_bytes(b'original behavior')
        (source / 'app/.godot/imported/fixture.bin').write_bytes(b'import')
        files = {p: runner.file_hash(source / p) for p in ('app/project.godot', 'app/behavior.gd')}
        imports = {'app/.godot/imported/fixture.bin': runner.file_hash(source / 'app/.godot/imported/fixture.bin')}
        snapshot = {'format': 'openrc-godtest-source-v1', 'root': str(source), 'files': files,
                    'imports': imports, 'source_digest': digest(files), 'imported_digest': digest(imports)}
        intact = runner.check_frozen(snapshot)
        (source / 'app/behavior.gd').write_bytes(b'modified behavior')
        changed = runner.check_frozen(snapshot)
        damaged = copy.deepcopy(snapshot)
        del damaged['files']['app/behavior.gd']
        checked = runner.check_frozen(damaged)
        engine = fixture / 'engine'
        engine.write_bytes(b'fixture engine')
        output = fixture / 'run'
        launches = []
        def launch(_arguments):
            launches.append((source / 'app/behavior.gd').read_text())
            runner.write_json(output / 'runtime.json', {'complete': True})
            print(json.dumps({'ok': True, 'port': 49001, 'pid': 10001}))
            return 0
        def stop(_arguments):
            print(json.dumps({'stopped': True, 'forced': False, 'launcher_exit_code': 0}))
            return 0
        bridge = SimpleNamespace(launch=launch, stop=stop, godot=lambda: str(engine),
                                 alive=lambda _pid: False,
                                 session_for=lambda _port: {'command': [str(engine)]})
        identity = {'files': {}, 'digest': 'fixture', 'commit': 'fixture'}
        with mock.patch.object(runner.sys, 'platform', 'linux'), \
             mock.patch.object(debugctl.admission, 'enabled', return_value=False), \
             mock.patch.object(runner, 'source_identity', return_value=identity), \
             mock.patch.object(runner, '_bridge', return_value=bridge), \
             redirect_stdout(io.StringIO()):
            _, capture = runner.run(catalog.scenario('startup', {'headless': True}), output,
                                    godot=str(engine), snapshot=damaged)
        tour_error = None
        try:
            tour_report._frozen(output, {})
        except ValueError as error:
            tour_error = str(error)
        mismatch = damaged['source_digest'] != digest(damaged['files'])
        return {'intact_changed_paths': intact, 'changed_file_control': changed,
                'receipt_digest_mismatch': mismatch, 'damaged_receipt_changed_paths': checked,
                'mock_launched_file_contents': launches, 'run_state': capture['state'],
                'run_source_changed': capture['source_changed'],
                'run_changed_frozen_files': capture['changed_frozen_files'],
                'subsequent_tour_rejection': tour_error,
                'reproduced': intact == [] and changed == ['app/behavior.gd'] and mismatch
                              and checked == [] and launches == ['modified behavior']
                              and capture['source_changed'] is False and bool(tour_error)}

    def plane_identity_probe(root):
        case_root = root / 'identity'
        case_root.mkdir()
        suite, index = test_tour_report.fixture(case_root)
        test_tour_report.add_monitors(suite, index)
        child = Path(index['cases'][0]['run_dir'])
        before = report(child, write=False)
        suite_before = tour_report.report_tour(suite, write=False)
        control = {'child_data': before['data'], 'child_coverage': before['coverage'],
                   'child_report_cli': quiet_cli(child), 'suite_data': suite_before['data'],
                   'suite_coverage': suite_before['coverage'], 'suite_performance': suite_before['performance']}
        runtime = test_tour_report.read(child / 'runtime.json')
        runtime['identity']['selection']['aircraft'] = 'different-aircraft'
        runtime['identity']['flight_aircraft']['flight'] = 'different-aircraft'
        runner.write_json(child / 'runtime.json', runtime)
        after = report(child, write=False)
        suite_after = tour_report.report_tour(suite, write=False)
        damaged = {'child_data': after['data'], 'child_coverage': after['coverage'],
                   'child_issues': after['issues'], 'child_report_cli': quiet_cli(child),
                   'suite_data': suite_after['data'], 'suite_coverage': suite_after['coverage'],
                   'suite_identity_issues': [issue for issue in suite_after['issues'] if 'aircraft' in issue][:2]}
        return {'control': control, 'contradictory_receipts': damaged,
                'reproduced': control['child_report_cli']['exit_code'] == 0 and control['suite_data'] == 'valid'
                              and damaged['child_data'] == 'valid' and damaged['child_coverage'] == 'complete'
                              and damaged['child_report_cli']['exit_code'] == 0
                              and damaged['suite_data'] == 'ineligible' and len(damaged['suite_identity_issues']) == 2}

    def lifecycle_case(root, stage):
        root.mkdir()
        engine = root / 'engine'
        engine.write_bytes(b'fixture engine')
        source = root / 'source'
        (source / 'app').mkdir(parents=True)
        output = root / 'run'
        sessions = root / 'sessions'
        pointer = root / 'current.json'
        state = {'alive': True}
        fake = SimpleNamespace(pid=12345678, poll=lambda: None if state['alive'] else 0)
        stop_calls, owned, private_calls = [], {}, {'sessions': 0, 'current': 0}
        identity = {'files': {}, 'digest': 'fixture', 'commit': 'fixture'}
        original_write, original_private = Path.write_text, debugctl.write_private
        def fail():
            if stage == 'interrupt_launch_receipt':
                raise KeyboardInterrupt()
            raise OSError(errno.ENOSPC, 'injected launch receipt failure')
        def write_text(path, *values, **kwargs):
            if path.name == 'launch.json' and stage in ('launch_receipt', 'interrupt_launch_receipt'):
                fail()
            return original_write(path, *values, **kwargs)
        def write_private(path, value):
            slot = 'current' if path == pointer else 'sessions'
            private_calls[slot] += 1
            n = private_calls[slot]
            labels = {('sessions', 1): 'first_session', ('current', 1): 'first_current',
                      ('sessions', 2): 'ready_session', ('current', 2): 'ready_current'}
            if labels[(slot, n)] == stage:
                fail()
            return original_private(path, value)
        def ready(*_values):
            runner.write_json(output / 'runtime.json', {'complete': True})
            return {'result': {'pid': fake.pid}}
        def stop(values):
            stop_calls.append(values)
            state['alive'] = False
            owned.pop(fake.pid, None)
            print(json.dumps({'stopped': True, 'forced': False, 'launcher_exit_code': 0}))
            return 0
        outcome = 'returned'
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
             mock.patch.object(debugctl, '_OWNED_PROCESSES', owned), \
             mock.patch.object(debugctl.subprocess, 'Popen', return_value=fake) as popen, \
             mock.patch.object(debugctl, 'wait_ready', side_effect=ready), \
             mock.patch.object(debugctl, 'stop', side_effect=stop), \
             mock.patch.object(debugctl, 'write_private', side_effect=write_private), \
             mock.patch.object(debugctl, 'kill_group') as killed, \
             mock.patch.object(Path, 'write_text', write_text), \
             redirect_stdout(io.StringIO()):
            try:
                _, result = runner.run(catalog.scenario('startup', {'headless': True}), output,
                                       godot=str(engine), snapshot={'root': str(source)})
            except KeyboardInterrupt:
                outcome = 'KeyboardInterrupt re-raised'
                result = json.loads((output / 'execution.json').read_text())
        return {'case': stage, 'popen_called': popen.called, 'outcome': outcome,
                'failure': result['failure'], 'shutdown': result['shutdown'],
                'fake_child_alive': state['alive'], 'owned_handle_retained': fake.pid in owned,
                'stop_calls': stop_calls, 'kill_calls': killed.call_count,
                'launch_receipt_exists': (output / 'bridge/launch.json').exists(),
                'session_record_exists': (sessions / '49001.json').exists(),
                'execution_receipt_exists': (output / 'execution.json').exists()}

    def lifecycle_probe(root):
        stages = ['control', 'launch_receipt', 'first_session', 'first_current',
                  'ready_session', 'ready_current', 'interrupt_launch_receipt']
        cases = [lifecycle_case(root / stage, stage) for stage in stages]
        control, failures = cases[0], cases[1:]
        return {'cases': cases,
                'reproduced': control['popen_called'] and not control['fake_child_alive']
                              and bool(control['stop_calls']) and not control['failure']
                              and all(case['popen_called'] and case['fake_child_alive']
                                      and not case['stop_calls'] and case['kill_calls'] == 0
                                      and case['shutdown'] == {} and case['failure'] for case in failures)}

    with tempfile.TemporaryDirectory(prefix='godtest-audit-', dir=work) as temporary:
        root = Path(temporary).resolve()
        findings = {'ordinary_suite_roster': suite_probe(root),
                    'snapshot_receipt_integrity': snapshot_probe(root),
                    'fixed_wing_identity': plane_identity_probe(root),
                    'launch_receipt_cleanup': lifecycle_probe(root)}
    output = {'repo': str(repo), 'work_dir': str(work), 'no_real_child_or_godot': True,
              'findings': findings, 'all_reproduced': all(row['reproduced'] for row in findings.values())}
    print(json.dumps(output, indent=2, sort_keys=True))
    return 0 if output['all_reproduced'] else 1


if __name__ == '__main__':
    raise SystemExit(main())
