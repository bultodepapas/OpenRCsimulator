"""Retained-evidence controls and counterexamples for physical courses."""
import copy
import hashlib
import json
import math
import tempfile
from pathlib import Path
import unittest

import course_catalog as catalog
import course_evidence as evidence


def manifest(name):
    return {"id": name, "landscape": "club_field", "entry": "continuous", "weather": "calm",
            "time": "day", "sky": "clear", "cycles": 1, **copy.deepcopy(catalog.newcases()[name])}


def base(name):
    m = manifest(name)
    vehicle = m['aircraft']
    model = 'mt8-bisonte-electric-4wd-estimate-v1' if vehicle == catalog.CARS[0] else vehicle
    backend = {'backend': 'fixture'}
    ident = {'vehicle_id': vehicle, 'model_id': model, 'field_id': 'default',
             'course_id': m['course']['course_id'], 'course_identity': 'a' * 64, 'backend': backend}
    runtime = {'identity': {'flight_aircraft': {'requested': vehicle, 'flight': vehicle, 'model': model},
              'backend': backend, 'field': {'sha256': 'a' * 64},
              'physics': {'course': {'sha256': 'a' * 64}, 'spawn_id': 'track_start',
              'race': {'course': 'a' * 64, 'ruleset': 'openrc-local-race-v1', 'path_policy': 'openrc-chord-path-v2'}}}}
    kind = m['course']['kind']
    phase_name = catalog.COURSE_PHASES[kind]
    if kind == 'runway_takeoff':
        ident['runway'] = {'center_north_m': 15., 'center_east_m': 0.,
                           'length_east_west_m': 100., 'width_north_south_m': 12.}
    elif kind == 'drone_race':
        ident.update(gate_ids=['g0', 'g1', 'g2'], ruleset='openrc-local-race-v1', path_policy='openrc-chord-path-v2',
                     gates=[{'id': 'g'+str(i), 'c': [0., i*.04, -2.], 'n': [0., 1., 0.],
                             'u': [-1., 0., 0.], 'v': [0., 0., 1.], 'w': 1., 'h': 1.} for i in range(3)])
    else:
        ident['track'] = {'id': 'bisonte-dirt-circuit', 'center_north_m': 45., 'center_east_m': 0., 'half_straight_m': 12.,
                          'radius_m': 6., 'lane_width_m': 3.2,
                          'spawns': [{'id': 'track_start', 'north_m': 39., 'east_m': -9., 'heading_rad': 1.5707963267948966}],
                          'ramps': [{'id': 'tabletop', 'north_m': 39., 'east_m': -4., 'height_m': .48,
                                     'approach_m': 1., 'deck_m': .45, 'descent_m': 1.8, 'width_m': 3.2}]}
    begin = {'type': 'begin', 'cycle': 0, 'phase_index': 1, 'phase_id': f'0-1-{phase_name}',
             'name': phase_name, 'tick': 0, 'identity': ident}
    if kind == 'runway_takeoff':
        begin['initial_state'] = {'position': [15, -20, 0], 'velocity_ned': [0, 0, 0],
                                  'attitude': [1, 0, 0, 0]}
    runtime['identity']['course'] = copy.deepcopy(ident)
    phase = {'name': phase_name, 'cycle': 0, 'index': 1, 'id': begin['phase_id'], 'requested': True,
             'status': 'complete', 'start_tick': 0}
    return m, runtime, begin, phase, []


def sample(tick, pos, vel, support=None, contacts=None):
    row = {'type': 'sample', 'cycle': 0, 'phase_index': 1, 'tick': tick, 'time_s': tick/240,
           'position': list(pos), 'velocity_ned': list(vel), 'attitude': [1., 0., 0., 0.],
           'paused': False, 'crashed': False, 'agl_m': max(0., -pos[2])}
    if support is not None:
        row.update(support=support, contact_rows=contacts or [])
        if 'hull_count' in support:
            row.update(damage_stage='intact', wall_contact_count=0,
                       damage={'body_damage': 0., 'suspension_damage': 0., 'drive_scale': 1.})
    return row


def runway():
    f = base('runway-takeoff-calm')
    for t in range(1, 121):
        p = [15, -20+t*.02, 0]
        rows = [{'grounded': True, 'position': p, 'normal_n': 10, 'longitudinal_force_n': 1,
                 'lateral_force_n': 0, 'slip_speed_mps': .1, 'mu': .8, 'rolling': .03}]
        f[-1].append(sample(t, p, [0, 4.8, 0], {'wheel_count': 1, 'airborne': False}, rows))
    for t in range(121, 2282):
        f[-1].append(sample(t, [15, -20+t*.02, -(t-120)/120], [0, 4.8, -2],
                            {'wheel_count': 0, 'airborne': True}))
    return f


def drone():
    f = base('drone-oval-lap')
    events = [('race_countdown', 1), ('race_go', 721), ('race_gate', 723), ('race_gate', 725),
              ('race_gate', 727), ('race_lap', 727)]
    for tick in range(1, 729):
        for n, (kind, when) in enumerate(events):
            if when != tick: continue
            event_time = (tick-1)/240 if kind in ('race_countdown', 'race_go') else (tick-.5)/240
            ev = {'type': kind, 'attempt': 1, 'event_id': f'race-1-{tick}-{n}', 'time_s': event_time}
            if kind == 'race_countdown': ev['countdown_ticks'] = 720
            if kind == 'race_gate':
                index = (tick-723)//2
                ev.update(gate=index, gate_id='g'+str(index), lap=1, u_m=0., v_m=0.)
            if kind == 'race_lap': ev.update(lap=1, duration_s=6.5/240)
            f[-1].append({'type': 'event', 'cycle': 0, 'phase_index': 1, 'tick': tick, 'event': ev})
        distance = max(0, tick - 721)
        f[-1].append(sample(tick, [0, -.03+distance*.02, -2], [0, 4.8 if distance else 0, 0]))
    return f


def drone_race():
    f = base('drone-oval-race')
    events = [('race_countdown', 1, {}), ('race_go', 721, {})]
    lap_end_times = []
    for lap in range(1, 4):
        first = 723 + (lap - 1) * 14
        for index in range(3):
            events.append(('race_gate', first + 2 * index,
                           {'gate': index, 'gate_id': 'g' + str(index), 'lap': lap, 'u_m': 0., 'v_m': 0.}))
        end_tick = first + 4
        lap_end_times.append((end_tick - .5) / 240)
        start_time = 3.0 if lap == 1 else lap_end_times[-2]
        events.append(('race_lap', end_tick, {'lap': lap, 'duration_s': lap_end_times[-1] - start_time}))
    durations = [lap_end_times[0] - 3.0, lap_end_times[1] - lap_end_times[0],
                 lap_end_times[2] - lap_end_times[1]]
    events.append(('race_finish', 755, {'laps': 3, 'total_s': lap_end_times[-1] - 3.0,
                                       'lap_durations_s': durations}))
    position = -.03
    for tick in range(1, 757):
        for serial, (kind, when, fields) in enumerate(events):
            if when != tick: continue
            event_time = (tick-1)/240 if kind in ('race_countdown', 'race_go') else (tick-.5)/240
            ev = {'type': kind, 'attempt': 1, 'event_id': f'race-1-{tick}-{serial}', 'time_s': event_time, **fields}
            if kind == 'race_countdown': ev['countdown_ticks'] = 720
            f[-1].append({'type': 'event', 'cycle': 0, 'phase_index': 1, 'tick': tick, 'event': ev})
        direction = (1 if 722 <= tick <= 728 or 736 <= tick <= 742 or 750 <= tick <= 756
                     else -1 if 729 <= tick <= 735 or 743 <= tick <= 749 else 0)
        position += direction * .02
        f[-1].append(sample(tick, [0, position, -2], [0, direction * 4.8, 0]))
    return f


def car():
    f = base('bisonte-fast-tabletop')
    for t in range(1, 381):
        flying = 235 <= t <= 275
        # Keep height continuous; these samples focus on accepted support transitions.
        east = -9+t*4.55/240
        row = sample(t, [39, east, 0], [0, 4.55, 0],
                     {'wheel_count': 0 if flying else 4, 'hull_count': 0, 'airborne': flying})
        row['center_surface'] = {'feature_id': 'tabletop' if -5.225 < east < -1.975 else 'dirt_loop'}
        f[-1].append(row)
    end = f[-1][-1]['position']
    for t in range(381, 501):
        f[-1].append(sample(t, end, [0, 0, 0], {'wheel_count': 4, 'hull_count': 0, 'airborne': False}))
    return f


def car_circuit():
    f = base('bisonte-fast-circuit')
    half, radius = 12., 6.
    length = 4 * half + math.tau * radius
    def position(progress):
        progress %= length
        if progress < 2 * half:
            return [45-radius, -half+progress, 0]
        if progress < 2 * half + math.pi * radius:
            angle = (progress - 2 * half) / radius
            return [45-radius*math.cos(angle), half+radius*math.sin(angle), 0]
        if progress < 4 * half + math.pi * radius:
            return [45+radius, half-(progress-2*half-math.pi*radius), 0]
        angle = (progress-4*half-math.pi*radius)/radius
        return [45+radius*math.cos(angle), -half-radius*math.sin(angle), 0]
    steps = math.ceil((length + 3.1) * 240 / 4.55)
    previous = position(3.)
    for tick in range(1, steps + 1):
        p = position(3 + 4.55*tick/240)
        v = [(p[i]-previous[i])*240 for i in range(3)]
        f[-1].append(sample(tick, p, v, {'wheel_count': 4, 'hull_count': 0, 'airborne': False}))
        previous = p
    for tick in range(steps + 1, steps + 121):
        f[-1].append(sample(tick, previous, [0, 0, 0], {'wheel_count': 4, 'hull_count': 0, 'airborne': False}))
    return f


def evaluate_fixture(path, fixture):
    m, runtime, begin, phase, records = copy.deepcopy(fixture)
    samples = [r for r in records if r['type'] == 'sample']
    phase['end_tick'] = samples[-1]['tick']
    header = {'type': 'header', 'format': evidence.FORMAT, 'course': m['course'], 'aircraft': m['aircraft'], 'tick_hz': 240}
    end = {'type': 'end', 'cycle': 0, 'phase_index': 1, 'tick': phase['end_tick'], 'status': 'complete'}
    trailer = {'type': 'trailer', 'complete': True, 'sample_count': len(samples),
               'event_count': len(records)-len(samples), 'phase_count': 1}
    path.mkdir(exist_ok=True)
    with (path/'course-evidence.jsonl').open('w') as out:
        for row in [header, begin, *records, end, trailer]: out.write(json.dumps(row)+'\n')
    runtime['identity']['course_evidence'] = {
        'format': evidence.FORMAT, 'file': 'course-evidence.jsonl', 'complete': True,
        'sample_count': len(samples), 'event_count': len(records)-len(samples), 'phase_count': 1,
        'sha256': hashlib.sha256((path/'course-evidence.jsonl').read_bytes()).hexdigest()}
    return evidence.evaluate(path, m, runtime, [phase])


class CourseEvidenceTests(unittest.TestCase):
    def test_valid_physical_course_controls(self):
        with tempfile.TemporaryDirectory() as work:
            for name, factory in [('runway', runway), ('drone', drone), ('car', car)]:
                with self.subTest(kind=name):
                    got = evaluate_fixture(Path(work)/name, factory())
                    self.assertEqual(got['issues'], [])
                    self.assertEqual(len(got['summaries']), 1)

    def test_runway_rejects_incomplete_or_unsupported_evidence(self):
        for change in ('wheel_missing', 'wheel_outside', 'climb_missing', 'tick_gap', 'moving_start', 'start_teleport'):
            with self.subTest(change=change), tempfile.TemporaryDirectory() as work:
                f = runway(); rows = f[-1]
                if change == 'wheel_missing': rows[20]['contact_rows'] = []
                elif change == 'wheel_outside': rows[20]['contact_rows'][0]['position'][0] = 25
                elif change == 'climb_missing':
                    for r in rows[120:]: r['agl_m'] = 1.
                elif change == 'tick_gap': rows.pop(50)
                elif change == 'moving_start': f[2]['initial_state']['velocity_ned'] = [0, .051, 0]
                else: f[2]['initial_state']['position'] = [15, -40, 0]
                self.assertTrue(evaluate_fixture(Path(work), f)['issues'])

    def test_runway_short_roll_rebound_is_recorded_but_post_liftoff_contact_fails(self):
        with tempfile.TemporaryDirectory() as work:
            path = Path(work); f = runway(); rows = f[-1]
            extra = []
            for tick in range(121, 127):
                in_air = tick <= 123
                p = [15, -17.6 + (tick-120)*.003, -.02 if in_air else 0]
                support = {'wheel_count': 0 if in_air else 1, 'airborne': in_air}
                contacts = [] if in_air else [{'grounded': True, 'position': p, 'normal_n': 10,
                                               'longitudinal_force_n': 1, 'lateral_force_n': 0,
                                               'slip_speed_mps': .1, 'mu': .8, 'rolling': .03}]
                extra.append(sample(tick, p, [0, 1., 0], support, contacts))
            for row in rows[120:]:
                row['tick'] += 6
                row['time_s'] = row['tick']/240
            rows[120:120] = extra
            result = evaluate_fixture(path, f)
            self.assertEqual(result['issues'], [])
            rebound = result['summaries'][0]['roll_rebounds']
            self.assertEqual(len(rebound), 1)
            self.assertEqual((rebound[0]['ticks'], rebound[0]['start_tick'], rebound[0]['end_tick']), (3, 121, 124))
            self.assertAlmostEqual(rebound[0]['peak_body_agl_m'], .02)

            f = runway(); row = f[-1][249]
            row['support'] = {'wheel_count': 1, 'airborne': False}
            row['contact_rows'] = [{'grounded': True, 'position': row['position'], 'normal_n': 1.}]
            self.assertIn('confirmed liftoff', ' '.join(evaluate_fixture(path, f)['issues']))

    def test_car_rejects_discontinuous_or_unsettled_jumps(self):
        for change in ('split_jump', 'hull', 'no_settle', 'no_pace', 'paused', 'existing_damage', 'numeric_damage', 'wall_contact'):
            with self.subTest(change=change), tempfile.TemporaryDirectory() as work:
                f = car(); rows = f[-1]
                if change == 'split_jump':
                    for i in (242, 250, 258, 266): rows[i]['support'] = {'wheel_count': 4, 'hull_count': 0, 'airborne': False}
                elif change == 'hull': rows[245]['support']['hull_count'] = 1
                elif change == 'no_settle':
                    for r in rows[380:]: r['velocity_ned'][1] = 1.
                elif change == 'no_pace':
                    for r in rows: r['velocity_ned'][1] = 1.
                elif change == 'paused': rows[50]['paused'] = True
                elif change == 'existing_damage': rows[50]['damage_stage'] = 'damaged'
                elif change == 'numeric_damage': rows[50]['damage']['suspension_damage'] = .007
                else: rows[50]['wall_contact_count'] = 1
                self.assertTrue(evaluate_fixture(Path(work), f)['issues'])

    def test_car_speed_claim_needs_observed_movement(self):
        with tempfile.TemporaryDirectory() as work:
            f = car(); rows = f[-1]
            for row in rows[:380]: row['velocity_ned'][1] = 1.0
            for row in rows[380:]: row['velocity_ned'][1] = 4.55
            end = rows[-1]['position']
            for tick in range(501, 621):
                rows.append(sample(tick, end, [0, 0, 0],
                                   {'wheel_count': 4, 'hull_count': 0, 'airborne': False}))
            self.assertIn('pace', ' '.join(evaluate_fixture(Path(work), f)['issues']))

    def test_circuit_requires_all_directed_gates_and_no_wrong_way_crossing(self):
        with tempfile.TemporaryDirectory() as work:
            path = Path(work); f = car_circuit(); rows = f[-1]
            result = evaluate_fixture(path, f)
            self.assertEqual(result['issues'], [])
            self.assertEqual([g['id'] for g in result['summaries'][0]['gates']],
                             ['start', 'south_mid', 'east_turn', 'north_mid', 'west_turn', 'finish'])
            crossing = next(i for i in range(1, len(rows))
                            if rows[i-1]['position'][1] < -6 <= rows[i]['position'][1])
            back = copy.deepcopy(rows[crossing]); back['position'][1] = -6.005; back['velocity_ned'][1] = -4.55
            forward = copy.deepcopy(rows[crossing]); forward['position'][1] = -5.985; forward['velocity_ned'][1] = 4.55
            rows[crossing+1:crossing+1] = [back, forward]
            for index, row in enumerate(rows, 1): row.update(tick=index, time_s=index/240)
            self.assertIn('gate', ' '.join(evaluate_fixture(path, f)['issues']))

    def test_circuit_reports_all_unsupported_episodes_independent_of_target_jump(self):
        with tempfile.TemporaryDirectory() as work:
            f = car_circuit(); rows = f[-1]
            for index, agl in ((100, .1), (101, .3), (102, .2), (104, .4), (105, .5)):
                rows[index]['support'] = {'wheel_count': 0, 'hull_count': 0, 'airborne': True}
                rows[index]['agl_m'] = agl
            # Hull support splits episodes even though no wheels touch the ground.
            rows[103]['support'] = {'wheel_count': 0, 'hull_count': 1, 'airborne': False}
            result = evaluate_fixture(Path(work), f)
            self.assertEqual(result['issues'], [])
            summary = result['summaries'][0]
            self.assertEqual(summary['max_contiguous_airborne_ticks'], 3)
            self.assertEqual(summary['airborne_episode_count'], 2)
            self.assertFalse(summary['airborne_episodes_truncated'])
            self.assertEqual(summary['airborne_episodes'], [
                {'start_tick': 101, 'end_tick': 103, 'ticks': 3, 'peak_body_agl_m': .3},
                {'start_tick': 105, 'end_tick': 106, 'ticks': 2, 'peak_body_agl_m': .5}])
            self.assertEqual(summary['target_max_contiguous_airborne_ticks'], 0)
            self.assertFalse(summary['target_jump_landed'])

            target = evaluate_fixture(Path(work), car())
            self.assertEqual(target['issues'], [])
            self.assertEqual(target['summaries'][0]['target_max_contiguous_airborne_ticks'], 41)
            self.assertTrue(target['summaries'][0]['target_jump_landed'])

    def test_airborne_episode_detail_is_bounded_without_changing_acceptance(self):
        with tempfile.TemporaryDirectory() as work:
            f = car_circuit(); rows = f[-1]
            for index in range(100, 100 + 2 * (evidence.MAX_AIRBORNE_EPISODES + 2), 2):
                rows[index]['support'] = {'wheel_count': 0, 'hull_count': 0, 'airborne': True}
            result = evaluate_fixture(Path(work), f)
            self.assertEqual(result['issues'], [])
            summary = result['summaries'][0]
            self.assertEqual(summary['airborne_episode_count'], evidence.MAX_AIRBORNE_EPISODES + 2)
            self.assertEqual(len(summary['airborne_episodes']), evidence.MAX_AIRBORNE_EPISODES)
            self.assertTrue(summary['airborne_episodes_truncated'])
            self.assertEqual(summary['max_contiguous_airborne_ticks'], 1)

    def test_car_gate_out_of_order_is_refused(self):
        f = car_circuit()
        phase = {**f[3], 'end_tick': len(f[-1])}
        cursor = evidence._Phase(f[2], f[0], f[1], phase)
        # Cross the east-turn gate while the start gate is still expected.
        with self.assertRaisesRegex(ValueError, 'out of order'):
            cursor._car_gate_crossings([44.99, 18., 0.], [45.01, 18., 0.], 1)

    def test_fast_course_does_not_satisfy_slow_pace_window(self):
        with tempfile.TemporaryDirectory() as work:
            f = car()
            f[0]['course'] = copy.deepcopy(catalog.newcases()['bisonte-slow-tabletop']['course'])
            result = evaluate_fixture(Path(work), f)
            self.assertIn('pace', ' '.join(result['issues']))

    def test_drone_rejects_wrong_gate_and_stationary_or_misaligned_path(self):
        for change in ('gate', 'stationary', 'aperture', 'lap', 'identity', 'impact', 'clock'):
            with self.subTest(change=change), tempfile.TemporaryDirectory() as work:
                f = drone(); rows = f[-1]
                gates = [r for r in rows if r['type'] == 'event' and r['event']['type'] == 'race_gate']
                if change == 'gate': gates[1]['event']['gate_id'] = 'g2'
                elif change == 'stationary':
                    for r in rows:
                        if r['type'] == 'sample': r['position'][1] = -.03
                elif change == 'aperture': f[2]['identity']['gates'][0]['c'][0] = 2.
                elif change == 'lap': rows.remove(next(r for r in rows if r.get('event', {}).get('type') == 'race_lap'))
                elif change == 'identity': f[1]['identity']['physics']['race']['course'] = 'b'*64
                elif change == 'impact': gates[0]['event']['type'] = 'impact'
                else: gates[0]['event']['time_s'] += .001
                self.assertTrue(evaluate_fixture(Path(work), f)['issues'])

    def test_drone_event_after_same_tick_sample_is_supported(self):
        with tempfile.TemporaryDirectory() as work:
            f = drone(); rows = f[-1]
            position = next(i for i, row in enumerate(rows)
                            if row.get('event', {}).get('type') == 'race_gate')
            event = rows.pop(position)
            self.assertEqual(rows[position]['tick'], event['tick'])
            rows.insert(position + 1, event)
            self.assertEqual(evaluate_fixture(Path(work), f)['issues'], [])

    def test_three_laps_and_finish_reconcile_exact_clock(self):
        with tempfile.TemporaryDirectory() as work:
            path = Path(work); f = drone_race()
            result = evaluate_fixture(path, f)
            self.assertEqual(result['issues'], [])
            self.assertEqual(result['summaries'][0]['valid_laps'], 3)
            self.assertTrue(result['summaries'][0]['race_finished'])
            finish = next(r for r in f[-1] if r.get('event', {}).get('type') == 'race_finish')
            finish['event']['total_s'] += 1.
            self.assertTrue(evaluate_fixture(path, f)['issues'])

    def test_repeated_cycles_require_distinct_ordered_complete_phases(self):
        with tempfile.TemporaryDirectory() as work:
            root = Path(work)
            m, runtime, begin, phase, records = drone()
            m['cycles'] = 2
            phase0 = {**phase, 'end_tick': 728}
            phase1 = {**phase0, 'cycle': 1, 'index': 2, 'id': '1-2-drone_course'}
            begin1 = {**copy.deepcopy(begin), 'cycle': 1, 'phase_index': 2, 'phase_id': phase1['id']}
            rows1 = copy.deepcopy(records)
            for row in rows1: row.update(cycle=1, phase_index=2)
            header = {'type': 'header', 'format': evidence.FORMAT, 'course': m['course'],
                      'aircraft': m['aircraft'], 'tick_hz': 240}
            end0 = {'type': 'end', 'cycle': 0, 'phase_index': 1, 'tick': 728, 'status': 'complete'}
            end1 = {'type': 'end', 'cycle': 1, 'phase_index': 2, 'tick': 728, 'status': 'complete'}
            trailer = {'type': 'trailer', 'complete': True, 'sample_count': 1456,
                       'event_count': 12, 'phase_count': 2}
            target = root/'course-evidence.jsonl'
            stream = [header, begin, *records, end0, begin1, *rows1, end1, trailer]
            target.write_text(''.join(json.dumps(row)+'\n' for row in stream))
            runtime['identity']['course_evidence'] = {'format': evidence.FORMAT, 'file': target.name,
                'complete': True, 'sample_count': 1456, 'event_count': 12, 'phase_count': 2,
                'sha256': hashlib.sha256(target.read_bytes()).hexdigest()}
            self.assertEqual(evidence.evidence_problems(root, m, runtime, [phase0, phase1]), [])
            self.assertTrue(evidence.evidence_problems(root, m, runtime, [phase1, phase0]))
            self.assertTrue(evidence.evidence_problems(root, m, runtime, [phase0]))
            duplicate = {**phase1, 'index': 1, 'id': '1-1-drone_course'}
            self.assertTrue(evidence.evidence_problems(root, m, runtime, [phase0, duplicate]))

    def test_truncated_or_duplicate_evidence_fails(self):
        with tempfile.TemporaryDirectory() as work:
            path = Path(work); f = drone()
            self.assertEqual(evaluate_fixture(path, f)['issues'], [])
            target = path/'course-evidence.jsonl'
            target.write_text('\n'.join(target.read_text().splitlines()[:-1])+'\n')
            self.assertTrue(evidence.evidence_problems(path, f[0], f[1], [{**f[3], 'end_tick': 728}]))
            f[-1].insert(3, copy.deepcopy(next(r for r in f[-1] if r['type'] == 'sample')))
            self.assertTrue(evaluate_fixture(path, f)['issues'])

    def test_course_receipt_binds_exact_stream_and_prepared_geometry(self):
        with tempfile.TemporaryDirectory() as work:
            path = Path(work); f = drone()
            self.assertEqual(evaluate_fixture(path, f)['issues'], [])
            target = path/'course-evidence.jsonl'
            original = target.read_bytes()
            runtime = copy.deepcopy(f[1])
            runtime['identity']['course_evidence'] = {
                'format': evidence.FORMAT, 'file': target.name, 'complete': True,
                'sample_count': 728, 'event_count': 6, 'phase_count': 1,
                'sha256': hashlib.sha256(original).hexdigest()}
            phase = {**f[3], 'end_tick': 728}
            self.assertEqual(evidence.evidence_problems(path, f[0], runtime, [phase]), [])
            records = original.decode().splitlines()
            header = json.loads(records[0]); header['extra_observation'] = 'changed'
            records[0] = json.dumps(header)
            target.write_text('\n'.join(records) + '\n')
            self.assertTrue(evidence.evidence_problems(path, f[0], runtime, [phase]))
            target.write_bytes(original)
            runtime['identity']['course']['gates'][0]['c'][0] = 4.0
            self.assertTrue(evidence.evidence_problems(path, f[0], runtime, [phase]))

    def test_legacy_requires_no_course_evidence(self):
        self.assertEqual(evidence.evaluate(Path('/unused'), {}, {}, []), {'issues': [], 'summaries': []})


if __name__ == '__main__': unittest.main()
