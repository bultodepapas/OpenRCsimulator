"""Streaming GOD TEST callback-budget investigation. No host clock joins."""
from __future__ import annotations

from statistics import median
from frame_phases import DURATIONS

SPLITS = tuple(f"phase_{key}_usec" for key in DURATIONS)
MAX_ONSETS = 128


def _cadence(starts: list[int], total: int) -> dict | None:
    """Flag repeated *distinct* large hitch onsets, never infer an owning timer."""
    if len(starts) < 6:
        return None
    gaps = [b - a for a, b in zip(starts, starts[1:])]
    period = median(gaps)
    if period < 250_000:
        return None
    tolerance = min(200_000, period * .05)
    matched = sum(abs(gap - period) <= tolerance for gap in gaps)
    if matched * 5 < len(gaps) * 4:
        return None
    return {"median_gap_ms": period / 1000, "tolerance_ms": tolerance / 1000,
            "matching_gaps": matched, "observed_gaps": len(gaps), "onsets_total": total,
            "first_onsets_usec": starts[:8], "sample_clipped": total > len(starts)}


class _Phase:
    def __init__(self, fps: int):
        self.fps = fps
        self.frames = self.misses = self.debt = self.bursts = 0
        self.current = self.worst = None
        self.onsets = []
        self.large_count = 0
        self.was_large = False
        self.counts = [0, 0]
        self.sums = [[0] * len(SPLITS) for _ in range(2)]
        self.bad_splits = 0
        self.tick_frames = self.ticks = self.tick_physics_usec = 0

    def add(self, frame, wall, end, metrics, offset, boundary):
        self.frames += 1
        # A perfect 60 Hz clock alternates 16666 and 16667 us. Round the
        # threshold up to one clock tick, then measure true excess on misses.
        excess = wall * self.fps - 1_000_000
        slow = wall > (1_000_000 + self.fps - 1) // self.fps
        large = wall > max((2_000_000 + self.fps - 1) // self.fps, 33_333)
        if large and not self.was_large:
            self.large_count += 1
            if len(self.onsets) < MAX_ONSETS:
                self.onsets.append(end - wall)
        self.was_large = large
        if slow:
            self.misses += 1
            self.debt += excess
            if self.current is None:
                self.bursts += 1
                self.current = dict(first_frame=frame, start_usec=end-wall, peak_usec=0, excess=0)
            run = self.current
            run.update(last_frame=frame, end_usec=end, excess=run["excess"]+excess)
            if wall > run["peak_usec"]:
                run.update(peak_usec=wall, peak_frame=frame)
            if self.worst is None or run["excess"] > self.worst["excess"]:
                self.worst = run
        else:
            self.current = None

        # Transition intervals may include work from another phase. They count
        # toward the endpoint budget but never supply a within-phase contrast.
        if boundary or "phase_valid" not in metrics or metrics["phase_valid"][offset] == 0:
            return
        if metrics["phase_valid"][offset] != 1 or any(key not in metrics for key in SPLITS):
            self.bad_splits += 1
            return
        values = [metrics[key][offset] for key in SPLITS]
        if any(v < 0 or v != int(v) for v in values) or sum(values) != wall:
            self.bad_splits += 1
            return
        self.counts[slow] += 1
        if slow and "phase_ticks" in metrics:
            ticks = metrics["phase_ticks"][offset]
            if 0 <= ticks <= 2**31 and ticks == int(ticks) and (ticks or metrics["phase_physics_usec"][offset] == 0):
                self.tick_frames += 1
                self.ticks += int(ticks)
                self.tick_physics_usec += int(metrics["phase_physics_usec"][offset])
        for i, value in enumerate(values):
            self.sums[slow][i] += int(value)

    def result(self) -> dict:
        worst = None
        if self.worst:
            worst = self.worst.copy()
            worst["excess_ms"] = round(worst.pop("excess") / self.fps / 1000, 6)
        fast, slow = self.counts
        contrast = dict(within_budget=fast, over_budget=slow, invalid=self.bad_splits,
                        status="insufficient", leader=None)
        if self.bad_splits:
            contrast["status"] = "invalid_partition"
        elif slow >= 3:
            contrast["slow_mean_ms"] = {key: round(total / slow / 1000, 3)
                                        for key, total in zip(DURATIONS, self.sums[1])}
            if self.tick_frames == slow and self.ticks:
                contrast["slow_mean_ticks"] = round(self.ticks / slow, 3)
                contrast["physics_ms_per_tick"] = round(self.tick_physics_usec / self.ticks / 1000, 4)
        if not self.bad_splits and min(fast, slow) >= 3:
            deltas = {key: round((b / slow - a / fast) / 1000, 3)
                      for key, a, b in zip(DURATIONS, *self.sums)}
            leaders = [key for key, delta in deltas.items() if delta == max(deltas.values()) and delta > 0]
            contrast.update(delta_ms=deltas, status="unique" if len(leaders) == 1 else "ambiguous",
                            leader=leaders[0] if len(leaders) == 1 else None)
        return dict(frames=self.frames, over_budget=self.misses,
                    over_budget_pct=round(100 * self.misses / self.frames, 3),
                    excess_ms=round(self.debt / self.fps / 1000, 6),
                    bursts=self.bursts, worst_burst=worst, contrast=contrast,
                    cadence=_cadence(self.onsets, self.large_count))


class FrameDrops:
    """Pass add_chunk to analysis.report. Publish only after full stream validation."""

    def __init__(self, fps: int):
        if type(fps) is not int or not 1 <= fps <= 1000:
            raise ValueError("--fps must be an integer from 1 to 1000")
        self.fps = fps
        self.phases = {}
        self.previous = None

    def add_chunk(self, chunk: dict):
        metrics = chunk["metrics"]
        for offset, (wall, end, index) in enumerate(zip(chunk["wall_usec"], chunk["end_usec"], metrics["phase_index"])):
            index = int(index)
            if index not in self.phases:
                self.phases[index] = _Phase(self.fps)
            self.phases[index].add(chunk["start_frame"] + offset, wall, end, metrics, offset, index != self.previous)
            self.previous = index

    def ranked(self, result: dict, excluded: set) -> list[dict]:
        integrity = result["integrity"]
        if not integrity.get("valid") or integrity.get("simulation_pace_error"):
            return []
        phases = {row["index"]: row for row in result["phases"]}
        if len(phases) != len(result["phases"]) or not self.phases.keys() <= phases.keys():
            return []
        rows = []
        for index, phase in self.phases.items():
            row = phases[index]
            if not phase.misses or not row["requested"] or index in excluded:
                continue
            rows.append(dict(phase_id=row["id"], name=row["name"], cycle=row["cycle"],
                             p95_ms=row["frame_ms"]["p95"], p99_ms=row["frame_ms"]["p99"],
                             callback_fps=round(row["pacing"]["fps_mean"], 3), **phase.result()))
        return sorted(rows, key=lambda row: -row["excess_ms"])
