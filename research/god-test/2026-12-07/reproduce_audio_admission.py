"""Portable audit of gameplay-audio evidence admission; no Godot or devices."""
from __future__ import annotations

import argparse
import copy
import contextlib
import io
import json
import math
from pathlib import Path
import sys
import tempfile
from types import SimpleNamespace
from unittest.mock import patch


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--repo', type=Path, required=True)
    args = parser.parse_args()
    root = args.repo.resolve()
    sys.path.insert(0, str(root / 'tools' / 'audio'))
    import numpy as np
    import check_captures
    import check_fleet_sequence
    from test_capture_checks import CaptureCheckTests, LIVE_FRAMES, write_wave

    CaptureCheckTests.setUpClass()
    try:
        prefix = CaptureCheckTests.live_prefix
        original = copy.deepcopy(CaptureCheckTests.live_report)
        def run(report: dict, amplitude: int = 3000) -> dict:
            write_wave(prefix.with_suffix('.wav'), np.full((LIVE_FRAMES, 2), amplitude, dtype='<i2'))
            prefix.with_suffix('.json').write_text(json.dumps(report), encoding='utf-8')
            result = check_captures.analyze(prefix)
            return {'passed': result['passed'], 'failures': result['failures'],
                    'reported_driver': result['driver'], 'reported_peak_dbfs': result['peak_dbfs'],
                    'measured_pcm_peak_dbfs': 20 * math.log10(amplitude / 32768)}
        control = run(original)
        assert control['passed'], control
        dummy = copy.deepcopy(original)
        dummy['driver'] = 'Dummy'
        dummy_result = run(dummy)
        contradictory_peak = run(original, 31500)
        assert dummy_result['passed'], dummy_result
        assert contradictory_peak['passed'], contradictory_peak
        truthful_peak = copy.deepcopy(original)
        truthful_peak['peak_dbfs'] = 20 * math.log10(31500 / 32768)
        peak_control = run(truthful_peak, 31500)
        assert not peak_control['passed'], peak_control
        invocations = []
        def fake_process(command, **_kwargs):
            invocations.append(command)
            return SimpleNamespace(returncode=0, stdout='FLEET_AIRCRAFT_ID=fixture-aircraft\n', stderr='')
        with tempfile.TemporaryDirectory(prefix='openrc-audio-analyze-audit-') as tmp:
            cli = ['check_fleet_sequence.py', '--analyze-only', '--out-dir', tmp,
                   '--aircraft', 'fixture-aircraft', '--godot', '/fixture/no-real-godot']
            with patch.object(sys, 'argv', cli), patch.object(check_fleet_sequence.subprocess, 'run', side_effect=fake_process), \
                    patch.object(check_fleet_sequence, 'source_loop_metrics', return_value=[]), contextlib.redirect_stdout(io.StringIO()):
                offline_exit = check_fleet_sequence.main()
        assert len(invocations) == 1 and '--list' in invocations[0], invocations
        print(json.dumps({'scope': 'synthetic fixtures through the production Python checker; no engine/audio hardware',
                          'all_reproduced': True,
                          'control': control, 'dummy_driver': dummy_result,
                          'contradictory_peak': contradictory_peak, 'truthful_high_peak_control': peak_control,
                          'analyze_only_launch': {'subprocess_calls': len(invocations),
                                                  'requested_executable': invocations[0][0],
                                                  'catalog_arguments': invocations[0][1:],
                                                  'exit_code': offline_exit,
                                                  'note': 'Catalog subprocess mocked; exit 1 is expected for deliberately missing captures. The finding is the engine invocation before offline analysis.'}}, indent=2))
    finally:
        CaptureCheckTests.tearDownClass()
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
