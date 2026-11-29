"""Hard-deadline enforcement must not depend on attempt storage."""
from pathlib import Path
import threading
import time
import unittest
from unittest import mock

from tools.testqueue.worker import Worker


class DeadlineObserverTests(unittest.TestCase):
    def setUp(self):
        self.worker = Worker.__new__(Worker)
        self.worker.lock = threading.Lock()
        self.worker._process_lock = threading.Lock()
        self.process = mock.Mock()
        self.process.alive.return_value = True
        self.worker.active = {"attempt": self.process}
        self.expired = threading.Event()
        self.finished = threading.Event()

    def run_watchdog(self):
        self.worker._deadline_watchdog(
            "attempt", self.process, Path("/unavailable-attempt"),
            time.monotonic() - 1, self.expired, self.finished,
        )

    def test_deadline_terminates_while_storage_and_ready_file_are_blocked(self):
        held = threading.Event()
        release = threading.Event()
        terminated = threading.Event()
        ready_accessed = threading.Event()
        self.process.terminate.side_effect = terminated.set

        def hold_storage():
            with self.worker.lock:
                held.set()
                release.wait(5)

        def blocked_ready(*args, **kwargs):
            ready_accessed.set()
            release.wait(5)
            return False

        monitor = threading.Thread(target=hold_storage, daemon=True)
        watchdog = threading.Thread(target=self.run_watchdog, daemon=True)
        monitor.start()
        self.assertTrue(held.wait(2))
        try:
            with mock.patch.object(Path, "exists", side_effect=blocked_ready), \
                    mock.patch.object(Path, "read_text", side_effect=blocked_ready):
                watchdog.start()
                self.assertTrue(terminated.wait(2), "deadline waited for attempt storage")
                self.assertTrue(self.expired.is_set())
                self.assertFalse(ready_accessed.is_set())
                self.assertTrue(monitor.is_alive(), "storage was released before termination")
                self.assertIs(self.worker.active["attempt"], self.process)
        finally:
            release.set()
            monitor.join(2)
            if watchdog.ident is not None:
                watchdog.join(2)
        self.assertFalse(watchdog.is_alive())
        self.process.terminate.assert_called_once_with()

    def test_completed_or_replaced_attempt_is_not_timed_out(self):
        self.process.alive.return_value = False
        self.run_watchdog()
        self.assertFalse(self.expired.is_set())
        self.process.terminate.assert_not_called()

        self.worker.active["attempt"] = object()
        self.process.alive.reset_mock()
        self.run_watchdog()
        self.process.alive.assert_not_called()
        self.process.terminate.assert_not_called()

    def test_failed_termination_keeps_ownership_for_monitor_cleanup(self):
        self.process.terminate.side_effect = RuntimeError("termination uncertain")
        self.run_watchdog()
        self.assertTrue(self.expired.is_set())
        self.assertIs(self.worker.active["attempt"], self.process)
        self.process.terminate.assert_called_once_with()


if __name__ == "__main__":
    unittest.main()
