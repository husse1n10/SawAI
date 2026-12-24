"""Objective O4 on a real Android: puts made-up personal records in SawAI, uses
every function that could let one out, and searches the phone for them.

    flutter build apk --profile --target-platform android-x64 \\
        -t tool/privacy_seed.dart --dart-define=SAWAI_SERVER=http://10.0.2.2:8799
    python tool/privacy_check.py --canary build/app/outputs/flutter-apk/app-profile.apk \\
        --release build/app/outputs/flutter-apk/app-release.apk

Only on an emulator, or a phone without SawAI: the canary build deletes the
app's data. Python's standard library and the Android SDK are all it needs.
"""
import argparse
import http.server
import json
import math
import os
import re
import sqlite3
import struct
import subprocess
import sys
import tempfile
import threading
import time
import zipfile
from pathlib import Path

PKG = 'app.sawai.sawai'
PORT = 8799
ROOT = Path(__file__).resolve().parent.parent

# The same as test/support/canary.dart.
NAMES = ['Zephyrine', 'زفيرون']
POINTS = [(33.812345, 35.543215), (33.876543, 35.765432)]

# What a release may ask for, and why.
PERMISSIONS = {
    'android.permission.INTERNET': 'online functions, each off until turned on',
    'android.permission.ACCESS_FINE_LOCATION': 'recording drives',
    'android.permission.ACCESS_COARSE_LOCATION': 'comes with the above',
    'android.permission.FOREGROUND_SERVICE': 'recording with the app closed',
    'android.permission.FOREGROUND_SERVICE_LOCATION': 'the same, for location',
    'android.permission.POST_NOTIFICATIONS': 'the recording notice and suggestions',
    'android.permission.WAKE_LOCK': 'recording with the screen off',
    'android.permission.RECEIVE_BOOT_COMPLETED': 'saying that recording stopped',
    'android.permission.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS': 'recording all day',
    'android.permission.PACKAGE_USAGE_STATS': 'optional: noticing a map was opened',
}


def needles():
    """Every way a canary could be written down."""
    out = {}
    for n in NAMES:
        for enc in ('utf-8', 'utf-16-le', 'utf-16-be'):
            out[f'{n} ({enc})'] = n.encode(enc)
        out[f'{n} (JSON)'] = json.dumps(n)[1:-1].encode()
    for v in (x for p in POINTS for x in p):
        # Four decimals: about 10 m. As text, and as a number in a file.
        out[f'{v:.4f} (text)'] = str(math.floor(v * 1e4) / 1e4).encode()
        out[f'{v} (double)'] = struct.pack('>d', v)
        out[f'{v} (double, LE)'] = struct.pack('<d', v)
    return out


NEEDLES = needles()


def found_in(data: bytes):
    return sorted(k for k, n in NEEDLES.items() if n in data)


def near_in(text: str):
    """The places' rough positions too: a log has no business with those."""
    rough = {f'{x:.2f}' for p in POINTS for x in p}
    return sorted(r for r in rough if re.search(rf'(?<![\d:.]){re.escape(r)}\d*', text))


def entropy(data: bytes):
    n = len(data)
    return -sum(c / n * math.log2(c / n) for c in (data.count(bytes([b])) for b in range(256)) if c)


class Capture(http.server.BaseHTTPRequestHandler):
    """Stands in for every server, and keeps what arrives, byte for byte."""

    seen = []

    def _take(self):
        body = self.rfile.read(int(self.headers.get('content-length') or 0))
        Capture.seen.append({
            'line': self.requestline, 'headers': dict(self.headers), 'body': body.decode('utf-8', 'replace'),
        })
        self.send_response(500)
        self.send_header('content-length', '0')
        self.end_headers()

    do_GET = do_POST = do_PUT = do_HEAD = _take

    def log_message(self, *_):
        pass


class Phone:
    def __init__(self, adb, serial):
        self.cmd = [adb] + (['-s', serial] if serial else [])

    def run(self, *args, timeout=60, check=True):
        r = subprocess.run([*self.cmd, *args], capture_output=True, timeout=timeout)
        if check and r.returncode != 0:
            raise RuntimeError(f'adb {" ".join(args)}: {r.stderr.decode(errors="replace")}')
        return r.stdout

    def sh(self, line, **k):
        return self.run('shell', line, **k).decode('utf-8', 'replace')

    def log(self):
        return self.run('logcat', '-d', '-b', 'all', '-v', 'brief').decode('utf-8', 'replace')

    def wait_for(self, what, seconds):
        end = time.time() + seconds
        while time.time() < end:
            text = self.run('logcat', '-d', '-s', 'flutter:*', '-v', 'raw').decode('utf-8', 'replace')
            if what in text:
                return text
            time.sleep(1)
        raise TimeoutError(f'the app never got to "{what}"')

    def files(self):
        """Every file the app has, inside and outside its private folder."""
        out = {}
        for path in self.sh(f'run-as {PKG} find . -type f').split('\n'):
            path = path.strip()
            # The app's own code, not data.
            if path and '/code_cache/' not in path and not path.endswith('.so'):
                out[path] = self.run('exec-out', f'run-as {PKG} cat "{path}"')
        shared = f'/sdcard/Android/data/{PKG}'
        for path in self.sh(f'find {shared} -type f 2>/dev/null', check=False).split('\n'):
            if path.strip():
                out[path.strip()] = self.run('exec-out', f'cat "{path.strip()}"')
        return out

    def bytes_sent(self, uid):
        """What Android counted for the app's user id, since the phone started."""
        self.sh('dumpsys netstats --poll', check=False)
        text = self.sh('dumpsys netstats detail', check=False)
        total = 0
        # "… uid=10190 set=… tag=0x0", then a line for each period with tb=,
        # the bytes sent. Tagged traffic is listed again on its own: skipped.
        for part in re.split(r'\n\s*ident=', text.split('UID stats:')[-1])[1:]:
            if re.search(rf'uid={uid} set=\w+ tag=0x0\b', part.split('\n')[0]):
                total += sum(map(int, re.findall(r'\btb=(\d+)', part.split(' stats:')[0])))
        return total


results = []


def report(area, what, ok, detail):
    results.append((area, what, ok, detail))
    print(f'{"pass" if ok else "FAIL"}  {area}: {what}. {detail}', flush=True)


def the_scan_finds_them(tmp):
    """The scan is only worth something if it finds records that are there."""
    path = os.path.join(tmp, 'plain.db')
    db = sqlite3.connect(path)
    db.execute('CREATE TABLE fixes (lat REAL, lng REAL, name TEXT)')
    for (lat, lng), name in zip(POINTS, NAMES):
        db.execute('INSERT INTO fixes VALUES (?, ?, ?)', (lat, lng, name))
    db.commit()
    db.close()
    hits = found_in(Path(path).read_bytes())
    want = [f'{v} (double)' for p in POINTS for v in p] + [f'{n} (utf-8)' for n in NAMES]
    report('Scan', 'finds all six records in an unencrypted database', set(want) <= set(hits),
           f'{len(set(want) & set(hits))} of {len(want)}')


def check_storage(phone, when):
    files = phone.files()
    hits = {p: h for p, d in files.items() if (h := found_in(d))}
    report('Storage', f'no record readable in any file ({when})', not hits,
           f'{len(files)} files, {sum(map(len, files.values())) / 1e6:.1f} MB' + (f': {hits}' if hits else ''))
    return files


def check_app(phone):
    uid = re.search(r'uid:(\d+)', phone.sh(f'pm list packages -U {PKG}')).group(1)

    def go(step):
        phone.sh(f'run-as {PKG} touch files/go_{step}')

    log = phone.wait_for('privacy check: ready', 420)
    files = check_storage(phone, 'after three days of drives')
    db = next(d for p, d in files.items() if p.endswith('sawai_trips.db'))
    cipher = re.search(r'cipher_version: ([^}]+)', log)
    report('Storage', 'the database is encrypted', not db.startswith(b'SQLite format 3') and entropy(db) > 7.9,
           f'SQLCipher {cipher.group(1) if cipher else "?"}, no SQLite header, '
           f'{entropy(db):.2f} bits per byte of 8')
    secure = re.search(r'secure_delete: (\d)', log)
    report('Storage', 'deleted rows are overwritten', bool(secure) and secure.group(1) != '0',
           f'secure_delete = {secure.group(1) if secure else "?"}')

    before = phone.bytes_sent(uid)
    Capture.seen.clear()
    go('ready')
    log = phone.wait_for('privacy check: private', 150)
    time.sleep(2)
    after = phone.bytes_sent(uid)
    logged = [int(n) for n in re.findall(r'privacy check: logged (\d+)', log)]
    report('Network', 'private mode sends nothing, with every online function on and used',
           not Capture.seen and logged[-1] == 0 and before == after,
           f'{len(Capture.seen)} requests arrived; Android counted {after - before} bytes sent by the app')

    go('private')
    log = phone.wait_for('privacy check: online', 150)
    logged = [int(n) for n in re.findall(r'privacy check: logged (\d+)', log)]
    time.sleep(2)
    sent = phone.bytes_sent(uid) - after
    report('Scan', 'Android’s count goes up once requests are allowed', sent > 0, f'{sent} bytes')
    raw = '\n'.join(json.dumps(r, ensure_ascii=False) for r in Capture.seen)
    hits = found_in(raw.encode()) + re.findall(r'\d\.\d{4,}', '\n'.join(r['line'] + r['body'] for r in Capture.seen))
    report('Network', 'no request carries a place name or a position finer than 100 m',
           bool(Capture.seen) and not hits, f'{len(Capture.seen)} requests read' + (f': {hits}' if hits else ''))
    report('Network', 'the driver sees every request in Privacy', logged[-1] == len(Capture.seen),
           f'{logged[-1]} listed, {len(Capture.seen)} sent')

    go('online')
    phone.wait_for('privacy check: failures', 150)
    text = phone.log()
    lines = [x for x in text.split('\n') if found_in(x.encode()) or (PKG in x or 'flutter' in x) and near_in(x)]
    said = [x for x in text.split('\n') if 'SawAI ' in x]
    report('Logs', 'nothing personal in Android’s log after every kind of failure',
           len(said) >= 3 and not lines,
           f'{len(text.splitlines())} lines from all apps, {len(said)} of them SawAI’s errors' +
           (f': {lines[:5]}' if lines else ''))

    go('failures')
    phone.wait_for('privacy check: exported', 150)
    hits = [p for p, d in phone.files().items() if found_in(d)]
    report('Scan', 'finds the records in an export, which is plain text on purpose', bool(hits), ', '.join(hits))
    go('exported')
    phone.wait_for('privacy check: cleared', 90)
    check_storage(phone, 'after the export was cleared')
    go('cleared')
    phone.wait_for('privacy check: deleted', 90)
    check_storage(phone, 'after “Delete all trip data”')

    phone.sh('bmgr enable true', check=False)
    said = phone.sh(f'bmgr backupnow {PKG}', check=False)
    line = next((x.strip() for x in said.split('\n') if PKG in x), said.strip())
    report('Backups', 'Android refuses to back the app up', 'not allowed' in line.lower(), line)


def check_release(apk, aapt2):
    def dump(*args):
        return subprocess.run([aapt2, 'dump', *args], capture_output=True, timeout=60).stdout.decode('utf-8', 'replace')

    asked = set(re.findall(r"uses-permission: name='([^']+)'", dump('badging', apk)))
    extra = {p for p in asked - set(PERMISSIONS) if not p.startswith(PKG)}
    report('Release', 'asks for no permission it doesn’t need', not extra,
           f'{len(asked & set(PERMISSIONS))} permissions, each with a reason in this script' +
           (f'; not expected: {sorted(extra)}' if extra else ''))

    tree = dump('xmltree', '--file', 'AndroidManifest.xml', apk)
    flags = dict(re.findall(r':(allowBackup|debuggable|usesCleartextTraffic)\(0x[0-9a-f]+\)=(\w+)', tree))
    report('Release', 'no backups, no debugging, no unencrypted traffic allowed in the manifest',
           flags.get('allowBackup') == 'false' and flags.get('debuggable', 'false') == 'false'
           and flags.get('usesCleartextTraffic', 'false') == 'false', json.dumps(flags))
    report('Release', 'Android 12 and later is told to leave everything out as well',
           'dataExtractionRules' in tree, 'data_extraction_rules.xml')

    # Which parts other apps may start, and what protects them.
    open_parts = []
    for part in re.split(r'\n\s*E: (?=activity|service|receiver|provider)', tree)[1:]:
        own = re.split(r'\n\s*E: ', part)[0]
        if re.search(r':exported\(0x[0-9a-f]+\)=true', own):
            name = re.search(r':name\(0x[0-9a-f]+\)="([^"]+)"', own).group(1)
            guard = re.search(r':permission\(0x[0-9a-f]+\)="([^"]+)"', own)
            open_parts.append((name, guard.group(1) if guard else None))
    unguarded = [n for n, g in open_parts if g is None and not n.endswith('.MainActivity')]
    report('Release', 'other apps can only open its screen', not unguarded,
           '; '.join(f'{n.split(".")[-1]}' + (f' (needs {g.split(".")[-1]})' if g else '') for n, g in open_parts))

    with zipfile.ZipFile(apk) as z:
        whole = b''.join(z.read(n) for n in z.namelist())
    keys = set(re.findall(rb'AIza[0-9A-Za-z_\-]{35}|gsk_[0-9A-Za-z]{20,}', whole))
    report('Release', 'no key inside', not keys, f'{len(whole) / 1e6:.0f} MB searched')


def main():
    a = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    sdk = os.environ.get('ANDROID_HOME') or os.path.join(os.environ.get('LOCALAPPDATA', ''), 'Android', 'Sdk')
    a.add_argument('--canary', help='the build of tool/privacy_seed.dart')
    a.add_argument('--release', help='the build that goes on phones')
    a.add_argument('--serial')
    a.add_argument('--sdk', default=sdk)
    a.add_argument('--out', default=str(ROOT / 'evaluation' / 'privacy' / 'results.md'))
    o = a.parse_args()
    if not (o.canary or o.release):
        a.error('give --canary, --release or both')
    exe = '.exe' if os.name == 'nt' else ''
    phone = Phone(os.path.join(o.sdk, 'platform-tools', f'adb{exe}'), o.serial)

    with tempfile.TemporaryDirectory() as tmp:
        the_scan_finds_them(tmp)
    where = ''
    if o.canary:
        where = f'{phone.sh("getprop ro.product.model").strip()}, Android {phone.sh("getprop ro.build.version.release").strip()}'
        server = http.server.ThreadingHTTPServer(('127.0.0.1', PORT), Capture)
        threading.Thread(target=server.serve_forever, daemon=True).start()
        try:
            phone.run('install', '-r', '-g', o.canary, timeout=300)
            phone.sh(f'pm clear {PKG}')
            phone.run('logcat', '-b', 'all', '-c', check=False)
            phone.sh(f'am start -n {PKG}/.MainActivity')
            check_app(phone)
        finally:
            server.shutdown()
            # Made-up records must not be taken for real ones later.
            phone.sh(f'pm clear {PKG}', check=False)
    if o.release:
        tools = sorted(Path(o.sdk, 'build-tools').iterdir(), key=lambda p: [int(x) for x in re.findall(r'\d+', p.name)])
        check_release(o.release, str(tools[-1] / f'aapt2{exe}'))

    bad = [r for r in results if not r[2]]
    out = Path(o.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    rows = [f'| {area} | {what} | {"yes" if ok else "**no**"} | {detail} |' for area, what, ok, detail in results]
    out.write_text('\n'.join([
        '# Privacy checks (O4)', '',
        f'Made by `tool/privacy_check.py`{f" on {where}" if where else ""}, with made-up records.', '',
        '| Area | Check | Holds | Measured |', '|---|---|---|---|', *rows, '',
    ]), encoding='utf-8', newline='\n')
    print(f'\n{len(results) - len(bad)} of {len(results)} hold')
    return 1 if bad else 0


if __name__ == '__main__':
    sys.stdout.reconfigure(encoding='utf-8')
    sys.exit(main())
