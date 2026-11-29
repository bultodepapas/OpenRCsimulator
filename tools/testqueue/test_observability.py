"""Regression coverage for best-effort, bounded MCP diagnostic logging."""
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import threading
from types import SimpleNamespace
import unittest
from unittest import mock

from tools.testqueue import observability, pool
from tools.testqueue._test_support import (
    drain_observability_after_test, drain_writer_after_test, draining_writer,
)


# Separate interpreters exercise the directory lock and writer instance identity.
_CHILD_WRITER = r'''
import sys
from tools.testqueue.observability import EventWriter

root, producer, start, count, max_bytes, backups = sys.argv[1:]
writer = EventWriter(root, max_bytes=int(max_bytes), backups=int(backups), capacity=256)
print("READY", flush=True)
sys.stdin.readline()
for number in range(int(start), int(start) + int(count)):
    if not writer.emit("test.record", producer=producer, number=number, detail={"padding": "x" * 280}):
        raise SystemExit("unexpected queue saturation")
if not writer.flush(15):
    raise SystemExit("diagnostic records were lost")
'''


def records(path):
    """Parse every complete record, including the terminating newline."""
    data = path.read_bytes()
    if data and not data.endswith(b'\n'):
        raise AssertionError(f'{path} has an incomplete last record')
    return [json.loads(line) for line in data.splitlines()]


def start_child(directory, producer, start, count, max_bytes, backups):
    return subprocess.Popen(
        [sys.executable, '-c', _CHILD_WRITER, str(directory), str(producer), str(start),
         str(count), str(max_bytes), str(backups)],
        cwd=Path(__file__).resolve().parents[2], stdin=subprocess.PIPE,
        stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
    )


def finish_child(test, process):
    try:
        stdout, stderr = process.communicate(input='\n', timeout=30)
    except subprocess.TimeoutExpired:
        process.kill()
        process.communicate()
        test.fail('writer process did not exit')
    test.assertEqual(process.returncode, 0, f'writer failed: {stdout}\n{stderr}')


class RedactionTests(unittest.TestCase):
    def test_nested_fields_bearer_url_credentials_and_bare_tokens_are_scrubbed(self):
        secrets = ('nested-api-value', 'nested-access-value', 'bearer-secret', 'alice',
                   'p4ssword', 'query-secret', 'sk-example_key_123',
                   'ghp_abcdefgh123456', 'AKIAABCDEFGHIJKLMNOP')
        source = {
            'request_id': 'req-123',
            'items': [{'ApiKey': secrets[0], 'nested': {'ACCESS-KEY': secrets[1]}}],
            'message': ('Authorization: Bearer bearer-secret https://alice:p4ssword@example.invalid/path'
                        '?token=query-secret sk-example_key_123 ghp_abcdefgh123456 AKIAABCDEFGHIJKLMNOP'),
        }
        result = observability.redact(source)
        serialized = json.dumps(result)
        for secret in secrets:
            with self.subTest(secret=secret):
                self.assertNotIn(secret, serialized)
        self.assertEqual(result['request_id'], 'req-123')
        self.assertEqual(result['items'][0]['ApiKey'], '[redacted]')
        self.assertEqual(result['items'][0]['nested']['ACCESS-KEY'], '[redacted]')
        self.assertIn('example.invalid/path', result['message'])

    def test_argument_summary_ignores_invalid_nested_jobs_and_arbitrary_text(self):
        arguments = {
            'request_id': 'req-12',
            'jobs': [
                {'script': 'res://tests/check.gd', 'platform': ['linux', 'darwin'],
                 'host': 'worker-1', 'timeout': 30, 'api_key': 'job-secret',
                 'command': 'do-not-log-this-command'},
                {'script': {'unexpected': 'nested-script-secret'}, 'platform': ['linux', {}],
                 'timeout': ['invalid-timeout-secret'], 'host': {'nested': 'host-secret'}},
                None, 'invalid-job-secret', ['invalid-list-secret'],
            ],
            'source': {'private': 'source-secret'},
            'text': 'arbitrary-ui-secret',
        }
        summary = observability.argument_summary(arguments)
        serialized = json.dumps(summary)
        for secret in ('job-secret', 'do-not-log-this-command', 'nested-script-secret',
                       'invalid-timeout-secret', 'host-secret', 'invalid-job-secret',
                       'invalid-list-secret', 'source-secret', 'arbitrary-ui-secret'):
            with self.subTest(secret=secret):
                self.assertNotIn(secret, serialized)
        self.assertEqual(summary['job_count'], 5)
        self.assertEqual(len(summary['jobs']), 2)
        self.assertEqual(summary['jobs'][0]['script'], 'res://tests/check.gd')
        self.assertEqual(summary['jobs'][0]['platform'], ['linux', 'darwin'])
        self.assertEqual(summary['jobs'][1]['script'], '[invalid script]')
        self.assertEqual(summary['jobs'][1]['platform'], '[invalid platform]')
        self.assertEqual(summary['jobs'][1]['timeout'], '[invalid number]')
        self.assertEqual(summary['jobs'][1]['host'], '[invalid value]')
        for invalid_jobs in ({'script': 'secret'}, 'secret', None, 42):
            with self.subTest(jobs=type(invalid_jobs).__name__):
                result = observability.argument_summary({'jobs': invalid_jobs})
                self.assertNotIn('secret', json.dumps(result))
                self.assertNotIn('jobs', result)

    def test_argument_summary_handles_extreme_numeric_job_values(self):
        # JSON can carry an integer too large for math.isfinite's float conversion.
        # Optional diagnostics must not raise while summarizing that input.
        summary = observability.argument_summary({
            'timeout': 10 ** 400,
            'jobs': [{'timeout': 10 ** 400, 'wait_s': -10 ** 400}],
        })
        self.assertEqual(summary['timeout'], '[invalid number]')
        self.assertEqual(summary['jobs'][0]['timeout'], '[invalid number]')
        self.assertEqual(summary['jobs'][0]['wait_s'], '[invalid number]')

    def test_rpc_string_ids_are_hashed_before_they_reach_disk(self):
        secret_id = 'client-private-id'
        expected = 'sha256:' + hashlib.sha256(secret_id.encode()).hexdigest()[:20]
        self.assertEqual(observability.rpc_identity(secret_id), expected)
        self.assertEqual(observability.rpc_identity(17), 17)
        self.assertIsNone(observability.rpc_identity(None))
        self.assertNotEqual(observability.rpc_identity(True), True)
        with tempfile.TemporaryDirectory(prefix='openrc-observe-', dir='/tmp' if os.name != 'nt' else None) as tmp:
            writer = observability.EventWriter(tmp)
            with draining_writer(self, writer):
                self.assertTrue(writer.emit('test.rpc', rpc_id=secret_id))
                self.assertTrue(writer.emit('test.rpc', rpc_id=17))
                self.assertTrue(writer.flush(5))
                path = Path(tmp) / 'mcp-events.jsonl'
                self.assertNotIn(secret_id, path.read_text(encoding='utf-8'))
                self.assertEqual([item['rpc_id'] for item in records(path)], [expected, 17])


class EventWriterTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix='openrc-observe-', dir='/tmp' if os.name != 'nt' else None)
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)

    def test_jsonl_records_are_bounded_even_with_many_large_scalar_fields(self):
        writer = observability.EventWriter(self.root, max_bytes=1024 * 1024)
        drain_writer_after_test(self, writer)
        self.assertTrue(writer.emit('test.large-detail', detail={'items': ['x' * 512 for _ in range(64)]}))
        self.assertTrue(writer.emit('test.large-envelope', **{f'field_{i}': 'y' * 600 for i in range(40)}))
        self.assertTrue(writer.flush(5))
        path = self.root / 'mcp-events.jsonl'
        lines = path.read_bytes().splitlines(keepends=True)
        self.assertEqual(len(lines), 2)
        for line in lines:
            self.assertLessEqual(len(line), observability.MAX_EVENT_BYTES)
            self.assertEqual(json.loads(line)['schema_version'], 1)
        self.assertTrue(json.loads(lines[0])['detail']['truncated'])

    def test_rotation_is_shared_and_bounded_across_process_restarts(self):
        for generation in range(3):
            process = start_child(self.root, f'process-{generation}', generation * 10, 10, 1024, 2)
            finish_child(self, process)
        paths = sorted(self.root.glob('mcp-events.jsonl*'))
        self.assertEqual({path.name for path in paths},
                         {'mcp-events.jsonl', 'mcp-events.jsonl.1', 'mcp-events.jsonl.2'})
        retained = []
        for path in paths:
            self.assertLessEqual(path.stat().st_size, 1024)
            retained.extend(records(path))
        self.assertLessEqual(sum(path.stat().st_size for path in paths), 3 * 1024)
        self.assertTrue(all(item['event'] == 'test.record' for item in retained))
        self.assertIn(('process-2', 29), {(item['producer'], item['number']) for item in retained})
        self.assertEqual(len({item['event_id'] for item in retained}), len(retained))

    def test_concurrent_process_writers_share_one_valid_stream(self):
        children = [start_child(self.root, f'process-{i}', 0, 25, 1024 * 1024, 2) for i in range(4)]
        ready = [threading.Event() for _ in children]
        responses = [None] * len(children)

        def await_ready(index, process):
            responses[index] = process.stdout.readline().strip()
            ready[index].set()

        readers = [threading.Thread(target=await_ready, args=(i, process), daemon=True)
                   for i, process in enumerate(children)]
        for reader in readers:
            reader.start()
        try:
            # Each independent process must reach the gate before any can write.
            for event in ready:
                self.assertTrue(event.wait(15), 'writer process did not reach the start gate')
            self.assertEqual(responses, ['READY'] * len(children))
            for process in children:
                process.stdin.write('\n')
                process.stdin.flush()
            for process in children:
                stdout, stderr = process.communicate(timeout=30)
                self.assertEqual(process.returncode, 0, f'writer failed: {stdout}\n{stderr}')
        finally:
            for process in children:
                if process.poll() is None:
                    process.kill()
                    process.communicate()
            for reader in readers:
                reader.join(5)
        lines = records(self.root / 'mcp-events.jsonl')
        self.assertEqual(len(lines), 100)
        self.assertEqual(len({item['event_id'] for item in lines}), 100)
        self.assertEqual({(item['producer'], item['number']) for item in lines},
                         {(f'process-{i}', number) for i in range(4) for number in range(25)})
        self.assertFalse((self.root / 'mcp-events.jsonl.1').exists())

    def test_blocked_disk_writer_does_not_block_emitter(self):
        writer = observability.EventWriter(self.root, capacity=4)
        drain_writer_after_test(self, writer)
        entered = threading.Event()
        release = threading.Event()
        self.addCleanup(release.set)
        emitted = threading.Event()
        original_write = writer._write
        result = []

        def gated_write(data, directory=None):
            entered.set()
            if not release.wait(10):
                raise OSError('test gate timed out')
            return original_write(data, directory)

        writer._write = gated_write
        self.assertTrue(writer.emit('test.first'))
        producer = threading.Thread(target=lambda: (result.append(writer.emit('test.second')), emitted.set()), daemon=True)
        try:
            self.assertTrue(entered.wait(5), 'writer never reached the gate')
            producer.start()
            self.assertTrue(emitted.wait(5), 'emitter waited for the blocked writer')
            self.assertEqual(result, [True])
            self.assertFalse(release.is_set())
        finally:
            release.set()
            if producer.ident is not None:
                producer.join(5)
        self.assertFalse(producer.is_alive())
        self.assertTrue(writer.flush(5))
        self.assertEqual([item['event'] for item in records(self.root / 'mcp-events.jsonl')],
                         ['test.first', 'test.second'])

    def test_saturated_queue_reports_loss_in_the_recovered_stream(self):
        writer = observability.EventWriter(self.root, capacity=1)
        drain_writer_after_test(self, writer)
        entered = threading.Event()
        release = threading.Event()
        self.addCleanup(release.set)
        original_write = writer._write

        def gated_write(data, directory=None):
            entered.set()
            if not release.wait(10):
                raise OSError('test gate timed out')
            return original_write(data, directory)

        writer._write = gated_write
        try:
            self.assertTrue(writer.emit('test.first'))
            self.assertTrue(entered.wait(5), 'writer never reached the gate')
            self.assertTrue(writer.emit('test.queued'))
            self.assertFalse(writer.emit('test.dropped'))
            self.assertEqual(writer.dropped, 1)
        finally:
            release.set()
        self.assertFalse(writer.flush(5), 'a dropped record must be reported by flush')
        self.assertEqual(writer.queue.unfinished_tasks, 0)
        stream = records(self.root / 'mcp-events.jsonl')
        losses = [item for item in stream if item['event'] == 'observability.loss']
        self.assertTrue(losses, 'recovered stream must report dropped events')
        self.assertEqual(losses[-1]['detail']['dropped_events'], 1)
        self.assertIn('test.queued', [item['event'] for item in stream])
        self.assertNotIn('test.dropped', [item['event'] for item in stream])

    def test_disk_error_makes_flush_false_and_next_event_reports_loss(self):
        writer = observability.EventWriter(self.root)
        drain_writer_after_test(self, writer)
        original_write = writer._write
        failed = []

        def fail_first_write(data, directory=None):
            if not failed:
                failed.append(True)
                raise OSError('simulated disk error')
            return original_write(data, directory)

        writer._write = fail_first_write
        self.assertTrue(writer.emit('test.lost'))
        self.assertFalse(writer.flush(5))
        self.assertEqual(writer.write_errors, 1)
        self.assertTrue(writer.emit('test.recovered'))
        self.assertFalse(writer.flush(5), 'prior loss must remain visible to flush')
        self.assertEqual(writer.queue.unfinished_tasks, 0)
        stream = records(self.root / 'mcp-events.jsonl')
        self.assertEqual([item['event'] for item in stream], ['observability.loss', 'test.recovered'])
        self.assertEqual(stream[0]['detail']['write_errors'], 1)

    def test_append_resynchronizes_after_a_partial_prior_record(self):
        path = self.root / 'mcp-events.jsonl'
        path.write_bytes(b'{"event":"interrupted"')
        writer = observability.EventWriter(self.root)
        drain_writer_after_test(self, writer)
        self.assertTrue(writer.emit('test.after-partial'))
        self.assertTrue(writer.flush(5))
        lines = path.read_bytes().splitlines(keepends=True)
        self.assertEqual(lines[0], b'{"event":"interrupted"\n')
        self.assertEqual(len(lines), 2)
        self.assertTrue(lines[1].endswith(b'\n'))
        self.assertEqual(json.loads(lines[1])['event'], 'test.after-partial')


class ObservabilityFixtureCleanupTests(unittest.TestCase):
    def test_private_writer_is_drained_after_a_fixture_failure(self):
        entered, release = threading.Event(), threading.Event()
        roots, written = [], []

        class FailingFixture(unittest.TestCase):
            def runTest(self):
                temporary = tempfile.TemporaryDirectory(prefix='openrc-private-cleanup-',
                                                         dir='/tmp' if os.name != 'nt' else None)
                root = Path(temporary.name)
                roots.append(root)
                self.addCleanup(temporary.cleanup)
                self.addCleanup(lambda: written.extend(records(root / 'logs/mcp-events.jsonl')))
                writer = observability.EventWriter(root / 'logs')
                drain_writer_after_test(self, writer)
                self.addCleanup(release.set)  # release the owned writer before its drain
                original_write = writer._write

                def gated_write(data, directory=None):
                    entered.set()
                    if not release.wait(10):
                        raise OSError('test gate timed out')
                    return original_write(data, directory)

                writer._write = gated_write
                self.assertTrue(writer.emit('test.before-failure'))
                self.assertTrue(entered.wait(5), 'writer never reached the gate')
                self.fail('injected fixture failure')

        result = unittest.TestResult()
        FailingFixture().run(result)
        self.assertEqual(len(result.failures), 1)
        self.assertIn('injected fixture failure', result.failures[0][1])
        self.assertEqual(result.errors, [])
        self.assertEqual([item['event'] for item in written], ['test.before-failure'])
        self.assertEqual(len(roots), 1)
        self.assertFalse(roots[0].exists())

    def test_fixture_waits_for_writes_before_removing_its_directory(self):
        temporary = tempfile.TemporaryDirectory(prefix='openrc-observe-cleanup-',
                                                 dir='/tmp' if os.name != 'nt' else None)
        root = Path(temporary.name)
        fixture = unittest.TestCase()
        fixture.addCleanup(temporary.cleanup)
        written = []
        fixture.addCleanup(lambda: written.extend(records(root / 'logs/mcp/mcp-events.jsonl')))
        drain_observability_after_test(fixture)

        writer = observability.EventWriter(root / 'logs/mcp', capacity=1)
        entered, release, draining = threading.Event(), threading.Event(), threading.Event()
        original_write, original_flush = writer._write, writer.flush

        def gated_write(data, directory=None):
            entered.set()
            if not release.wait(10):
                raise OSError('test gate timed out')
            return original_write(data, directory)

        def observed_flush(timeout=1):
            draining.set()
            return original_flush(timeout)

        writer._write, writer.flush = gated_write, observed_flush
        result = []
        cleanup_thread = None
        with mock.patch.object(observability, '_WRITERS', {os.getpid(): writer}):
            try:
                self.assertTrue(writer.emit('test.first'))
                self.assertTrue(entered.wait(5), 'writer never reached the gate')
                self.assertTrue(writer.emit('test.queued'))
                self.assertFalse(writer.emit('test.dropped'))
                cleanup_thread = threading.Thread(target=lambda: result.append(fixture.doCleanups()), daemon=True)
                cleanup_thread.start()
                self.assertTrue(draining.wait(5), 'fixture cleanup did not wait for the writer')
                self.assertTrue(root.exists(), 'fixture directory was removed before writes completed')
                self.assertTrue(cleanup_thread.is_alive())
            finally:
                release.set()
                if cleanup_thread is not None:
                    cleanup_thread.join(10)
                else:
                    writer.flush(5)
                    fixture.doCleanups()
        self.assertFalse(cleanup_thread.is_alive(), 'fixture cleanup did not finish')
        self.assertEqual(result, [True])  # prior logging loss must not prevent cleanup
        self.assertEqual([event['event'] for event in written],
                         ['test.first', 'observability.loss', 'test.queued'])
        self.assertEqual(writer.dropped, 1)
        self.assertFalse(root.exists())


class DisabledLoggingIntegrationTests(unittest.TestCase):
    def test_invalid_log_directory_does_not_change_remote_or_accepted_submit(self):
        with tempfile.TemporaryDirectory(prefix='openrc-observe-', dir='/tmp' if os.name != 'nt' else None) as tmp:
            authority = pool.Pool.__new__(pool.Pool)
            authority.root = Path(tmp)
            authority.config_path = Path(tmp) / 'pool.json'
            authority._snapshot = SimpleNamespace(hosts=[{'id': 'worker-1', 'local': False}])
            remote_result = {'state': 'RUNNING', 'request_id': 'abc123'}
            accepted = {'job': 'abc123', 'state': 'RUNNING', 'decision': {'selected': 'worker-1'}}
            with mock.patch.dict(os.environ, {'OPENRC_MCP_LOGGING': '0',
                                               'OPENRC_MCP_LOG_DIR': '~openrc-nonexistent-user/logs'}), \
                    mock.patch.object(authority, '_remote', return_value=remote_result) as remote, \
                    mock.patch.object(authority, '_submit', return_value=accepted) as submit:
                self.assertIs(authority.remote({'id': 'worker-1'}, 'status', {'request_id': 'abc123'}), remote_result)
                self.assertIs(authority.submit(Path(tmp), 'res://tests/check.gd', request_id='abc123'), accepted)
            remote.assert_called_once()
            submit.assert_called_once()


if __name__ == '__main__':
    unittest.main()
