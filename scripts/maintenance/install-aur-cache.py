#!/usr/bin/env python3
"""Import a trusted, local AUR export before falling back to yay."""
import argparse
import hashlib
from pathlib import Path
import subprocess as sp


def collect(directory, allowed):
    directory = directory.resolve(strict=True)
    selected = {}
    for line in (directory/'SHA256SUMS').read_text().splitlines():
        if not line.strip():
            continue
        checksum, filename = line.split(maxsplit=1)
        if filename != Path(filename).name or not filename.endswith('.pkg.tar.zst'):
            raise ValueError('Expected a package filename in SHA256SUMS')
        path = directory/filename
        if path.is_symlink() or not path.is_file():
            raise ValueError(f'Expected a regular package file: {filename}')
        with path.open('rb') as stream:
            if hashlib.file_digest(stream, 'sha256').hexdigest() != checksum:
                raise ValueError(f'Checksum mismatch: {filename}')
        name = sp.check_output(['pacman','-Qqp','--',str(path)], text=True).strip()
        if name not in allowed or name in selected:
            raise ValueError(f'Unexpected or duplicate package: {name}')
        selected[name] = path
    if not selected:
        raise ValueError('No packages listed')
    return selected


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check', action='store_true')
    parser.add_argument('directory', type=Path)
    parser.add_argument('allowed', nargs='+')
    args = parser.parse_args()
    try:
        selected = collect(args.directory, set(args.allowed))
    except (ValueError, OSError, sp.CalledProcessError) as error:
        raise SystemExit(str(error))
    print('Verified package files:', ', '.join(selected), flush=True)
    if args.check:
        return
    missing = [path for name,path in selected.items()
               if sp.run(['pacman','-Qq','--',name], capture_output=True).returncode == 1]
    if missing:
        # Use the installed pacman.conf for local files and for remote dependencies.
        sp.run(['sudo','pacman','-U','--needed','--',*missing], check=True)


if __name__ == '__main__':
    main()
