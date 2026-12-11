#!/usr/bin/env python3
"""Portable, isolated mock-bridge probes. No Godot, network, session or profile access."""
from __future__ import annotations
import argparse
import tempfile
import contextlib
import io
import json
import sys
from pathlib import Path
from unittest.mock import patch

sys.dont_write_bytecode = True
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--repo', type=Path, required=True)
parser.add_argument('--work-dir', type=Path, required=True)
options = parser.parse_args()
repo = options.repo.resolve()
options.work_dir.mkdir(parents=True, exist_ok=True)
_temporary = tempfile.TemporaryDirectory(prefix='openrc-agent-audit-', dir=options.work_dir)
scratch = Path(_temporary.name)
sys.path.insert(0, str(repo / 'tools/debug'))
sys.path.insert(0, str(repo))
import debugctl
import mcp_server


def capture(fn):
    out, err = io.StringIO(), io.StringIO()
    with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
        result = fn()
    return {'status': result, 'stdout': out.getvalue(), 'stderr': err.getvalue()}


def record(seq, level):
    return {'seq': seq, 'level': level, 'text': f'{level} {seq}'}


def crawl_case(warnings):
    class Fake:
        screens = ['home']
        entries = []
        def result(self, cmd, args=None, **kwargs):
            args = args or {}
            if cmd == 'logs':
                # Exact relevant debug_log.gd:since behavior: filter by level,
                # oldest first, default bridge limit 200.
                levels = set(args.get('level', '').split(',')) if args.get('level') else None
                entries = [r for r in self.entries if r['seq'] > args.get('since', 0)
                           and (not levels or r['level'] in levels)][:args.get('limit', 200)]
                return {'records': entries, 'last_seq': len(self.entries), 'dropped': 0}
            if cmd == 'state': return {'route': 'home', 'screens': self.screens[:]}
            if cmd == 'open' and not args: return ['settings']
            if cmd == 'open':
                self.screens.append('settings')
                self.entries = [record(i + 1, 'warning') for i in range(warnings)]
                self.entries.append(record(warnings + 1, 'error'))
                return {'opened': 'settings'}
            if cmd == 'ui': return {'controls': [{'disabled': False}]}
            if cmd == 'close': self.screens.pop(); return {'closed': 'settings'}
            raise AssertionError(cmd)
    fake = Fake()
    with patch.object(debugctl, 'refuse_ambiguous', return_value=False), patch.object(debugctl, 'result_of', side_effect=fake.result):
        output = capture(lambda: debugctl.crawl([]))
    output['actual_error_count'] = sum(r['level'] == 'error' for r in fake.entries)
    output['visible_final_summary'] = output['stdout'].splitlines()[-1]
    del output['stdout']
    return output


def run_case(between):
    scenario = scratch / 'two_commands.txt'
    scenario.write_text('first_action\nsecond_action\n', encoding='utf-8')
    class Fake:
        entries = []
        injected = False
        calls = []
        def result(self, cmd, args=None, **kwargs):
            args = args or {}
            self.calls.append(cmd)
            if cmd == 'ping': return {'log_seq': len(self.entries)}
            if cmd == 'first_action':
                if not between: self.entries.append(record(1, 'error'))
                return {}
            if cmd == 'second_action': return {}
            if cmd == 'logs':
                snapshot = [r for r in self.entries if r['seq'] > args['since']]
                if between and not self.injected:
                    # The asynchronous error appears just after the first read's
                    # snapshot, before the next per-command ping's log cursor.
                    self.entries.append(record(1, 'error'))
                    self.injected = True
                return {'records': snapshot, 'last_seq': len(snapshot), 'dropped': 0}
            raise AssertionError(cmd)
    fake = Fake()
    with patch.object(debugctl, 'refuse_ambiguous', return_value=False), patch.object(debugctl, 'result_of', side_effect=fake.result), patch.object(debugctl, 'show', return_value=None):
        output = capture(lambda: debugctl.run_script([str(scenario), '--fail-on-error']))
    return {'status': output['status'], 'actual_error_count': len(fake.entries), 'calls': fake.calls,
            'stderr': output['stderr'].strip()}


def soak_case(cycles):
    scenario = scratch / 'soak.txt'
    scenario.write_text('state\n', encoding='utf-8')
    calls = []
    def fake_result(cmd, args=None, **kwargs):
        if cmd == 'ping': return {'log_seq': 0}
        if cmd == 'logs': return {'records': []}
        if cmd == 'wait': return {}
        if cmd == 'objects':
            return {'totals': {'nodes': 1, 'orphans': 0, 'resources': 0, 'static_memory_mib': 1},
                    'diff': {'totals': {}, 'classes': {}, 'orphans': {}}}
        raise AssertionError(cmd)
    with patch.object(debugctl, 'refuse_ambiguous', return_value=False), patch.object(debugctl, 'result_of', side_effect=fake_result), patch.object(debugctl, 'execute_quiet', side_effect=lambda line: calls.append(line)), patch.object(debugctl, 'rss_mib', return_value=None), patch.object(debugctl, 'current_session', return_value={}):
        output = capture(lambda: debugctl.soak([str(scenario), '--warmup', '0', '--cycles', str(cycles)]))
    return {'status': output['status'], 'executed_actions': len(calls), 'summary': output['stdout'].splitlines()[-1]}


def override_case(override):
    payloads = []
    class FakeSocket:
        def __enter__(self): return self
        def __exit__(self, *args): return False
        def sendall(self, data):
            self.payload = json.loads(data)
            payloads.append(self.payload)
        def recv(self, n):
            response = {'id': self.payload['id'], 'ok': True, 'result': {'handled_cmd': self.payload['cmd']}}
            return (json.dumps(response) + '\n').encode()
    args = {'command': 'state', 'args': {'cmd': 'quit'} if override else {}}
    message = {'jsonrpc': '2.0', 'id': 7, 'method': 'tools/call',
               'params': {'name': 'sim_command', 'arguments': args}}
    with patch.object(debugctl.admission, 'enabled', return_value=False), patch.object(debugctl, 'token', return_value=''), patch.object(debugctl, 'port', return_value=47870), patch.object(debugctl.socket, 'create_connection', side_effect=lambda *a, **k: FakeSocket()):
        response = mcp_server.handle(message)
    return {'intended': args['command'], 'wire_command': payloads[0]['cmd'],
            'is_error': response['result']['isError'],
            'content': response['result']['content'][0]['text']}


if __name__ == '__main__':
    results = {
        'crawl_control_199_warnings': crawl_case(199),
        'crawl_failure_200_warnings': crawl_case(200),
        'run_control_error_during_action': run_case(False),
        'run_failure_error_between_checks': run_case(True),
        'soak_control_two_cycles': soak_case(2),
        'soak_failure_zero_cycles': soak_case(0),
        'command_control': override_case(False),
        'command_failure_reserved_field': override_case(True),
    }
    assert results['crawl_control_199_warnings']['status'] == 1
    assert results['crawl_failure_200_warnings']['actual_error_count'] == 1 and results['crawl_failure_200_warnings']['status'] == 0
    assert results['run_control_error_during_action']['status'] == 1
    assert results['run_failure_error_between_checks']['actual_error_count'] == 1 and results['run_failure_error_between_checks']['status'] == 0
    assert results['soak_control_two_cycles']['executed_actions'] == 2
    assert results['soak_failure_zero_cycles']['status'] == 0 and results['soak_failure_zero_cycles']['executed_actions'] == 0
    assert results['command_control']['wire_command'] == 'state'
    assert results['command_failure_reserved_field']['wire_command'] == 'quit' and not results['command_failure_reserved_field']['is_error']
    print(json.dumps(results, indent=2))
