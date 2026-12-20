#!/usr/bin/env python3
"""Static launch checks and, with --session, read-only checks in an Awesome login."""
import argparse
import configparser
import os
from pathlib import Path
import shlex
import shutil
import subprocess

HOME = Path.home()
REPO = Path(__file__).resolve().parents[2]


def desktop_commands():
    seen = set()
    for folder in [HOME/'.local/share/applications', Path('/usr/local/share/applications'), Path('/usr/share/applications')]:
        for path in sorted(folder.glob('*.desktop')):
            if path.name in seen:
                continue
            seen.add(path.name)
            parser = configparser.ConfigParser(interpolation=None, strict=False)
            try:
                parser.read(path, encoding='utf-8')
                entry = parser['Desktop Entry']
                if entry.get('Type') != 'Application' or entry.getboolean('Hidden', False) or entry.getboolean('NoDisplay', False):
                    continue
                args = shlex.split(entry.get('Exec', ''))
                if args and args[0]=='env':
                    args.pop(0)
                    while args and '=' in args[0]:
                        args.pop(0)
                if args:
                    yield path.name, args[0]
            except (OSError, ValueError, configparser.Error, KeyError):
                yield path.name, ''


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--session', action='store_true')
    args = ap.parse_args()
    os.environ['PATH'] = f"{HOME}/.local/bin:{HOME}/bin:" + os.environ.get('PATH', '')
    problems = []
    def check(name, argv):
        try:
            r = subprocess.run(argv, stdin=subprocess.DEVNULL, capture_output=True, timeout=15)
            if r.returncode == 0:
                print('OK', name)
                return
        except (OSError, subprocess.TimeoutExpired):
            pass
        problems.append(name)
    check('dotfiles', ['bash', str(REPO/'install.sh'), '--check'])
    check('awesome-config', ['awesome','-k','-c',str(HOME/'.config/awesome/rc.lua')])
    commands = list(desktop_commands())
    missing = [name for name, exe in commands if not exe or not shutil.which(exe)]
    print('Desktop Exec paths:',len(commands)-len(missing),'/',len(commands))
    problems.extend(missing)
    for cmd in ('sddm','keyd','kitty','polybar','picom','dunst','warpd','otter-launcher',
                'panel-dashboard','study-hub','tiffany-calculator','firefox','obsidian',
                'chatgpt','throne','keepassxc','flameshot','virt-manager'):
        if not shutil.which(cmd):
            problems.append(cmd)
    if not (shutil.which('ghidra') or shutil.which('ghidraRun') or
            any(os.access(p, os.X_OK) for p in (HOME/'Tools').glob('ghidra*/**/ghidraRun'))):
        problems.append('ghidra')
    if args.session:
        check('X11', ['xprop','-root','_NET_SUPPORTING_WM_CHECK'])
        check('Awesome IPC', ['awesome-client','return awesome.version'])
        for name in ['awesome','polybar','picom','dunst','warpd']:
            check(name, ['pgrep','-u',str(os.getuid()),'-x',name])
    print('Missing or failed:', ', '.join(problems) or 'none')
    return int(bool(problems))


if __name__ == '__main__':
    raise SystemExit(main())
