"""Shared lifecycle helpers for queue fixtures."""

from contextlib import contextmanager

from tools.testqueue import observability


def _assert_writer_drained(test, writer):
    # An emitter can be between reserving a pending slot and queue.put().
    with writer._drained:
        pending = writer._pending
    test.assertEqual(pending, 0, "diagnostic writer still has pending records")
    test.assertEqual(writer.queue.unfinished_tasks, 0,
                     "diagnostic writer did not drain before fixture cleanup")


def _drain_writer(test, writer):
    # A previous dropped event makes flush return False even when drained.
    writer.flush(5)
    _assert_writer_drained(test, writer)


def _drain_observability(test):
    observability.flush(5)
    with observability._WRITERS_LOCK:
        writers = list(observability._WRITERS.values())
    for writer in writers:
        _assert_writer_drained(test, writer)


def drain_observability_after_test(test):
    """Register after temporary cleanup so accepted writes drain first (LIFO)."""
    test.addCleanup(_drain_observability, test)


def drain_writer_after_test(test, writer):
    """Register a private writer after its temporary directory (LIFO)."""
    test.addCleanup(_drain_writer, test, writer)


@contextmanager
def draining_observability(test):
    """Place after a TemporaryDirectory in a with statement to drain before removal."""
    try:
        yield
    finally:
        _drain_observability(test)


@contextmanager
def draining_writer(test, writer):
    """Drain a private writer before an enclosing temporary directory exits."""
    try:
        yield
    finally:
        _drain_writer(test, writer)
