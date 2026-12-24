#!/usr/bin/env python3
"""The study's analysis (M7). Standard library only.

Reads the study reports (one JSON per participant, as shared from the app)
and the question-set results, and writes tables (Markdown and LaTeX) and SVG
figures. With 5-10 drivers it is descriptive: counts and medians. The one
test is McNemar's exact test, for the two parsers on the same questions.

  python evaluation/analyze.py
      evaluation/reports -> evaluation/results
  python evaluation/analyze.py evaluation/sim --out evaluation/results-sim

Reports from the simulated dry run (tool/study_sim_test.dart) are marked
SIMULATED in every table and figure made from them, and can't be mixed with
real ones.
"""

import argparse
import csv
import json
import math
import random
import statistics
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
SOURCES = [
    ('history', 'Own past drives'),
    ('osrm', 'OSRM'),
    ('google', 'Google'),
    ('googleTraffic', 'Google, traffic'),
]
SERVICES = {'ask': 'Ask', 'list': 'Lists', 'osrm': 'OSRM', 'google': 'Google',
            'googleTraffic': 'Google, traffic', 'mapApp': 'Map app, on a tap'}
ASKED = {'local': 'on the phone', 'online': 'online', 'fallback': 'online, then the phone'}
LANGS = [('en', 'English'), ('ar', 'Arabic'), ('leb', 'Lebanese'), ('arabizi', 'Arabizi'),
         ('all', 'All')]
SIM_NOTE = ('SIMULATED DATA: made by tool/study_sim_test.dart to test this analysis. '
            'Not results.')

# Figures: the reference palette's first three slots (validated in all pairs
# on white) and its text inks.
SURFACE, INK, INK2, GRID, AXIS = '#ffffff', '#191919', '#666666', '#ececec', '#bdbdbd'
SERIES = ['#257de0', '#f47230', '#00b894']
FONT = "Helvetica, Arial, sans-serif"


# ---------------------------------------------------------------- input

def load_reports(folder):
    reports = []
    for p in sorted(Path(folder).glob('*.json')):
        j = json.loads(p.read_text(encoding='utf-8'))
        if j.get('schema') != 4:
            sys.exit(f'{p.name}: not a study report (schema {j.get("schema")})')
        reports.append(j)
    if not reports:
        sys.exit(f'No reports in {folder}')
    kinds = {bool(r.get('simulated')) for r in reports}
    if len(kinds) > 1:
        sys.exit('Real and simulated reports are mixed in one folder.')
    codes = [r['participant'] for r in reports]
    if len(set(codes)) != len(codes):
        sys.exit('A participant has more than one report.')
    return reports, kinds.pop()


def load_ask(folder):
    """The question-set results, by parser, if they've been run."""
    out = {}
    for parser, name in [('phone', 'results-offline.json'), ('llm', 'results-llm.json')]:
        p = Path(folder) / name
        if p.exists():
            out[parser] = json.loads(p.read_text(encoding='utf-8'))['rows']
    return out


def load_questionnaire(folder, codes):
    """questionnaire.csv beside the reports (docs/study/questionnaire.md), if any."""
    p = Path(folder) / 'questionnaire.csv'
    if not p.exists():
        return []
    with open(p, newline='', encoding='utf-8') as f:
        rows = list(csv.DictReader(f))
    for r in rows:
        if r['participant'] not in codes:
            sys.exit(f"questionnaire.csv: {r['participant']} has no report")
        for k in [f'sus{i}' for i in range(1, 11)] + [f't{i}' for i in range(1, 10)]:
            if r.get(k) not in {'1', '2', '3', '4', '5'}:
                sys.exit(f"questionnaire.csv: {r['participant']} {k} must be 1 to 5")
    return rows


# ---------------------------------------------------------------- numbers

def sus(row):
    """System Usability Scale, 0-100 (Brooke, 1996)."""
    odd = sum(int(row[f'sus{i}']) - 1 for i in (1, 3, 5, 7, 9))
    even = sum(5 - int(row[f'sus{i}']) for i in (2, 4, 6, 8, 10))
    return (odd + even) * 2.5


def median(xs):
    return statistics.median(xs) if xs else None


def percentile(xs, p):
    """Nearest rank: a value that was really measured."""
    xs = sorted(xs)
    return xs[max(0, math.ceil(p / 100 * len(xs)) - 1)] if xs else None


def per_hour(percent, hours):
    """Battery drain, once there is an hour to judge it by."""
    return round(percent / hours, 1) if hours >= 1 else None


def pct(n, d):
    return None if d == 0 else 100 * n / d


def pct_s(n, d):
    """'58%', rounding halves up as the Dart scorer does."""
    return '–' if d == 0 else f'{math.floor(100 * n / d + 0.5)}%'


def mcnemar(a, b):
    """Exact two-sided McNemar on paired right/wrong lists."""
    only_a = sum(1 for x, y in zip(a, b) if x and not y)
    only_b = sum(1 for x, y in zip(a, b) if y and not x)
    n = only_a + only_b
    if n == 0:
        return only_a, only_b, 1.0
    k = min(only_a, only_b)
    p = 2 * sum(math.comb(n, i) for i in range(k + 1)) / 2 ** n
    return only_a, only_b, min(1.0, p)


# ---------------------------------------------------------------- tables

def fmt(v):
    if v is None:
        return '–'
    if isinstance(v, bool):
        return 'yes' if v else 'no'
    if isinstance(v, float):
        return f'{v:.1f}'
    return str(v)


def tex_escape(s):
    for a, b in [('\\', r'\textbackslash{}'), ('&', r'\&'), ('%', r'\%'), ('$', r'\$'),
                 ('#', r'\#'), ('_', r'\_'), ('{', r'\{'), ('}', r'\}'), ('~', r'\~{}'),
                 ('^', r'\^{}'), ('|', r'\textbar{}'), ('−', '$-$')]:
        s = s.replace(a, b)
    return s


def sim_mark(simulated):
    """How simulated output is labelled: a text of its own, or the dry run's."""
    return simulated if isinstance(simulated, str) else 'simulated data, not results'


class Table:
    def __init__(self, title, label, head, rows, total=None, note=None, simulated=False):
        self.title, self.label, self.head, self.rows = title, label, head, rows
        self.total, self.note, self.simulated = total, note, simulated

    def _rows(self):
        return self.rows + ([self.total] if self.total else [])

    def md(self):
        t = self.title + (' (SIMULATED)' if self.simulated else '')
        out = [f'### {t}', '',
               '| ' + ' | '.join(self.head) + ' |',
               '|' + '|'.join(':--' if i == 0 else '--:' for i in range(len(self.head))) + '|']
        for r in self.rows:
            out.append('| ' + ' | '.join(fmt(c) for c in r) + ' |')
        if self.total:
            out.append('| ' + ' | '.join(f'**{fmt(c)}**' for c in self.total) + ' |')
        if self.note:
            out += ['', self.note]
        return '\n'.join(out)

    def tex(self):
        cap = tex_escape(self.title) + (f' ({sim_mark(self.simulated)})' if self.simulated else '')
        lines = [r'\begin{table}[htbp]', r'\centering', r'\small',
                 rf'\caption{{{cap}}}', rf'\label{{tab:{self.label}}}',
                 r'\begin{tabular}{l' + 'r' * (len(self.head) - 1) + '}', r'\toprule',
                 ' & '.join(tex_escape(h) for h in self.head) + r' \\', r'\midrule']
        for r in self.rows:
            lines.append(' & '.join(tex_escape(fmt(c)) for c in r) + r' \\')
        if self.total:
            lines.append(r'\midrule')
            lines.append(' & '.join(tex_escape(fmt(c)) for c in self.total) + r' \\')
        lines += [r'\bottomrule', r'\end{tabular}']
        if self.note:
            lines += [r'\par\smallskip', rf'{{\footnotesize {tex_escape(self.note)}}}']
        lines.append(r'\end{table}')
        return '\n'.join(lines)


def total_row(rows, label='Total', skip=()):
    """Sums every numeric column; columns in [skip] stay empty."""
    out = [label]
    for i in range(1, len(rows[0])):
        col = [r[i] for r in rows]
        if i in skip or not all(isinstance(c, (int, float)) and not isinstance(c, bool)
                                for c in col if c is not None):
            out.append(None)
        else:
            s = sum(c for c in col if c is not None)
            out.append(round(s, 1) if isinstance(s, float) else s)
    return out


def tables(reports, ask, simulated, answers=()):
    ts = []
    sim = dict(simulated=simulated)

    rows = [[r['participant'], *(r['recording'][k] for k in [
        'days', 'hours', 'sessions', 'endedUnexpectedly', 'restartedBySystem', 'gaps',
        'gapMinutes', 'lostAfterKillMinutes'])] for r in reports]
    ts.append(Table(
        'Recording', 'recording',
        ['Participant', 'Days', 'Hours', 'Sessions', 'Ended unexpectedly',
         'Restarted by Android', 'Gaps over 5 min', 'Gap time (min)', 'Lost after kill (min)'],
        rows, total_row(rows),
        note='Days: days with at least one stop recorded. A session ends unexpectedly when '
             'Android stops the app without it being turned off.', **sim))

    rows = []
    for r in reports:
        b = r['battery']
        if not b:
            continue
        rows.append([r['participant'], r['platform'], b['parkedHours'],
                     per_hour(b['parkedPercent'], b['parkedHours']), b['movingHours'],
                     per_hour(b['movingPercent'], b['movingHours']), b['pluggedInHours']])
    if rows:
        ts.append(Table(
            'Battery while recording (O5)', 'battery',
            ['Participant', 'Platform', 'Parked (h)', 'Drain parked (%/h)', 'Moving (h)',
             'Drain moving (%/h)', 'On a charger (h)'],
            rows, ['Median', None, *(median([r[i] for r in rows if r[i] is not None])
                                   for i in range(2, 7))],
            note='The whole phone while SawAI records, off the charger, not SawAI alone: Android '
                 "does not tell an app its own share. That share, from Android's battery "
                 'screen, is in the questionnaire table. Moving includes the first 4 minutes '
                 'of each stop, before it is confirmed. No rate for under an hour.', **sim))

    rows, right, wrong = [], 0, 0
    for r in reports:
        x = r['learning']
        right += x['routinesRight']
        wrong += x['routinesWrong']
        rows.append([r['participant'], x['places'], x['home'], x['campus'], x['routines'],
                     x['routinesRight'], x['routinesWrong'], x['routinesNotChecked']])
    tot = total_row(rows, skip={2, 3})
    tot[2] = f"{sum(1 for r in rows if r[2])}/{len(rows)}"
    tot[3] = f"{sum(1 for r in rows if r[3])}/{len(rows)}"
    ts.append(Table(
        'What SawAI learned (RQ1)', 'learning',
        ['Participant', 'Places', 'Home found', 'Campus/work found', 'Routines', 'Right',
         'Wrong', 'Not checked'],
        rows, tot,
        note=f'Routines the drivers judged right: {right} of {right + wrong} '
             f'({pct_s(right, right + wrong)}).', **sim))

    rows = []
    for key, name in SOURCES:
        per = [r['driveTimes'][key] for r in reports if key in r['driveTimes']]
        if not per:
            continue
        errors = [e for x in per for e in x['errorsMin']]
        meds = [x['medianAbsErrorMin'] for x in per]
        rows.append([name, len(per), len(errors), median([abs(e) for e in errors]),
                     median(errors), f'{min(meds):.1f} to {max(meds):.1f}'])
    ts.append(Table(
        'Drive-time estimates against real drives (RQ2)', 'drive-times',
        ['Source', 'Participants', 'Drives', 'Median absolute error (min)',
         'Median bias (min)', 'Range of participant medians (min)'],
        rows,
        note='Error = estimate − real drive time, pooled over all drives; negative means the '
             'estimate was too short. Own past drives: only drives finished before.', **sim))

    rows = []
    for r in reports:
        s = r['suggestions']
        rows.append([r['participant'], s['shown'], s['answers']['add'], s['answers']['straight'],
                     s['answers']['never'], s['answers']['none'], s['stopped'], s['keptPromise'],
                     s['useful']['yes'], s['useful']['no'], s['useful']['notAnswered'],
                     s['deferred']['count'], s['deferred']['stopped']])
    ts.append(Table(
        'Suggestions in the field (RQ3)', 'suggestions',
        ['Participant', 'Shown', 'Add stop', 'Straight home', 'Never', 'No answer', 'Stopped',
         'Kept promise', 'Useful', 'Not useful', 'Not rated', 'Deferred', 'Deferred, stopped'],
        rows, total_row(rows),
        note='Shown: with a notification. Deferred: only waited on Home, and not in the other '
             'columns. Kept promise: arrived by the time the suggestion promised.', **sim))

    reasons = sorted({k for r in reports for k in r['replay']['quiet']})
    rows = []
    for r in reports:
        x = r['replay']
        rows.append([r['participant'], x['days'], x['suggestions'], x['stopped'],
                     x['keptPromise'], x['typicalArrivalErrorMin'], x['deferred'],
                     x['deferredStopped'],
                     *(x['quiet'].get(k, 0) for k in reasons)])
    ts.append(Table(
        'Replay: what SawAI would have said on every recorded day (RQ3)', 'replay',
        ['Participant', 'Days', 'Suggestions', 'Stopped', 'Kept promise',
         'Arrival error (min)', 'Deferred', 'Deferred, stopped',
         *(f'Quiet: {k}' for k in reasons)],
        rows, total_row(rows, skip={5}),
        note='Each day is replayed with only what was known before it.', **sim))

    rows = []
    for r in reports:
        a = r['ask']
        rows.append([r['participant'], a['questions'], a['source']['local'],
                     a['source']['online'], a['source']['fallback'], a['notUnderstood'],
                     a['answered']['yes'], a['answered']['no'], a['answered']['notRated'],
                     a['questionsIncluded']])
    tot = total_row(rows, skip={9})
    tot[9] = f"{sum(1 for r in rows if r[9])}/{len(rows)}"
    ts.append(Table(
        'Ask SawAI in the field (RQ5)', 'ask-field',
        ['Participant', 'Questions', 'On the phone', 'Online', 'Fell back', 'Not understood',
         'Answered', 'Not answered', 'Not rated', 'Shared questions'],
        rows, tot,
        note='Fell back: the server did not answer, so the phone parsed the question.', **sim))

    rows = []
    for group, names in [('ask', ASKED), ('requests', SERVICES)]:
        for platform in sorted({r['platform'] for r in reports}):
            for key, name in names.items():
                ms = [t for r in reports if r['platform'] == platform
                      for t in r['responseMs'][group].get(key, [])]
                if ms:
                    what = 'Answer' if group == 'ask' else 'Request'
                    rows.append([f'{what}: {name}', platform, len(ms), round(median(ms)),
                                 percentile(ms, 90), max(ms)])
    if rows:
        ts.append(Table(
            'Response times (O5)', 'response-times',
            ['What', 'Platform', 'Times', 'Median (ms)', '90th percentile (ms)', 'Longest (ms)'],
            rows,
            note='Answer: from sending a question to Ask SawAI until its answer is ready, '
                 'including any request. Request: one call to a service, only if it worked; '
                 'failures are counted in the privacy table.', **sim))

    services = sorted({k for r in reports for k in r['privacy']['requests']})
    rows = []
    for r in reports:
        x, st = r['privacy'], r['settings']
        rows.append([r['participant'], *(x['requests'].get(k, 0) for k in services),
                     x['failed'], x['perDay'], st.get('onlineEstimates'), st.get('askOnline')])
    ts.append(Table(
        'What left the phone (RQ4)', 'privacy',
        ['Participant', *(SERVICES.get(k, k) for k in services), 'Failed', 'Per day', 'Online estimates', 'Ask online'],
        rows, total_row(rows, skip={len(services) + 2}),
        note='Requests by service, from the in-app privacy log. Each carried only what the '
             'log shows: rounded coordinates, a redacted question, or a list name.', **sim))

    if answers:
        scores = [sus(a) for a in answers]
        rows = [[a['participant'], s, *(int(a[f't{i}']) for i in range(1, 10)),
                 f"{a['battery_pct']}% / {a['battery_days']} d" if a.get('battery_pct') else None]
                for a, s in zip(answers, scores)]
        med = ['Median', median(scores), *(median([int(a[f't{i}']) for a in answers])
                                          for i in range(1, 10)), None]
        ts.append(Table(
            'Usability and trust', 'questionnaire',
            ['Participant', 'SUS', *(f'T{i}' for i in range(1, 10)), 'Battery'],
            rows, med,
            note=f'SUS 0-100 (Brooke, 1996); range {min(scores):.1f} to {max(scores):.1f}. '
                 'T1-T9: 1 strongly disagree to 5 strongly agree, items in '
                 'docs/study/questionnaire.md; T3 and T7 are worded the other way round.',
            **sim))

    if ask:
        head, cols = ['Language', 'Questions'], []
        for parser, name in [('phone', 'Phone'), ('llm', 'Language model')]:
            if parser in ask:
                head += [f'{name}: type', f'{name}: all slots']
                cols.append(ask[parser])
        rows = []
        for key, name in LANGS:
            sel = [[x for x in c if key == 'all' or x['lang'] == key] for c in cols]
            row = [name, len(sel[0])]
            for s in sel:
                for k in ['type', 'full']:
                    n = sum(1 for x in s if x[k])
                    row.append(f'{n} ({pct_s(n, len(s))})')
            rows.append(row)
        note = ('Held-out set of 120 questions, frozen before either parser was run on it '
                '(evaluation/ask/README.md). Type: the right question; all slots: also every '
                'labelled place, time, shop kind and weekday.')
        if len(cols) == 2:
            by_id = {x['id']: x for x in ask['llm']}
            pairs = [(x['type'], by_id[x['id']]['type']) for x in ask['phone'] if x['id'] in by_id]
            a, b, p = mcnemar([x for x, _ in pairs], [y for _, y in pairs])
            note += (f' McNemar (exact) on question type: phone only right {a}, language model '
                     f'only right {b}, p = {p:.3f}.')
        ts.append(Table('Parsing the question set (RQ5)', 'ask-test', head, rows, note=note))
    return ts


# ---------------------------------------------------------------- figures

def nice_ticks(lo, hi, target=7):
    span = hi - lo or 1
    step = min((s * 10 ** e for e in range(-1, 4) for s in (1, 2, 5)
                if span / (s * 10 ** e) <= target), default=span)
    first = math.floor(lo / step) * step
    ticks, t = [], first
    while t <= hi + 1e-9:
        ticks.append(round(t, 6))
        t += step
    if ticks[-1] < hi:
        ticks.append(round(ticks[-1] + step, 6))
    return ticks


def esc(s):
    return str(s).replace('&', '&amp;').replace('<', '&lt;').replace('>', '&gt;')


def text(x, y, s, size=12, fill=INK, anchor='start', weight='normal', halo=False):
    ring = (f' stroke="{SURFACE}" stroke-width="3" paint-order="stroke" '
            f'stroke-linejoin="round"') if halo else ''
    return (f'<text x="{x:.1f}" y="{y:.1f}" font-size="{size}" fill="{fill}" '
            f'text-anchor="{anchor}" font-weight="{weight}"{ring}>{esc(s)}</text>')


def minus(v, spec='.1f'):
    """A number with a real minus sign."""
    return format(v, spec).replace('-', '−')


def bar(x, y, w, h, fill, round_end=True):
    """A bar anchored on the left, with a 4px rounded far end."""
    if w <= 0:
        return ''
    r = min(4, w, h / 2) if round_end else 0
    return (f'<path d="M{x:.1f},{y:.1f} h{w - r:.1f} a{r},{r} 0 0 1 {r},{r} '
            f'v{h - 2 * r:.1f} a{r},{r} 0 0 1 -{r},{r} h-{w - r:.1f} z" fill="{fill}"/>')


def svg(width, height, title, subtitle, body, simulated):
    head = [
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" '
        f'viewBox="0 0 {width} {height}" font-family="{FONT}">',
        f'<title>{esc(title)}</title>',
        f'<rect width="{width}" height="{height}" fill="{SURFACE}"/>',
        text(16, 24, title, 15, INK, weight='bold'),
        text(16, 43, subtitle, 12, INK2),
    ]
    if simulated:
        head.append(text(width - 16, 24, sim_mark(simulated).upper(), 12, INK, 'end', 'bold'))
    return '\n'.join(head + body + ['</svg>']) + '\n'


def legend(items, x, y):
    out = []
    for color, label in items:
        out.append(f'<rect x="{x}" y="{y - 9}" width="10" height="10" rx="2" fill="{color}"/>')
        out.append(text(x + 15, y, label, 12, INK))
        x += 15 + 7 * len(label) + 18
    return out


def x_axis(ticks, sx, top, bottom, label, fmt_tick=lambda t: f'{t:g}'):
    out = []
    for t in ticks:
        x = sx(t)
        out.append(f'<line x1="{x:.1f}" x2="{x:.1f}" y1="{top}" y2="{bottom}" '
                   f'stroke="{GRID}" stroke-width="1"/>')
        out.append(text(x, bottom + 16, fmt_tick(t).replace('-', '−'), 11, INK2, 'middle'))
    out.append(text((sx(ticks[0]) + sx(ticks[-1])) / 2, bottom + 34, label, 12, INK2, 'middle'))
    return out


def fig_drive_times(reports, simulated):
    rows = []
    for key, name in SOURCES:
        errors = [e for r in reports if key in r['driveTimes']
                  for e in r['driveTimes'][key]['errorsMin']]
        if errors:
            rows.append((name, errors))
    if not rows:
        return None
    allv = [e for _, es in rows for e in es]
    ticks = nice_ticks(min(min(allv), 0), max(max(allv), 0))
    W, left, right, top, rowh = 760, 136, 36, 76, 58
    H = top + rowh * len(rows) + 52
    sx = lambda v: left + (v - ticks[0]) / (ticks[-1] - ticks[0]) * (W - left - right)
    bottom = top + rowh * len(rows)
    body = x_axis(ticks, sx, top, bottom, 'Estimate − real drive time (minutes)')
    body.append(f'<line x1="{sx(0):.1f}" x2="{sx(0):.1f}" y1="{top}" y2="{bottom}" '
                f'stroke="{AXIS}" stroke-width="1"/>')
    rnd = random.Random(0)
    for i, (name, errors) in enumerate(rows):
        cy = top + rowh * i + rowh / 2
        body.append(text(left - 12, cy + 4, name, 12, INK, 'end'))
        body.append(text(left - 12, cy + 19, f'{len(errors)} drives', 11, INK2, 'end'))
        for e in errors:
            y = cy + (rnd.random() - 0.5) * rowh * 0.5
            body.append(f'<circle cx="{sx(e):.1f}" cy="{y:.1f}" r="3" fill="{SERIES[0]}" '
                        f'fill-opacity="0.45"/>')
        m = statistics.median(errors)
        body.append(f'<line x1="{sx(m):.1f}" x2="{sx(m):.1f}" y1="{cy - rowh * 0.34:.1f}" '
                    f'y2="{cy + rowh * 0.34:.1f}" stroke="{INK}" stroke-width="2"/>')
        body.append(text(sx(m) + 5, cy - rowh * 0.34 + 9, f'median {minus(m, "+.1f")}', 11,
                         INK, halo=True))
    return svg(W, H, 'Drive-time estimates against real drives',
               'One dot per drive. Left of 0: the estimate was too short.', body, simulated)


def fig_suggestions(reports, simulated):
    rows = []
    for r in reports:
        s = r['suggestions']
        rows.append((r['participant'], s['keptPromise'], s['stopped'] - s['keptPromise'],
                     s['shown'] - s['stopped']))
    top_n = max((a + b + c for _, a, b, c in rows), default=0)
    ticks = nice_ticks(0, max(top_n, 1), 6)
    W, left, right, top, rowh, h = 760, 64, 48, 84, 30, 16
    H = top + rowh * len(rows) + 52
    sx = lambda v: left + v / ticks[-1] * (W - left - right)
    bottom = top + rowh * len(rows)
    body = legend([(SERIES[0], 'Stopped, home on time'), (SERIES[1], 'Stopped, later than promised'),
                   (SERIES[2], 'Did not stop')], 16, 66)
    body += x_axis(ticks, sx, top, bottom, 'Suggestions shown')
    for i, (code, kept, late, skipped) in enumerate(rows):
        y = top + rowh * i + (rowh - h) / 2
        body.append(text(left - 10, y + h - 4, code, 12, INK, 'end'))
        x, parts = sx(0), [(kept, SERIES[0]), (late, SERIES[1]), (skipped, SERIES[2])]
        last = max((k for k, (n, _) in enumerate(parts) if n), default=-1)
        for k, (n, color) in enumerate(parts):
            if not n:
                continue
            w = sx(n) - sx(0) - (0 if k == last else 2)  # a 2px gap between segments
            body.append(bar(x, y, w, h, color, round_end=k == last))
            x += w + (0 if k == last else 2)
        body.append(text(x + 6, y + h - 4, kept + late + skipped, 11, INK2))
    return svg(W, H, 'Suggestions in the field, by participant',
               'What happened after each suggestion SawAI showed.', body, simulated)


def fig_ask(ask):
    series = [(p, n, c) for (p, n), c in zip([('phone', 'Phone parser'), ('llm', 'Language model')],
                                             SERIES) if p in ask]
    if not series:
        return None
    W, left, right, top, h = 760, 96, 56, 84 if len(series) > 1 else 64, 14
    rowh = 16 + len(series) * (h + 2)
    H = top + rowh * len(LANGS) + 52
    sx = lambda v: left + v / 100 * (W - left - right)
    bottom = top + rowh * len(LANGS)
    body = legend([(c, n) for _, n, c in series], 16, 66) if len(series) > 1 else []
    body += x_axis([0, 20, 40, 60, 80, 100], sx, top, bottom,
                   'Questions given the right type (%)', lambda t: f'{t:g}%')
    for i, (key, name) in enumerate(LANGS):
        y0 = top + rowh * i + 8
        body.append(text(left - 10, y0 + len(series) * (h + 2) / 2 + 3, name, 12, INK, 'end'))
        for k, (parser, _, color) in enumerate(series):
            rows = [x for x in ask[parser] if key == 'all' or x['lang'] == key]
            n = sum(1 for x in rows if x['type'])
            v = pct(n, len(rows)) or 0
            y = y0 + k * (h + 2)
            body.append(bar(sx(0), y, sx(v) - sx(0), h, color))
            body.append(text(sx(v) + 6, y + h - 3, pct_s(n, len(rows)), 11, INK2))
    who = '' if len(series) > 1 else f'{series[0][1]}: '
    return svg(W, H, 'Parsing the question set',
               f'{who}120 held-out questions, frozen before either parser was run on them.',
               body, False)


# ---------------------------------------------------------------- main

def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument('reports', nargs='?', default=HERE / 'reports')
    ap.add_argument('--out', default=None)
    ap.add_argument('--ask', default=HERE / 'ask', help='folder with the question-set results')
    args = ap.parse_args()
    reports, simulated = load_reports(args.reports)
    ask = load_ask(args.ask)
    out = Path(args.out or HERE / ('results-sim' if simulated else 'results'))
    out.mkdir(parents=True, exist_ok=True)

    answers = load_questionnaire(args.reports, {r['participant'] for r in reports})
    ts = tables(reports, ask, simulated, answers)
    banner = f'> **{SIM_NOTE}**\n\n' if simulated else ''
    (out / 'tables.md').write_text(
        f'# Study tables\n\n{banner}{len(reports)} participants: '
        f"{', '.join(r['participant'] for r in reports)}.\n\n"
        + '\n\n'.join(t.md() for t in ts) + '\n', encoding='utf-8')
    tex_banner = f'% {SIM_NOTE}\n' if simulated else ''
    (out / 'tables.tex').write_text(
        f'% Made by evaluation/analyze.py. Needs \\usepackage{{booktabs}}.\n{tex_banner}\n'
        + '\n\n'.join(t.tex() for t in ts) + '\n', encoding='utf-8')

    for name, content in [('drive-times.svg', fig_drive_times(reports, simulated)),
                          ('suggestions.svg', fig_suggestions(reports, simulated)),
                          ('ask-accuracy.svg', fig_ask(ask))]:
        if content:
            (out / name).write_text(content, encoding='utf-8')

    # Shared field questions, for labelling by hand (the field set).
    shared = [(r['participant'], q) for r in reports for q in r['ask'].get('log', [])]
    if shared:
        with open(out / 'field-questions.csv', 'w', newline='', encoding='utf-8') as f:
            w = csv.writer(f)
            w.writerow(['participant', 'question', 'parsed_as', 'source', 'answered',
                        'right_type'])
            for code, q in shared:
                w.writerow([code, q['text'], q['type'], q['source'], q['answered'], ''])
    print(f"{'SIMULATED: ' if simulated else ''}{len(reports)} reports, "
          f"{len(ts)} tables -> {out}")


if __name__ == '__main__':
    main()
