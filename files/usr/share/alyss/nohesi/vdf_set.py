#!/usr/bin/env python3
"""Read and change two text values in Steam's VDF files.

  vdf_set.py get-compat-tool  <config.vdf> <appid>
  vdf_set.py set-compat-tool  <config.vdf> <appid> <tool-name>
  vdf_set.py get-launch-options <localconfig.vdf> <appid>
  vdf_set.py set-launch-options <localconfig.vdf> <appid> <value>

set-* prints "changed" or "unchanged" and writes a backup <file>.nh-bak once
before the first change. Exit code 3 when the block is not found.
"""
import os
import re
import sys
import tempfile


def braces_delta(line):
    d = 0
    inq = False
    esc = False
    for ch in line:
        if inq:
            if esc:
                esc = False
            elif ch == "\\":
                esc = True
            elif ch == '"':
                inq = False
        elif ch == '"':
            inq = True
        elif ch == "{":
            d += 1
        elif ch == "}":
            d -= 1
    return d


def find_block(lines, key, start=0, end=None):
    """Return (key_line, open_line, close_line) of a VDF block, or None."""
    if end is None:
        end = len(lines)
    target = '"%s"' % key
    i = start
    while i < end:
        if lines[i].strip() == target:
            j = i + 1
            while j < end and lines[j].strip() == "":
                j += 1
            if j < end and lines[j].strip() == "{":
                depth = 0
                k = j
                while k < end:
                    depth += braces_delta(lines[k])
                    if depth == 0:
                        return (i, j, k)
                    k += 1
                return None
        i += 1
    return None


def find_all_blocks(lines, key):
    out = []
    pos = 0
    while True:
        b = find_block(lines, key, pos)
        if not b:
            return out
        out.append(b)
        pos = b[2] + 1


def indent_of(line):
    return line[:len(line) - len(line.lstrip())]


def read_lines(path):
    with open(path, "r", encoding="utf-8", errors="surrogateescape") as f:
        return f.read().splitlines(keepends=True)


def write_lines(path, lines):
    st = os.stat(path)
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path) or ".", prefix=".nh-vdf-")
    try:
        with os.fdopen(fd, "w", encoding="utf-8", errors="surrogateescape") as f:
            f.writelines(lines)
        os.chmod(tmp, st.st_mode & 0o7777)
        os.replace(tmp, path)
    except BaseException:
        try:
            os.remove(tmp)
        except OSError:
            pass
        raise


def save(path, lines):
    bak = path + ".nh-bak"
    if not os.path.exists(bak):
        with open(path, "rb") as s, open(bak, "wb") as d:
            d.write(s.read())
    write_lines(path, lines)


def escape(s):
    return s.replace("\\", "\\\\").replace('"', '\\"')


def unescape(s):
    return s.replace('\\"', '"').replace("\\\\", "\\")


def get_value_in(lines, open_line, close_line, key):
    pat = re.compile(r'^\s*"%s"\s+"(.*)"\s*$' % re.escape(key))
    for i in range(open_line + 1, close_line):
        m = pat.match(lines[i].rstrip("\r\n"))
        if m:
            return unescape(m.group(1))
    return None


def set_value_in(lines, open_line, close_line, key, value):
    pat = re.compile(r'^(\s*"%s"[ \t]*)"(.*)"([ \t]*)(\r?\n)?$' % re.escape(key))
    for i in range(open_line + 1, close_line):
        m = pat.match(lines[i])
        if m:
            new = '%s"%s"%s%s' % (m.group(1), escape(value), m.group(3), m.group(4) or "")
            if new == lines[i]:
                return False
            lines[i] = new
            return True
    indent = indent_of(lines[open_line]) + "\t"
    if not lines[close_line - 1].endswith("\n"):
        lines[close_line - 1] += "\n"
    lines.insert(close_line, '%s"%s"\t\t"%s"\n' % (indent, key, escape(value)))
    return True


def find_app_block(lines, appid):
    """Find the apps/<appid> block of localconfig.vdf (has app keys)."""
    for b in find_all_blocks(lines, appid):
        inner = "".join(lines[b[1] + 1:b[2]])
        if not inner.strip():
            return b
        if re.search(r'"(LaunchOptions|LastPlayed|Playtime|Playtime2wks|cloud)"', inner):
            return b
    return None


def cmd_get_compat_tool(path, appid):
    lines = read_lines(path)
    top = find_block(lines, "CompatToolMapping")
    if not top:
        return 3
    entry = find_block(lines, appid, top[1] + 1, top[2])
    if not entry:
        return 3
    v = get_value_in(lines, entry[1], entry[2], "name")
    if v is None:
        return 3
    print(v)
    return 0


def cmd_set_compat_tool(path, appid, tool):
    lines = read_lines(path)
    top = find_block(lines, "CompatToolMapping")
    if not top:
        print("CompatToolMapping not found", file=sys.stderr)
        return 3
    entry = find_block(lines, appid, top[1] + 1, top[2])
    if entry:
        changed = set_value_in(lines, entry[1], entry[2], "name", tool)
    else:
        indent = indent_of(lines[top[0]]) + "\t"
        if not lines[top[2] - 1].endswith("\n"):
            lines[top[2] - 1] += "\n"
        lines[top[2]:top[2]] = [
            '%s"%s"\n' % (indent, appid),
            "%s{\n" % indent,
            '%s\t"name"\t\t"%s"\n' % (indent, escape(tool)),
            '%s\t"config"\t\t""\n' % indent,
            '%s\t"priority"\t\t"250"\n' % indent,
            "%s}\n" % indent,
        ]
        changed = True
    if changed:
        save(path, lines)
    print("changed" if changed else "unchanged")
    return 0


def cmd_get_launch_options(path, appid):
    lines = read_lines(path)
    b = find_app_block(lines, appid)
    if not b:
        return 3
    v = get_value_in(lines, b[1], b[2], "LaunchOptions")
    if v is None:
        return 3
    print(v)
    return 0


def cmd_set_launch_options(path, appid, value):
    lines = read_lines(path)
    b = find_app_block(lines, appid)
    if not b:
        print("app block %s not found" % appid, file=sys.stderr)
        return 3
    changed = set_value_in(lines, b[1], b[2], "LaunchOptions", value)
    if changed:
        save(path, lines)
    print("changed" if changed else "unchanged")
    return 0


def main():
    a = sys.argv[1:]
    if not a or a[0] in ("-h", "--help"):
        print(__doc__.strip())
        return 0
    cmd = a[0]
    try:
        if cmd == "get-compat-tool" and len(a) == 3:
            return cmd_get_compat_tool(a[1], a[2])
        if cmd == "set-compat-tool" and len(a) == 4:
            return cmd_set_compat_tool(a[1], a[2], a[3])
        if cmd == "get-launch-options" and len(a) == 3:
            return cmd_get_launch_options(a[1], a[2])
        if cmd == "set-launch-options" and len(a) == 4:
            return cmd_set_launch_options(a[1], a[2], a[3])
    except OSError as e:
        print("vdf_set: %s" % e, file=sys.stderr)
        return 2
    print(__doc__.strip(), file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main())
