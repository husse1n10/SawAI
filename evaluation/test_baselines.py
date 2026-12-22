"""Checks for baselines.py: python -m unittest discover evaluation"""

import sys
import unittest
import xml.dom.minidom
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import baselines  # noqa: E402


def counts(acted, unwanted, kept=0, cards=0, cards_unwanted=0):
    return dict(acted=acted, unwanted=unwanted, kept=kept, cardsWanted=cards,
                cardsUnwanted=cards_unwanted)


def driver(kind, stops, fixed, need):
    return dict(kind=kind, driver=1, stops=stops, fixed=fixed, needFirst=need, need=need,
                settings={'speak from 50%': need})


DATA = dict(simulated=True, weeks=10, halfLifeDays=28, speakFrom=0.6, deferFrom=0.4, drivers=[
    driver('weekly', 10, counts(6, 2, 6), counts(4, 0, 3, 2, 1)),
    driver('quits', 0, counts(0, 4), counts(0, 1)),
])


class Measures(unittest.TestCase):
    def test_counts_by_hand(self):
        m = baselines.measures(DATA['drivers'], lambda d: d['need'])
        self.assertEqual((m['stops'], m['notified'], m['relevance']), (10, 5, '80%'))
        self.assertEqual((m['covered'], m['covered_or_card'], m['kept']), ('40%', '60%', '75%'))
        self.assertAlmostEqual(m['interruptions'], 0.5)
        # 4 notified x 1, 2 cards x (0.3 x 2 + 0.7 x 4), 4 with nothing x 4.
        self.assertAlmostEqual(m['steps'], (4 + 2 * 3.4 + 16) / 10)

    def test_map_only_is_all_search(self):
        m = baselines.measures(DATA['drivers'], lambda d: baselines.EMPTY)
        self.assertEqual((m['notified'], m['relevance'], m['covered']), (0, '–', '0%'))
        self.assertEqual((m['interruptions'], m['steps']), (0, 4))

    def test_no_wanted_stops_is_not_a_crash(self):
        m = baselines.measures(DATA['drivers'][1:], lambda d: d['fixed'])
        self.assertEqual((m['covered'], m['relevance'], m['steps']), ('–', '0%', 0))


class Output(unittest.TestCase):
    def test_everything_is_marked_simulated(self):
        for t in baselines.tables(DATA):
            self.assertIn('SIMULATED', t.md())
            self.assertIn('simulated journeys', t.tex())
        fig = baselines.figure(DATA)
        self.assertIn('SIMULATED JOURNEYS', fig)
        xml.dom.minidom.parseString(fig)


if __name__ == '__main__':
    unittest.main()
