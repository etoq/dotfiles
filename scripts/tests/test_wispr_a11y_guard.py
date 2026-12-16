"""Exercise recovery limits on fabricated counters, without connecting to AT-SPI."""
import contextlib
import importlib.machinery
import importlib.util
import io
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

source = Path(__file__).resolve().parents[1] / 'local-bin/wispr-a11y-guard'
loader = importlib.machinery.SourceFileLoader('wispr_guard', str(source))
spec = importlib.util.spec_from_loader(loader.name, loader)
guard = importlib.util.module_from_spec(spec)
loader.exec_module(guard)


class QueueRecovery(unittest.TestCase):
    def setUp(self):
        stack = contextlib.ExitStack()
        self.addCleanup(stack.close)
        self.runtime = Path(stack.enter_context(tempfile.TemporaryDirectory()))
        proc = self.runtime / 'proc'
        (proc / '101').mkdir(parents=True)
        (proc / '101/stat').write_text('101 (test helper) S 100 0 0')
        stack.enter_context(patch.object(guard, 'Path', side_effect=lambda p: proc if p == '/proc' else Path(p)))
        stack.enter_context(patch.object(guard, 'helper_identity', return_value='helper-start'))
        stack.enter_context(patch.object(guard, 'app_processes', return_value={100: ('wispr', 'start')}))
        self.restart = stack.enter_context(patch.object(guard, 'restart_app', return_value=True))
        stack.enter_context(contextlib.redirect_stdout(io.StringIO()))

    def observe(self, seconds, mib):
        props = {'UnixUserID': {'data': os.getuid()}, 'ProcessID': {'data': 101}}
        peer = (':1.2', props, {'OutgoingBytes': mib * 1024 * 1024})
        stats = {'data': [{'org.bus1.DBus.Debug.Stats.PeerAccounting': {'data': [peer]}}]}
        with patch.object(guard.time, 'monotonic', return_value=seconds):
            guard.app_health(guard.queued_helpers(stats), self.runtime, True)

    def test_recovers_only_after_two_consecutive_observations(self):
        self.observe(0, 16)
        self.observe(10, 15)
        self.observe(20, 16)
        self.restart.assert_not_called()
        self.observe(30, 16)
        self.restart.assert_called_once_with(100, ('wispr', 'start'))

    def test_extra_recovery_requires_critical_pressure_and_cooldown(self):
        self.observe(0, 16)
        self.observe(10, 16)
        self.observe(1809, 47)
        self.assertEqual(self.restart.call_count, 1)
        self.observe(1810, 16)
        self.observe(2109, 48)
        self.observe(2110, 47)
        self.assertEqual(self.restart.call_count, 2)
        self.observe(2120, 48)
        self.observe(2420, 48)
        self.assertEqual(self.restart.call_count, 3)

    def test_missing_helper_needs_ninety_seconds(self):
        with patch.object(guard, 'helper_identity', return_value=None):
            self.observe(10, 0)
            self.observe(99, 0)
            self.restart.assert_not_called()
            self.observe(100, 0)
            self.restart.assert_called_once()


if __name__ == '__main__':
    unittest.main()
