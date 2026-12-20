#!/usr/bin/python3
"""Adapt the active Otter theme for the distribution binary without editing it."""
import argparse
import os
from pathlib import Path
import re
import tempfile
import tomllib


def adapt(text):
    original = tomllib.loads(text)
    value = original['interface']['separator']
    if type(value) is bool:
        return text
    if not isinstance(value, str):
        raise ValueError('Unsupported Otter separator')
    original['interface']['separator'] = bool(value)
    replacement = 'separator = ' + str(bool(value)).lower()
    updated, count = re.subn(r'(?m)^separator[ \t]*=.*$', replacement, text)
    if count != 1 or tomllib.loads(updated) != original:
        raise ValueError('Cannot safely adapt the Otter config')
    return updated


def prepare():
    home = Path.home()
    src = Path(os.environ.get('XDG_CONFIG_HOME') or home/'.config')/'otter-launcher/config.toml'
    dst = Path(os.environ.get('XDG_CACHE_HOME') or home/'.cache')/'otter-aur/config.toml'
    content = adapt(src.read_text())
    dst.parent.mkdir(parents=True, mode=0o700, exist_ok=True)
    with tempfile.NamedTemporaryFile('w', dir=dst.parent, delete=False) as out:
        out.write(content)
    os.replace(out.name, dst)
    return dst


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--prepare', action='store_true', help='Only generate the secondary config')
    args = parser.parse_args()
    config = prepare()
    if args.prepare:
        print(config)
    else:
        os.execv('/usr/bin/otter-launcher', ['otter-launcher', '-c', str(config)])
