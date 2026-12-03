#!/usr/bin/env python3
import ast
import collections
import io
import pathlib
import re
import subprocess
import sys
import tokenize

ROOT = pathlib.Path('.')
DOCS = [ROOT / 'README.md', ROOT / 'CLAUDE.md', *sorted((ROOT / 'docs').rglob('*.md'))]
CITING = [*DOCS, *sorted((ROOT / '.claude/skills').rglob('*.md')), *sorted((ROOT / 'scripts').glob('*')),
          *sorted((ROOT / 'rpm').glob('*')), ROOT / 'sp11.conf',
          *sorted(p for p in (ROOT / 'payload').rglob('*') if p.is_file())]
BASELINE = pathlib.Path(__file__).with_name('comments-baseline.tsv')
NOT_CODE_EXT = ('.md', '.png', '.patch', '.txt.in', '.tsv')
NOT_CODE = {'LICENSE', '.gitattributes', '.gitignore', '.gitmodules'}
KEPT = re.compile(r'^(#!|# ?shellcheck |# ?SPDX-License-Identifier:|# CONFIG_[A-Za-z0-9_]+ is not set$|# noqa'
                  r'|# type:|# -\*-|# vim?:)')
DEPENDABOT = re.compile(r'^\s*(- )?uses: \S+@[0-9a-f]{40}\s+# v[0-9.]+$')
HEREDOC = re.compile(r"<<(-?)\s*(['\"]?)([A-Za-z_][A-Za-z0-9_]*)\2")
findings = []


def finding(msg):
    findings.append(msg)
    print(msg)


def text(p):
    try:
        return p.read_text()
    except (UnicodeDecodeError, OSError):
        return ''


for f in DOCS:
    raw = f.read_bytes()
    if b'\r' in raw:
        finding(f'{f}: CRLF line ending')
    if b'\t' in raw:
        finding(f'{f}: tab character')
    if raw and not raw.endswith(b'\n'):
        finding(f'{f}: no final newline')
    code = False
    for i, line in enumerate(raw.decode().split('\n'), 1):
        if line.startswith('```'):
            code = not code
            continue
        if line != line.rstrip():
            finding(f'{f}:{i}: trailing whitespace')
        if not code and len(line) > 116 and not line.startswith('|'):
            finding(f'{f}:{i}: {len(line)} columns')

for f in [ROOT / 'README.md', ROOT / 'docs/README.md', *sorted((ROOT / 'docs/guide').glob('*.md'))]:
    for m in re.finditer(r'\]\(([^)]+)\)', text(f)):
        target = m.group(1)
        if target.startswith('http'):
            continue
        path, _, _anchor = target.partition('#')
        if path and not (f.parent / path).exists():
            finding(f'{f}: broken link {target}')

heading_cache = {}


def has_heading(doc, section):
    if doc not in heading_cache:
        heading_cache[doc] = text(doc)
    return re.search(r'^#+ .*' + re.escape(section), heading_cache[doc], re.M) is not None


for f in CITING:
    for m in re.finditer(r'(docs/[a-z/-]+\.md)`?(?:\]\([^)]*\))?(?:, ([A-Z][A-Za-z -]+))?(?=[\s\.\);,:`]|$)', text(f)):
        doc = ROOT / m.group(1)
        if not doc.exists():
            finding(f'{f}: cites missing document {m.group(1)}')
            continue
        section = (m.group(2) or '').strip()
        if section and not has_heading(doc, section):
            finding(f'{f}: cites {m.group(1)}, {section}: no such heading')

readme = text(ROOT / 'README.md')
for g in sorted((ROOT / 'docs/guide').glob('*.md')):
    if f'({g.as_posix()})' not in readme:
        finding(f'{g}: guide not linked from README.md')
index = text(ROOT / 'docs/README.md')
for n in sorted((ROOT / 'docs').glob('*.md')):
    if n.name != 'README.md' and f'`{n.as_posix()}`' not in index:
        finding(f'{n}: note not indexed in docs/README.md')

for f in DOCS:
    heads = [l.strip() for l in text(f).splitlines() if l.startswith('#')]
    for h, n in collections.Counter(heads).items():
        if n > 1:
            finding(f'{f}: duplicate heading {h!r}')
    prev = 1
    for i, l in enumerate(text(f).splitlines(), 1):
        m = re.match(r'^(#+) ', l)
        if m:
            level = len(m.group(1))
            if level > prev + 1:
                finding(f'{f}:{i}: heading level jumps from {prev} to {level}')
            prev = level
        for w in re.finditer(r'\b([a-z]+) \1\b', l):
            finding(f'{f}:{i}: doubled word {w.group(0)!r}')

def hash_comments(lines, shell, multiline):
    here, quote = None, None
    for i, line in enumerate(lines, 1):
        s = line.lstrip()
        if here:
            if (line.lstrip('\t') if here[1] else line) == here[0]:
                here = None
            elif s.startswith('#') and not s.startswith('#!'):
                yield i, s
            continue
        if i == 1 and line.startswith('#!'):
            continue
        if s.startswith('#'):
            yield i, s
            if quote is None:
                continue
        if not shell:
            m = re.search(r'\s#', line)
            if m:
                yield i, line[m.start() + 1:]
            continue
        j, prev, opened = 0, ' ', None
        while j < len(line):
            ch = line[j]
            if quote == "'":
                quote = None if ch == "'" else quote
            elif quote == '"':
                if ch == '\\':
                    j += 1
                elif ch == '"':
                    quote = None
            elif ch == '\\':
                j, prev = j + 2, 'x'
                continue
            elif ch in '\'"':
                quote = ch
            elif ch == '#' and prev in ' \t;(|&' and line[:j].strip():
                yield i, line[j:]
                break
            elif line.startswith('<<', j) and not line.startswith('<<<', j):
                m = HEREDOC.match(line, j)
                if m:
                    opened, j, prev = (m.group(3), m.group(1) == '-'), m.end(), 'x'
                    continue
            prev = ch
            j += 1
        here = opened
        if not multiline:
            quote = None


def comment_lines(path, src):
    name, lines = path.rsplit('/', 1)[-1], src.splitlines()
    first = lines[0] if lines else ''
    if path.endswith('.py') or (first.startswith('#!') and 'python' in first):
        found = {t.start[0] for t in tokenize.generate_tokens(io.StringIO(src).readline)
                 if t.type == tokenize.COMMENT and not KEPT.match(t.string)}
        for node in ast.walk(ast.parse(src)):
            body = getattr(node, 'body', None)
            if isinstance(node, (ast.Module, ast.ClassDef, ast.FunctionDef, ast.AsyncFunctionDef)) and body \
                    and isinstance(body[0], ast.Expr) and isinstance(body[0].value, ast.Constant) \
                    and isinstance(body[0].value.value, str):
                found.update(range(body[0].lineno, body[0].end_lineno + 1))
        return len(found)
    if path.endswith('.cil') or name == 'sp11-sensors-geoclue.rules':
        return sum((';' if path.endswith('.cil') else '//') in l for l in lines)
    shell = path.endswith(('.sh', '.install', '.spec.in', '.yml', '.yaml')) or path == 'sp11.conf' \
        or first.startswith('#!/') or name in ('09_sp11_secureboot', '29_sp11_windows')
    multiline = shell and not path.endswith(('.spec.in', '.yml', '.yaml'))
    return len({i for i, c in hash_comments(lines, shell, multiline)
                if not KEPT.match(c) and not DEPENDABOT.match(lines[i - 1])})


counts = {}
for path in subprocess.run(['git', 'ls-files'], capture_output=True, text=True, check=True).stdout.splitlines():
    if path.endswith(NOT_CODE_EXT) or path.rsplit('/', 1)[-1] in NOT_CODE or path.startswith('docs/'):
        continue
    try:
        n = comment_lines(path, (ROOT / path).read_text())
    except (UnicodeDecodeError, OSError):
        continue
    if n:
        counts[path] = n
baseline = {p: int(n) for n, p in (l.split('\t') for l in BASELINE.read_text().splitlines()[1:])}
for path in sorted(set(counts) | set(baseline)):
    n, b = counts.get(path, 0), baseline.get(path, 0)
    if n != b:
        finding(f'{path}: {n} comment lines, {b} in {BASELINE.name}: '
                + ('a reason goes into its note' if n > b else 'lower the baseline'))

mac = subprocess.run(['git', 'grep', '-nE', r'([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}'], capture_output=True, text=True)
for line in mac.stdout.splitlines():
    if 'AA:BB:CC:DD:EE:FF' not in line:
        finding(f'per-unit address in a tracked file: {line}')

words = sum(len(text(f).split()) for f in DOCS)
print(f'{len(DOCS)} files, {words} words, {sum(counts.values())} comment lines in code, {len(findings)} finding(s)')
sys.exit(1 if findings else 0)
