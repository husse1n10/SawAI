#!/usr/bin/env python3
"""O5: map-only, fixed rule and SawAI on the same simulated journeys.

Reads evaluation/baselines/journeys.json (made by tool/baselines_test.dart)
and writes tables.md, tables.tex and baselines.svg next to it. The design,
and what the measures mean, is in docs/baselines.md. Standard library only.

  python evaluation/baselines.py
"""

import argparse
import json
from pathlib import Path

from analyze import (INK, INK2, SERIES, Table, bar, legend, pct_s, svg, text,
                     x_axis)

HERE = Path(__file__).resolve().parent
MARK = 'simulated journeys'
NOTE = ('SIMULATED JOURNEYS: made by tool/baselines_test.dart. They show how the rules '
        'behave, not how real drivers do.')

# Steps to a stop with an arrival time (docs/baselines.md).
STEPS_NOTIFIED, STEPS_CARD, STEPS_NOTHING = 1, 2, 4
CARD_SEEN = 0.3

FIXED, SAWAI = SERIES[1], SERIES[0]
EMPTY = dict(acted=0, unwanted=0, kept=0, cardsWanted=0, cardsUnwanted=0)


def measures(drivers, counts):
    """The measures for one version. [counts] picks its counts from a driver."""
    total = {k: sum(counts(d)[k] for d in drivers) for k in EMPTY}
    stops = sum(d['stops'] for d in drivers)
    acted, cards = total['acted'], total['cardsWanted']
    card_steps = CARD_SEEN * STEPS_CARD + (1 - CARD_SEEN) * STEPS_NOTHING
    steps = (acted * STEPS_NOTIFIED + cards * card_steps
             + (stops - acted - cards) * STEPS_NOTHING)
    return {
        'stops': stops,
        'notified': acted + total['unwanted'],
        'acted': acted,
        'relevance': pct_s(acted, acted + total['unwanted']),
        'interruptions': total['unwanted'] / len(drivers),
        'covered': pct_s(acted, stops),
        'covered_or_card': pct_s(acted + cards, stops),
        'cards_unwanted': total['cardsUnwanted'] / len(drivers),
        'steps': steps / stops if stops else 0,
        'kept': pct_s(total['kept'], acted),
    }


def by_kind(drivers):
    kinds = {}
    for d in drivers:
        kinds.setdefault(d['kind'], []).append(d)
    return kinds


def tables(data):
    drivers = data['drivers']
    per = len(drivers) // len(by_kind(drivers))
    head = ['Version', 'Notifications', 'Relevance', 'Interruptions per driver',
            'Wanted stops notified', 'Notified or on a card', 'Steps per wanted stop',
            'Promise kept']

    def row(name, counts):
        m = measures(drivers, counts)
        return [name, m['notified'], m['relevance'], f"{m['interruptions']:.1f}", m['covered'],
                m['covered_or_card'], f"{m['steps']:.1f}", m['kept']]

    versions = Table(
        'Three versions on the same journeys', 'baselines', head,
        [row('Map-only', lambda d: EMPTY), row('Fixed rule', lambda d: d['fixed']),
         row('SawAI, first scoring', lambda d: d['needFirst']),
         row('SawAI', lambda d: d['need'])],
        note=(f"{len(drivers)} simulated drivers, {data['weeks']} weeks each, "
              f"{sum(d['stops'] for d in drivers)} wanted stops. Relevance: notifications acted "
              'on. Interruptions: notifications not acted on. Steps are counted from the '
              'screens, not timed.'),
        simulated=MARK)

    rows = []
    for kind, ds in by_kind(drivers).items():
        f, s = measures(ds, lambda d: d['fixed']), measures(ds, lambda d: d['need'])
        rows.append([kind, f['stops'], f"{f['interruptions']:.1f}", f"{s['interruptions']:.1f}",
                     f['relevance'], s['relevance'], f['covered'], s['covered'],
                     s['covered_or_card']])
    kinds = Table(
        'Fixed rule and SawAI by kind of driver', 'baselines-kinds',
        ['Driver', 'Wanted stops', 'Interruptions, fixed', 'SawAI', 'Relevance, fixed', 'SawAI',
         'Notified, fixed', 'SawAI', 'SawAI, or on a card'],
        rows, note=f'{per} drivers of each kind. Interruptions are per driver over '
                   f"{data['weeks']} weeks.", simulated=MARK)

    def setting(name, counts):
        m = measures(drivers, counts)
        return [name, m['relevance'], f"{m['interruptions']:.1f}", m['covered'],
                m['covered_or_card'], f"{m['steps']:.1f}"]

    used = f"as used ({data['halfLifeDays']} days, {data['speakFrom']:.0%})"
    settings = Table(
        'SawAI with other settings', 'baselines-settings',
        ['Setting', 'Relevance', 'Interruptions per driver', 'Wanted stops notified',
         'Notified or on a card', 'Steps per wanted stop'],
        [setting(used, lambda d: d['need'])]
        + [setting(n, lambda d, n=n: d['settings'][n]) for n in drivers[0]['settings']],
        note='One change at a time. For showing how much the settings matter, not for '
             'choosing them.', simulated=MARK)
    return [versions, kinds, settings]


def figure(data):
    """Two panels with the same rows: interruptions, and wanted stops notified."""
    kinds = by_kind(data['drivers'])
    top, row_h, h = 104, 40, 12
    bottom = top + row_h * len(kinds)
    left, panel, gap = 92, 270, 64

    def share(ds, version):
        stops = sum(d['stops'] for d in ds)
        return 100 * sum(d[version]['acted'] for d in ds) / stops if stops else 0

    def unwanted(ds, version):
        return sum(d[version]['unwanted'] for d in ds) / len(ds)

    most = max(unwanted(ds, v) for ds in kinds.values() for v in ('fixed', 'need'))
    step = 5 if most > 10 else 2
    unw_ticks = list(range(0, int(most // step + 1) * step + 1, step))
    x1, x2 = left, left + panel + gap
    s1 = lambda v: x1 + panel * v / unw_ticks[-1]
    s2 = lambda v: x2 + panel * v / 100
    out = legend([(FIXED, 'Fixed rule'), (SAWAI, 'SawAI')], 16, 68)
    out += [text(x1, top - 12, 'Interruptions per driver', 12, INK, weight='bold'),
            text(x2, top - 12, 'Wanted stops that got a notification', 12, INK, weight='bold')]
    out += x_axis(unw_ticks, s1, top, bottom, f"fewer is better, over {data['weeks']} weeks")
    out += x_axis([0, 25, 50, 75, 100], s2, top, bottom, 'more is better',
                  lambda t: f'{t:g}%')
    for i, (kind, ds) in enumerate(kinds.items()):
        y = top + i * row_h + (row_h - 2 * h - 2) / 2
        out.append(text(left - 10, y + h + 5, kind, 12, INK, 'end'))
        for j, (version, color) in enumerate((('fixed', FIXED), ('need', SAWAI))):
            yy = y + j * (h + 2)
            for scale, x0, v, label in (
                    (s1, x1, unwanted(ds, version), f'{unwanted(ds, version):.1f}'),
                    (s2, x2, share(ds, version), f'{share(ds, version):.0f}%')):
                out.append(bar(x0, yy, scale(v) - x0, h, color))
                out.append(text(scale(v) + 5, yy + h - 2, label, 11, INK2, halo=True))
    return svg(x2 + panel + 48, bottom + 52, 'Fewer interruptions, at the cost of some reminders',
               f"Fixed rule and SawAI on the same journeys, {len(data['drivers'])} simulated "
               'drivers', out, MARK)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('folder', nargs='?', type=Path, default=HERE / 'baselines')
    folder = ap.parse_args().folder
    data = json.loads((folder / 'journeys.json').read_text(encoding='utf-8'))
    if not data.get('simulated'):
        raise SystemExit('journeys.json must be marked simulated')
    ts = tables(data)
    (folder / 'tables.md').write_text(
        f'# Baselines (O5)\n\n> **{NOTE}**\n\n' + '\n\n'.join(t.md() for t in ts) + '\n',
        encoding='utf-8')
    (folder / 'tables.tex').write_text(
        f'% Made by evaluation/baselines.py. Needs \\usepackage{{booktabs}}.\n% {NOTE}\n\n'
        + '\n\n'.join(t.tex() for t in ts) + '\n', encoding='utf-8')
    (folder / 'baselines.svg').write_text(figure(data), encoding='utf-8')
    print(f"SIMULATED: {len(data['drivers'])} drivers, {len(ts)} tables -> {folder}")


if __name__ == '__main__':
    main()
