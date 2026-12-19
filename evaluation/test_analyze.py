"""Checks for analyze.py: python -m unittest discover evaluation"""

import json
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import analyze  # noqa: E402

HERE = Path(__file__).parent


class Numbers(unittest.TestCase):
    def test_mcnemar_exact(self):
        # 8 discordant pairs split 1/7: p = 2 * (1 + 8) / 256.
        a = [True] * 1 + [False] * 7 + [True] * 10
        b = [False] * 1 + [True] * 7 + [True] * 10
        self.assertEqual(analyze.mcnemar(a, b)[:2], (1, 7))
        self.assertAlmostEqual(analyze.mcnemar(a, b)[2], 18 / 256)
        self.assertEqual(analyze.mcnemar([True], [True])[2], 1.0)

    def test_rounds_like_the_dart_scorer(self):
        self.assertEqual(analyze.pct_s(63, 120), '53%')
        self.assertEqual(analyze.pct_s(1, 8), '13%')
        self.assertEqual(analyze.pct_s(0, 0), '–')

    def test_sus(self):
        best = {f'sus{i}': '5' if i % 2 else '1' for i in range(1, 11)}
        self.assertEqual(analyze.sus(best), 100)
        self.assertEqual(analyze.sus({f'sus{i}': '3' for i in range(1, 11)}), 50)

    def test_totals_skip_what_cannot_be_summed(self):
        rows = [['P01', 2, 1.5, True], ['P02', 3, None, False]]
        self.assertEqual(analyze.total_row(rows), ['Total', 5, 1.5, None])


class OnTheDryRun(unittest.TestCase):
    def run_on(self, folder):
        out = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, out)
        r = subprocess.run([sys.executable, str(HERE / 'analyze.py'), str(folder), '--out',
                            str(out)], capture_output=True, text=True, encoding='utf-8')
        return r, out

    def test_every_output_says_simulated(self):
        r, out = self.run_on(HERE / 'sim')
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn('SIMULATED DATA', (out / 'tables.md').read_text(encoding='utf-8'))
        self.assertIn('simulated data', (out / 'tables.tex').read_text(encoding='utf-8'))
        self.assertIn('Usability and trust', (out / 'tables.md').read_text(encoding='utf-8'))
        for fig in ['drive-times.svg', 'suggestions.svg']:
            self.assertIn('SIMULATED', (out / fig).read_text(encoding='utf-8'), fig)

    def test_refuses_real_and_simulated_together(self):
        mixed = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, mixed)
        for p in [*(HERE / 'sim').glob('*.json'), HERE / 'sim' / 'questionnaire.csv']:
            shutil.copy(p, mixed)
        real = json.loads((mixed / 'P01.json').read_text(encoding='utf-8'))
        del real['simulated']
        real['participant'] = 'P07'
        (mixed / 'P07.json').write_text(json.dumps(real), encoding='utf-8')
        r, _ = self.run_on(mixed)
        self.assertNotEqual(r.returncode, 0)
        self.assertIn('mixed', r.stderr)


if __name__ == '__main__':
    unittest.main()
