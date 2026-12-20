#!/usr/bin/env python3
"""Add the stack's tailnet policy to the live one, without removing or rewriting anything.

Usage: policy-merge.py LIVE WANT OUT

LIVE and WANT are HuJSON policy files (JSON with comments and trailing commas). OUT gets LIVE's text with
every part of WANT that LIVE lacks inserted in place: missing object keys (tags, approvers, sections) and
missing list items (grants, SSH rules, approver hosts). LIVE's comments and layout are kept. Where both
have the same key with different plain values, LIVE's value stays.

Prints one line per change to stdout: "add <path>" or "keep <path> (live differs)".
"""
import json
import sys


class Node:
    def __init__(self, kind, start, end, value, items=None):
        self.kind, self.start, self.end, self.value = kind, start, end, value
        self.items = items  # object: [(key, Node)], array: [Node]


class Parser:
    def __init__(self, text):
        self.t, self.i = text, 0

    def skip(self):
        t = self.t
        while self.i < len(t):
            if t[self.i] in ' \t\r\n':
                self.i += 1
            elif t.startswith('//', self.i):
                j = t.find('\n', self.i)
                self.i = len(t) if j < 0 else j
            elif t.startswith('/*', self.i):
                j = t.find('*/', self.i + 2)
                if j < 0:
                    raise ValueError('unterminated /* comment')
                self.i = j + 2
            else:
                break

    def peek(self):
        self.skip()
        return self.t[self.i] if self.i < len(self.t) else ''

    def string(self):
        start, j = self.i, self.i + 1
        while self.t[j] != '"':
            j += 2 if self.t[j] == '\\' else 1
        self.i = j + 1
        return json.loads(self.t[start:self.i])

    def value(self):
        c = self.peek()
        start = self.i
        if c == '{':
            self.i += 1
            items = []
            while self.peek() != '}':
                if self.peek() != '"':
                    raise ValueError(f'expected a key at offset {self.i}')
                key = self.string()
                if self.peek() != ':':
                    raise ValueError(f'expected : at offset {self.i}')
                self.i += 1
                items.append((key, self.value()))
                if self.peek() == ',':
                    self.i += 1
            self.i += 1
            return Node('object', start, self.i, {k: n.value for k, n in items}, items)
        if c == '[':
            self.i += 1
            items = []
            while self.peek() != ']':
                items.append(self.value())
                if self.peek() == ',':
                    self.i += 1
            self.i += 1
            return Node('array', start, self.i, [n.value for n in items], items)
        if c == '"':
            value = self.string()  # read first: the node ends where the string does
            return Node('scalar', start, self.i, value)
        j = self.i
        while j < len(self.t) and self.t[j] not in ',]} \t\r\n/':
            j += 1
        self.i = j
        return Node('scalar', start, j, json.loads(self.t[start:j]))


def parse(text):
    p = Parser(text)
    node = p.value()
    if p.peek():
        raise ValueError(f'unexpected text at offset {p.i}')
    return node


def canon(v):
    return json.dumps(v, sort_keys=True)


def line_indent(text, pos):
    line_start = text.rfind('\n', 0, pos) + 1
    j = line_start
    while j < len(text) and text[j] in ' \t':
        j += 1
    return text[line_start:j]


def render(v, indent):
    # Short values on one line; longer objects and lists as blocks whose short parts stay on one line.
    one = json.dumps(v, separators=(', ', ': '))
    if len(one) <= 100 or not isinstance(v, (dict, list)) or not v:
        return one
    inner = indent + '\t'
    if isinstance(v, dict):
        body = ''.join(f'\n{inner}{json.dumps(k)}: {render(x, inner)},' for k, x in v.items())
        return '{' + body + '\n' + indent + '}'
    body = ''.join(f'\n{inner}{render(x, inner)},' for x in v)
    return '[' + body + '\n' + indent + ']'


def insert(text, node, entries, edits):
    """Queue entries (rendered strings) to append inside the object/array node."""
    one_line = '\n' not in text[node.start:node.end]
    if node.items and one_line:
        last = node.items[-1][1] if node.kind == 'object' else node.items[-1]
        edits.append((last.end, ''.join(f', {e}' for e in entries)))  # ["a"] -> ["a", "b"]
    elif node.items:
        last = node.items[-1][1] if node.kind == 'object' else node.items[-1]
        indent = line_indent(text, last.start)
        p = Parser(text)
        p.i = last.end
        has_comma = p.peek() == ','
        pos = p.i + 1 if has_comma else last.end
        lead = '' if has_comma else ','
        edits.append((pos, lead + ''.join(f'\n{indent}{e},' for e in entries)))
    elif node.kind == 'array' and one_line:
        edits.append((node.start + 1, ', '.join(entries)))  # [] -> ["a", "b"]
    else:
        outer = line_indent(text, node.start)
        indent = outer + '\t'
        edits.append((node.start + 1, ''.join(f'\n{indent}{e},' for e in entries) + '\n' + outer))


def merge(text, live, want, path, edits, report):
    if live.kind == 'object' and isinstance(want, dict):
        have = dict(live.items)
        missing = []
        for key, val in want.items():
            if key in have:
                merge(text, have[key], val, f'{path}.{key}' if path else key, edits, report)
            else:
                missing.append((key, val))
        if missing:
            indent = (line_indent(text, live.items[-1][1].start) if live.items
                      else line_indent(text, live.start) + '\t')
            insert(text, live, [f'{json.dumps(k)}: {render(v, indent)}' for k, v in missing], edits)
            report += [f'add {path + "." if path else ""}{k}' for k, _ in missing]
    elif live.kind == 'array' and isinstance(want, list):
        seen = {canon(n.value) for n in live.items}
        missing = [v for v in want if canon(v) not in seen]
        if missing:
            indent = line_indent(text, live.items[-1].start) if live.items else line_indent(text, live.start) + '\t'
            insert(text, live, [render(v, indent) for v in missing], edits)
            report += [f'add {path}: {json.dumps(v, separators=(", ", ": "))}' for v in missing]
    elif canon(live.value) != canon(want):
        report.append(f'keep {path} (live differs: {json.dumps(live.value)})')


def main():
    live_path, want_path, out_path = sys.argv[1:4]
    text = open(live_path).read()
    try:
        live = parse(text)
    except ValueError as e:
        sys.exit(f'policy-merge: cannot read the live policy ({e})')
    try:
        want = parse(open(want_path).read()).value
    except ValueError as e:
        sys.exit(f'policy-merge: cannot read {want_path} ({e})')
    if live.kind != 'object':
        sys.exit('the live policy is not an object')
    edits, report = [], []
    merge(text, live, want, '', edits, report)
    for pos, s in sorted(edits, key=lambda e: e[0], reverse=True):
        text = text[:pos] + s + text[pos:]
    try:
        parse(text)  # the result must still parse
    except ValueError as e:
        sys.exit(f'policy-merge: the merged policy would not parse ({e}); nothing was written. Please report this.')
    open(out_path, 'w').write(text)
    print('\n'.join(report))


if __name__ == '__main__':
    main()
