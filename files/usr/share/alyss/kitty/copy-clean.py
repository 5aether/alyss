#!/usr/bin/env python3
"""Copy the kitty selection without bat line numbers, header and borders.

Mapped to ctrl+shift+c in /etc/xdg/kitty/kitty.conf. The selection text comes
from the active window, so the decorations bat draws as text are removed
before the result goes to the clipboard and the primary selection.
"""

import re

from kitty.boss import Boss
from kitty.clipboard import set_clipboard_string, set_primary_selection
from kittens.tui.handler import result_handler

_BORDER = re.compile(r'[─┬┼┴]+')
_ROW = re.compile(r'^\s*\d+[ +~\-]*│ ?(.*)$')
_CONTINUATION = re.compile(r'^\s*│ ?(.*)$')
_HEADER = re.compile(r'^\s*│\s+(?:File|Size|Language):')


def strip_bat_decorations(text: str) -> str:
    lines = text.split('\n')
    if not any(_ROW.match(line) for line in lines):
        return text
    out = []
    in_header = False
    for line in lines:
        stripped = line.strip()
        if stripped and _BORDER.fullmatch(stripped):
            if '┬' in stripped and '┼' not in stripped:
                in_header = True
            elif '┼' in stripped or '┴' in stripped:
                in_header = False
            continue
        if in_header or _HEADER.match(line):
            continue
        row = _ROW.match(line)
        if row:
            out.append(row.group(1))
            continue
        cont = _CONTINUATION.match(line)
        if cont and out:
            out[-1] += cont.group(1)
            continue
        out.append(line)
    return '\n'.join(out)


def main(args: list[str]) -> None:
    pass


@result_handler(no_ui=True)
def handle_result(args: list[str], result: str, target_window_id: int, boss: Boss) -> None:
    window = boss.window_id_map.get(target_window_id)
    if window is None:
        return
    selection = boss.call_remote_control(window, ('get-text', '--self', '--extent=selection'))
    if not isinstance(selection, str) or not selection:
        return
    clean = strip_bat_decorations(selection)
    set_clipboard_string(clean)
    set_primary_selection(clean)
