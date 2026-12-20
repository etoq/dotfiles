#!/usr/bin/python3
"""Grant the installing user read/traverse access to private Wispr package directories."""
import os
from pathlib import Path
import pwd
import stat
import subprocess as sp
import tempfile

ROOT = Path('/opt/wispr-flow-appimage')
PACKAGE = 'wispr-flow-appimage'


def targets(paths, root=ROOT, owner=0):
    """Inspect only package-owned directories. Never follow links or change custom ACLs."""
    selected = []
    for raw in paths:
        path = Path(raw)
        if not raw.endswith('/') or not path.is_relative_to(root):
            continue
        if '..' in path.parts:
            raise ValueError('Unexpected package path')
        for part in (path, *path.parents):
            meta = part.lstat()
            if not stat.S_ISDIR(meta.st_mode) or meta.st_uid != owner or meta.st_mode & 0o022:
                raise ValueError(f'Unsafe package directory: {part}')
            if part == root.parent:
                break
        if stat.S_IMODE(path.stat().st_mode) == 0o700:
            if 'system.posix_acl_access' in os.listxattr(path):
                raise ValueError(f'Custom ACL needs manual review: {path}')
            selected.append(str(path))
    return selected


def grant(paths, uid, backup_root='/var/backups'):
    if not paths:
        return
    Path(backup_root).mkdir(mode=0o755, parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=backup_root, prefix='wispr-', suffix='.acl', delete=False) as backup:
        sp.run(['/usr/bin/getfacl', '-p', '-n', '--', *paths], stdout=backup, check=True)
    print('Wispr ACL backup', backup.name, flush=True)
    try:
        sp.run(['/usr/bin/setfacl', '-P', '-m', f'u:{uid}:rx', '--', *paths], check=True)
    except (OSError, sp.CalledProcessError):
        sp.run(['/usr/bin/setfacl', '-P', '--restore=' + backup.name], check=True)
        raise
    print('Wispr directories updated', len(paths))


def main():
    uid = int(os.environ.get('SUDO_UID', '0'))
    if os.geteuid() or uid <= 0:
        raise SystemExit('Run via sudo from the desktop account')
    pwd.getpwuid(uid)
    listing = sp.check_output(['/usr/bin/pacman', '-Qlq', PACKAGE], text=True)
    grant(targets(listing.splitlines()), uid)


if __name__ == '__main__':
    main()
