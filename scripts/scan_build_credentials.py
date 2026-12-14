#!/usr/bin/env python3
"""Scans a finished build (.ipa, .aab, .apk or a built Runner.app folder) for
credentials before it is uploaded, so no token or key ships in the app.

    python3 -I scripts/scan_build_credentials.py path/to/build.ipa [more ...]

Run from the project root. Checks, in every file of the build (Dart AOT
snapshot, flutter_assets, plists, resources, native libraries):

1. The values in the local, gitignored secrets*.json files (the debug-only
   TheStage tokens). They must never appear in a release build.
2. Credential patterns: TheStage tokens, private keys, cloud, Git host,
   payment and AI provider keys, OAuth client secrets, hard-coded bearer
   tokens and JWTs, MapTiler keys.
3. Google API keys (AIza...): allowed only when they are the public Firebase
   keys from this project's google-services.json / GoogleService-Info.plist.
4. Bundled .env files: every key must be on PUBLIC_ENV_KEYS. Anything in
   .env can be read by anyone who unzips the app.
5. Files that must never ship: secrets*.json, keystores, signing keys.

Values are never printed: a finding shows the rule, the file inside the
build and the length of the match.

Exit 0 = no credentials found, 1 = found (do not upload), 2 = bad arguments.
"""

import json
import plistlib
import re
import sys
import zipfile
from pathlib import Path

# Keys allowed in a bundled .env: public build config only.
PUBLIC_ENV_KEYS = {
    'GOOGLE_SERVER_CLIENT_ID',
    'GOOGLE_IOS_CLIENT_ID',
    'API_BASE_URL',
    'MINIAPP_SHARE_BASE_URL',
    'DEV_API_BASE_URL',
    'PROD_API_BASE_URL',
    'MINIAPP_SHARE_DEV_BASE_URL',
    'MINIAPP_SHARE_PROD_BASE_URL',
}

PATTERNS = [
    ('thestage_token', rb'(?<![A-Za-z0-9_])th_[A-Za-z0-9]{32,}'),
    ('private_key_pem', rb'-----BEGIN (?:RSA |EC |DSA |OPENSSH |ENCRYPTED )?PRIVATE KEY-----'),
    ('aws_access_key', rb'(?<![A-Z0-9])(?:AKIA|ASIA)[0-9A-Z]{16}(?![0-9A-Z])'),
    ('github_token', rb'(?:gh[pousr]_[A-Za-z0-9]{36}|github_pat_[A-Za-z0-9_]{60,})'),
    ('slack_token', rb'xox[abposr]-[A-Za-z0-9-]{10,}'),
    ('stripe_live_key', rb'[sr]k_live_[A-Za-z0-9]{20,}'),
    ('openai_anthropic_key', rb'sk-(?:proj-|ant-)[A-Za-z0-9_-]{32,}'),
    ('huggingface_token', rb'(?<![A-Za-z0-9_])hf_[A-Za-z0-9]{30,}'),
    ('google_oauth_secret', rb'GOCSPX-[A-Za-z0-9_-]{20,}'),
    ('maptiler_key', rb'api\.maptiler\.com[^\s"\'<>]{0,200}[?&]key=[A-Za-z0-9]{16,}'),
    ('bearer_literal', rb'Bearer [A-Za-z0-9._~+/-]{24,}'),
    ('jwt', rb'eyJ[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}'),
    ('google_api_key', rb'AIza[0-9A-Za-z_-]{35}'),
]
COMBINED = re.compile(
    b'|'.join(b'(?P<%s>%s)' % (name.encode(), rx) for name, rx in PATTERNS)
)

# File names that must never be inside a build.
FORBIDDEN_NAMES = re.compile(
    r'(^|/)(secrets[^/]*\.json|key\.properties|[^/]*\.(jks|keystore|p8|p12))$',
    re.IGNORECASE,
)

# Play AI pack folders hold TheStage model weights only (gigabytes); skipped
# unless --all is passed.
AI_PACK_PREFIX = 'thestageai_models_'

CHUNK = 8 * 1024 * 1024
OVERLAP = 1024


def project_firebase_keys(root):
    """Public Firebase API keys from this project's Firebase config files."""
    keys = set()
    for path in root.glob('android/app/src/*/google-services.json'):
        try:
            data = json.loads(path.read_text())
        except (OSError, ValueError):
            continue
        for client in data.get('client', []):
            for entry in client.get('api_key', []):
                value = entry.get('current_key')
                if value:
                    keys.add(value.encode())
    for path in root.glob('ios/config/*/GoogleService-Info.plist'):
        try:
            value = plistlib.loads(path.read_bytes()).get('API_KEY')
        except (OSError, ValueError, plistlib.InvalidFileException):
            continue
        if value:
            keys.add(value.encode())
    return keys


def local_secret_values(root):
    """(file, key, value) for every string value in the local secrets*.json."""
    values = []
    for path in sorted(root.glob('secrets*.json')):
        try:
            data = json.loads(path.read_text())
        except (OSError, ValueError):
            continue
        if not isinstance(data, dict):
            continue
        for key, value in data.items():
            if isinstance(value, str) and len(value) >= 12:
                values.append((path.name, key, value.encode()))
    return values


def iter_build_files(build):
    """(name, size, opener) for every file in a zip build or a folder."""
    if build.is_dir():
        for path in sorted(build.rglob('*')):
            if path.is_file() and not path.is_symlink():
                rel = path.relative_to(build).as_posix()
                yield rel, path.stat().st_size, (lambda p=path: open(p, 'rb'))
        return
    with zipfile.ZipFile(build) as archive:
        for info in archive.infolist():
            if info.is_dir():
                continue
            yield info.filename, info.file_size, (
                lambda i=info: archive.open(i)
            )


def scan_stream(stream, secrets):
    """Pattern matches {(rule, length, value)} and secret hits {(file, key)}."""
    matches = set()
    secret_hits = set()
    tail = b''
    while True:
        block = stream.read(CHUNK)
        if not block:
            break
        data = tail + block
        for m in COMBINED.finditer(data):
            matches.add((m.lastgroup, len(m.group(0)), m.group(0)))
        for source, key, value in secrets:
            if value in data:
                secret_hits.add((source, key))
        tail = data[-OVERLAP:]
    return matches, secret_hits


def env_keys(stream):
    keys = []
    for raw in stream.read().decode('utf-8', 'replace').splitlines():
        line = raw.strip()
        if not line or line.startswith('#') or '=' not in line:
            continue
        key = line.split('=', 1)[0].strip()
        if key.startswith('export '):
            key = key[len('export '):].strip()
        keys.append(key)
    return keys


def scan_build(build, secrets, firebase_keys, scan_all):
    findings = []
    notes = []
    skipped_packs = 0
    files = 0
    for name, size, opener in iter_build_files(build):
        if not scan_all and name.startswith(AI_PACK_PREFIX):
            skipped_packs += 1
            continue
        files += 1
        if FORBIDDEN_NAMES.search(name):
            findings.append(f'forbidden file in build: {name}')
        base = name.rsplit('/', 1)[-1]
        if base == '.env' or base.startswith('.env.'):
            with opener() as stream:
                for key in env_keys(stream):
                    if key not in PUBLIC_ENV_KEYS:
                        findings.append(
                            f'bundled {name}: key {key} is not on the public '
                            'allowlist (anyone can read .env from the app)'
                        )
        with opener() as stream:
            matches, secret_hits = scan_stream(stream, secrets)
        for source, key in sorted(secret_hits):
            findings.append(f'value of {key} from {source} found in {name}')
        for rule, length, value in sorted(matches, key=lambda m: m[:2]):
            if rule == 'google_api_key' and value in firebase_keys:
                notes.append(f'public Firebase API key in {name}')
                continue
            findings.append(f'{rule} (length {length}) in {name}')
    return files, skipped_packs, findings, notes


def main(argv):
    scan_all = '--all' in argv
    builds = [a for a in argv if a != '--all']
    if not builds:
        print(__doc__.strip().splitlines()[0], file=sys.stderr)
        print(
            'usage: scan_build_credentials.py [--all] '
            '<build.ipa|build.aab|build.apk|Runner.app> ...',
            file=sys.stderr,
        )
        return 2
    root = Path.cwd()
    if not (root / 'pubspec.yaml').is_file():
        print('run from the project root (no pubspec.yaml here)', file=sys.stderr)
        return 2
    secrets = local_secret_values(root)
    firebase_keys = project_firebase_keys(root)
    failed = False
    for arg in builds:
        build = Path(arg)
        if not build.exists():
            print(f'not found: {arg}', file=sys.stderr)
            return 2
        if build.is_file() and not zipfile.is_zipfile(build):
            print(f'not a readable .ipa/.aab/.apk: {arg}', file=sys.stderr)
            return 2
        files, skipped, findings, notes = scan_build(
            build, secrets, firebase_keys, scan_all
        )
        print(
            f'{build.name}: {files} files scanned, {len(secrets)} local secret '
            f'value(s) checked'
            + (f', {skipped} AI pack files skipped' if skipped else '')
        )
        for note in sorted(set(notes)):
            print(f'  note: {note}')
        if findings:
            failed = True
            for finding in findings:
                print(f'  FAIL: {finding}')
        else:
            print('  OK: no credentials found')
    return 1 if failed else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
