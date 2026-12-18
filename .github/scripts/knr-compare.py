#!/usr/bin/env python3
"""Temporary (verification of the K&R -> ANSI conversion, not merged).

Compare the machine code of the object files of two builds, function by
function: knr-compare.py <objdump> <before-dir> <after-dir>

Allowed differences: addresses and branch offsets (code moved), padding
nops, and removed '%al'/'%eax' setup shortly before a call (x86-64 SysV:
%al = number of vector registers for a call to a function without
prototype). Everything else is printed for manual review; exit code 1 if
there is any."""
import difflib
import glob
import os
import re
import subprocess
import sys

AL_SET = re.compile(r'^(xorl? %eax, ?%eax|movl? \$0x[0-9a-f]+, ?%eax|movb \$0x[0-9a-f]+, ?%al)$')


def disasm(objdump, path):
    out = subprocess.run([objdump, '-d', '--no-show-raw-insn', path],
                         check=True, capture_output=True, text=True).stdout
    lines = [l for l in out.splitlines() if path not in l]
    return lines


def parse(lines):
    funcs, cur = {}, None
    for line in lines:
        lm = re.match(r'^[0-9a-f]+ <(.+)>:$', line.strip())
        if lm:
            cur = lm.group(1)
            funcs.setdefault(cur, [])
            continue
        m = re.match(r'^\s*[0-9a-f]+:\s+(.*)$', line)
        if not m or cur is None:
            continue
        ins = re.sub(r'(#|//).*$', '', m.group(1)).strip()
        ins = re.sub(r'\s+', ' ', ins)
        ins = re.sub(r'\b(0x)?[0-9a-f]+ <([^>+]+)(\+0x[0-9a-f]+)?>', r'<\2>', ins)
        # arm64: the page address of 'adrp' in an object file is a
        # relocation; objdump labels it with whatever symbol is nearest
        ins = re.sub(r'^(adrp \w+), .*$', r'\1, <page>', ins)
        if not ins or ins.startswith(('nop', 'xchg %ax,%ax', 'cs nop', 'data16')) or ins == 'int3':
            continue
        funcs[cur].append(ins)
    return funcs


def compare(fa, fb):
    removed, bad = 0, []
    if sorted(fa) != sorted(fb):
        bad.append(('functions differ', sorted(set(fa) ^ set(fb))))
    for name in sorted(set(fa) & set(fb)):
        a, b = fa[name], fb[name]
        for tag, i1, i2, j1, j2 in difflib.SequenceMatcher(None, a, b, autojunk=False).get_opcodes():
            if tag == 'equal':
                continue
            if tag == 'delete' and all(AL_SET.match(x) for x in a[i1:i2]) \
                    and any(x.startswith('call') for x in a[i2:i2 + 8]):
                removed += i2 - i1
                continue
            bad.append((name, tag, a[i1:i2][:6], b[j1:j2][:6]))
    return removed, bad


objdump, before, after = sys.argv[1:4]
same = alonly = other = 0
for o in sorted(glob.glob(os.path.join(before, '*.o'))):
    n = os.path.basename(o)
    a = os.path.join(after, n)
    if not os.path.exists(a):
        print('MISSING in after:', n)
        other += 1
        continue
    da, db = disasm(objdump, o), disasm(objdump, a)
    if da == db:
        same += 1
        continue
    removed, bad = compare(parse(da), parse(db))
    if bad:
        other += 1
        print('DIFF', n)
        for x in bad[:20]:
            print('   ', x)
    else:
        alonly += 1
        print('OK  ', n, '(%d %%al setups removed)' % removed)
extra = sorted(set(map(os.path.basename, glob.glob(os.path.join(after, '*.o')))) -
               set(map(os.path.basename, glob.glob(os.path.join(before, '*.o')))))
for n in extra:
    print('EXTRA in after:', n)
    other += 1
print('SUMMARY: %d identical, %d only %%al setup removed, %d other' % (same, alonly, other))
sys.exit(1 if other else 0)
