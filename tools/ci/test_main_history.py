import unittest

from main_history import latest_full


class HistoryTests(unittest.TestCase):
    def test_narrow_green_cannot_erase_an_unresolved_failure(self):
        runs = [dict(id=i, run_number=i, conclusion=status)
                for i, status in enumerate(["success", "failure", "success", "in_progress"])]
        names = ["CI required", "Godot visual captures", "Godot app (integration 0)",
                 "Release builds (Windows, Linux, macOS)", "NK-4 Windows package qualification"]

        def jobs(run):
            return [dict(name=n, conclusion="skipped" if run == 2 and n == names[1] else "success")
                    for n in names]

        self.assertEqual(latest_full(runs, jobs), (runs[0], runs[1]))
        self.assertEqual(latest_full(runs[1:], jobs), (None, runs[1]))
        self.assertEqual(latest_full(runs[:1], jobs), (runs[0], None))
