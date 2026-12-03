#!/usr/bin/env python3
"""NeverQuest translation tool.

  i18n.py wrap  <file.lua>...   wrap display text in known calls with TR["..."] / ns.Lf("...")
  i18n.py keys  <dir>           list every TR["..."] and ns.Lf("...") key in the addon (JSON)

Wrapping rewrites only single string literals passed directly to display calls, and
string.format("literal with words", ...) where the literal reads as text. Concatenated text is
left for hand conversion.
"""
import json, os, re, sys

# Lua tokenizer: yields (kind, text, start, end). kinds: str, name, op, num, ws, comment
def tokens(src):
    i, n = 0, len(src)
    while i < n:
        c = src[i]
        if c in ' \t\r\n':
            j = i
            while j < n and src[j] in ' \t\r\n': j += 1
            yield ('ws', src[i:j], i, j); i = j; continue
        if src.startswith('--', i):
            m = re.match(r'--\[(=*)\[', src[i:])
            if m:
                close = ']' + m.group(1) + ']'
                j = src.find(close, i + len(m.group(0)))
                j = n if j < 0 else j + len(close)
            else:
                j = src.find('\n', i); j = n if j < 0 else j
            yield ('comment', src[i:j], i, j); i = j; continue
        if c in '"\'':
            j = i + 1
            while j < n and src[j] != c:
                if src[j] == '\\': j += 2
                else: j += 1
            j += 1
            yield ('str', src[i:j], i, j); i = j; continue
        m = re.match(r'\[(=*)\[', src[i:])
        if m:
            close = ']' + m.group(1) + ']'
            j = src.find(close, i + len(m.group(0)))
            j = n if j < 0 else j + len(close)
            yield ('lstr', src[i:j], i, j); i = j; continue
        m = re.match(r'[A-Za-z_][A-Za-z0-9_]*', src[i:])
        if m:
            yield ('name', m.group(0), i, i + len(m.group(0))); i += len(m.group(0)); continue
        m = re.match(r'0[xX][0-9a-fA-F]+|\d+\.?\d*(?:[eE][+-]?\d+)?|\.\d+', src[i:])
        if m:
            yield ('num', m.group(0), i, i + len(m.group(0))); i += len(m.group(0)); continue
        for op in ('...', '..', '==', '~=', '<=', '>='):
            if src.startswith(op, i):
                yield ('op', op, i, i + len(op)); i += len(op); break
        else:
            yield ('op', c, i, i + 1); i += 1

def unquote(lit):
    """The string a Lua literal makes (escapes resolved), for judging whether it reads as text."""
    body, out, i = lit[1:-1], bytearray(), 0
    while i < len(body):
        c = body[i]
        if c == '\\' and i + 1 < len(body):
            d = body[i + 1]
            m = re.match(r'\d{1,3}', body[i + 1:])
            if m:
                out.append(int(m.group(0)) & 255); i += 1 + len(m.group(0)); continue
            out += {'n': b'\n', 't': b'\t', 'r': b'\r', 'a': b'\a', 'b': b'\b', 'f': b'\f', 'v': b'\v'}.get(d, d.encode('utf-8'))
            i += 2; continue
        out += c.encode('utf-8'); i += 1
    return out.decode('utf-8', errors='replace')

WORDS = re.compile(r"[A-Za-z]{2,}[^A-Za-z]+[A-Za-z]{2,}")
def reads_as_text(s):
    if not WORDS.search(s):
        if ' ' in s and re.search(r"[A-Za-z]{3,}", s): pass   # "Optimized 1-60", "100 yards"
        else: return len(s) > 2 and re.match(r"^[A-Z][a-z]+[!.:]?$", s) is not None
    if re.search(r'^[A-Z0-9_]+$', s) or s.startswith('Interface\\') or s.startswith('|T'): return False
    if re.search(r'^(%[-+0-9.]*[sdfx]|[^A-Za-z])*$', s): return False
    return True

# Calls whose given argument positions (1-based) are display text. '*' = every argument.
CALLS = {
    'Check': (4, 7), 'Cycle': (4, 8), 'Heading': (4,), 'Button': (2,), 'Dropdown': (3,),
    'NewPanel': (2, 3), 'Choose': (2,), 'Print': (1,), 'AddLine': (1,), 'AddDoubleLine': (1, 2),
    'SetText': (1,), 'Put': (2,), 'Alert': (1,), 'Warn': (1,), 'Tip': (1,), 'TipShow': (1,),
    'CreateButton': (1,), 'CreateCheckbox': (1,), 'CreateTitle': (1,), 'CreateRadio': (1,),
    'SetFormattedText': (1,), 'Page': (2, 3, 4), 'ShowIO': (3, 4),
}
# Calls whose string arguments are never shown as they are.
NOT_TEXT = {'find', 'match', 'gmatch', 'gsub', 'sub', 'format', 'Debug', 'RegisterEvent', 'UnregisterEvent',
    'SetScript', 'HookScript', 'CreateFrame', 'SetAttribute', 'Guard', 'error', 'assert', 'PlaySound',
    'SendAddonMessage', 'SendChatMessage', 'Lf', 'Pl', 'GetItemInfo', 'SetFont', 'SetTexture', 'SetPoint',
    'RegisterAddonMessagePrefix', 'Send', 'Say', 'Encode', 'Decode', 'tonumber', 'Record', 'SafeCall', 'pcall',
    'hooksecurefunc', 'loadstring', 'SetBinding', 'SetOverrideBindingClick', 'AddSlash', 'Alias',
    'GetBindingKey', 'HotkeyText', 'SameZone', 'FindZone', 'ZoneID', 'NodeNamed'}
FIELDS = ('title', 'sub', 'text', 'label', 'note', 'tip', 'tooltip', 'desc', 'reason', 'navTitle', 'header')

def wrap(src):
    toks = [t for t in tokens(src)]
    sig = [k for k, t in enumerate(toks) if toks[k][0] not in ('ws', 'comment')]
    edits = []   # (start, end, replacement)
    stack = []   # for each open paren: [callname, argindex, args]
    def prev_sig(k, back=1):
        idx = sig.index(k)
        return toks[sig[idx - back]] if idx - back >= 0 else None
    pos_of = {k: i for i, k in enumerate(sig)}
    for idx, k in enumerate(sig):
        kind, text, s, e = toks[k]
        if kind == 'op' and text in '({[':
            name = None
            if text == '(' and idx > 0:
                p = toks[sig[idx - 1]]
                if p[0] == 'name': name = p[1]
            stack.append([text, name, 1, None, []])
            continue
        if kind == 'op' and text in ')}]':
            if stack: stack.pop()
            continue
        if kind == 'op' and text == ',' and stack:
            stack[-1][2] += 1
            stack[-1][4] = []
            continue
        if stack and len(stack[-1][4]) < 2: stack[-1][4].append((kind, text))
        if stack and stack[-1][0] == '{' and stack[-1][2] == 1 and stack[-1][3] is None:
            stack[-1][3] = (kind, text)
        if kind != 'str': continue
        val = unquote(text)
        if not reads_as_text(val): continue
        nxt = toks[sig[idx + 1]] if idx + 1 < len(sig) else None
        prv = toks[sig[idx - 1]] if idx > 0 else None
        # a lone literal argument (not part of a concatenation)
        alone = (prv is None or prv[1] in ('(', ',', '{', '=')) and (nxt is None or nxt[1] in (')', ',', '}'))
        # one of the choices in  cond and "A" or "B"
        choice = (prv is not None and prv[1] in ('and', 'or')) and (nxt is None or nxt[1] in (')', ',', '}', 'or'))
        if prv and prv[1] == '[' : continue        # already L["..."] or a table key
        if prv and prv[1] == '..' or (nxt and nxt[1] == '..'): continue
        # string.format("text", ...) -> ns.Lf("text", ...)
        if stack and stack[-1][0] == '(' and stack[-1][1] == 'format' and stack[-1][2] == 1 and prv and prv[1] == '(':
            # tokens before '(' : string . format
            if idx >= 4 and toks[sig[idx - 4]][1] == 'string' and toks[sig[idx - 3]][1] == '.':
                fs = toks[sig[idx - 4]][2]
                edits.append((fs, toks[sig[idx - 1]][3], 'ns.Lf('))
            continue
        if stack and stack[-1][0] == '(' and stack[-1][1] == 'Lf':
            continue
        # a whole sentence anywhere it's a value: returned, assigned, or one of the choices above
        sentence = (re.search(r"[A-Za-z]{2,}[^A-Za-z\n]*\s[^A-Za-z\n]*[A-Za-z]{2,}", val) is not None
            and prv is not None and (prv[1] in ('return', 'and', 'or')
                or (prv[1] == '=' and toks[sig[idx - 2]][1] == ']'))
            and not (stack and stack[-1][0] == '{')
            and not (nxt is not None and nxt[1] in ('..', '==', '~=', ':', '[', '.'))
            and not (stack and stack[-1][0] == '(' and stack[-1][1] in NOT_TEXT)
            and not (stack and stack[-1][0] == '[')
            and not any(fr[0] == '(' and fr[1] in NOT_TEXT for fr in stack))
        if sentence and not (prv[1] == '=' and toks[sig[idx - 2]][1] in ('==', '~=')):
            edits.append((s, e, 'TR[' + text + ']'))
            continue
        if not alone and not choice: continue
        wrapped = False
        if stack and stack[-1][0] == '(' and stack[-1][1] in CALLS:
            pos = CALLS[stack[-1][1]]
            if stack[-1][2] in pos: wrapped = True
        # field = "text" inside a table constructor
        if not wrapped and alone and prv and prv[1] == '=' and idx >= 2:
            fld = toks[sig[idx - 2]]
            if fld[0] == 'name' and fld[1] in FIELDS and stack and stack[-1][0] == '{': wrapped = True
        if not wrapped and choice and stack and stack[-1][0] == '{':
            head = stack[-1][4]
            if len(head) == 2 and head[0][0] == 'name' and head[0][1] in FIELDS and head[1][1] == '=': wrapped = True
        # { value, "Label" } pairs in option lists: second element of a 2-element brace
        if not wrapped and alone and stack and stack[-1][0] == '{' and stack[-1][2] == 2 and prv and prv[1] == ',' and nxt and nxt[1] == '}':
            first = stack[-1][3]
            # only when the first item is a setting's value (a number, true/false, a lowercase key
            # or a short code), as in option lists; not lists of names like { "Westfall", "Duskwood" }
            if first and (first[0] == 'num' or (first[0] == 'name' and first[1] in ('true', 'false'))
                          or (first[0] == 'str' and re.match(r'^"[a-z0-9_%.:\-]*"$', first[1]))):
                wrapped = True
        if wrapped:
            edits.append((s, e, 'TR[' + text + ']'))
    out = src
    for s, e, rep in sorted(edits, key=lambda x: -x[0]):
        out = out[:s] + rep + out[e:]
    return out, len(edits)

def ensure_local(src):
    if re.search(r'^local TR = ns\.L\b', src, re.M): return src
    m = re.search(r'^local [A-Z_]+, ns = \.\.\.\s*$', src, re.M) or re.search(r'^local _, ns = \.\.\.\s*$', src, re.M)
    if not m: raise SystemExit('no "local ADDON, ns = ..." line')
    return src[:m.end()] + '\nlocal TR = ns.L' + src[m.end():]

KEY = re.compile(r'(?:\bTR\[|\bns\.Lf\(|\bns\.Mark\()\s*("(?:[^"\\]|\\.)*")')
STR = r'"(?:[^"\\]|\\.)*"'
PL = re.compile(r'\bns\.Pl\([^,()]+(?:\([^()]*\))?[^,()]*,\s*(' + STR + r')\s*,\s*(' + STR + r')')
def keys(d):
    found = {}
    for f in sorted(os.listdir(d)):
        if not f.endswith('.lua'): continue
        src = open(os.path.join(d, f), encoding='utf-8').read()
        for kind, text, s, e in tokens(src):
            pass
        for m in KEY.finditer(src):
            k = m.group(1)[1:-1]   # as written in the source, escapes and all
            found.setdefault(k, []).append(f)
        for m in PL.finditer(src):
            for g in (1, 2):
                found.setdefault(m.group(g)[1:-1], []).append(f)
    return found

if __name__ == '__main__':
    cmd = sys.argv[1]
    if cmd == 'wrap':
        total = 0
        for f in sys.argv[2:]:
            src = open(f, encoding='utf-8').read()
            out, n = wrap(src)
            if n:
                out = ensure_local(out)
                open(f, 'w', encoding='utf-8').write(out)
            print(f, n); total += n
        print('total', total)
    elif cmd == 'keys':
        k = keys(sys.argv[2])
        json.dump(sorted(k), sys.stdout, ensure_ascii=False, indent=0)
