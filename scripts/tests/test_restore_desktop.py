"""Regression tests for the Arch desktop installer. No root or host changes."""
from pathlib import Path
import re
import os
import runpy
import hashlib
import tempfile
import tomllib
from unittest import mock
import subprocess
import unittest

REPO = Path(__file__).resolve().parents[2]
INSTALL = (REPO / 'install.sh').read_text()
HELPER = REPO / 'scripts/maintenance/enable-multilib.sh'


class RestoreDesktop(unittest.TestCase):
    def render(self, text):
        return subprocess.run(['bash', HELPER, '--render'], input=text, capture_output=True, text=True)

    def test_stock_mirror(self):
        for mirror in ['Include = /etc/pacman.d/mirrorlist', 'Server = https://arch.example/$repo/os/$arch']:
            example = '[core]\nServer = original\n#[multilib]\n#' + mirror + '\n#[testing]\n'
            self.assertEqual(self.render(example).stdout,
                             '[core]\nServer = original\n[multilib]\n' + mirror + '\n#[testing]\n')
            self.assertEqual(self.render(example).returncode, 0)

    def test_refuses_ambiguous_sections(self):
        for text in ['[core]', '#[multilib]\n[other]\n#Server = x',
                     '#[multilib]\n#Include = x\n' * 2, '#[multilib]\n#SigLevel = Never']:
            self.assertNotEqual(self.render(text).returncode, 0)

    def test_desktop_precedes_aur_and_optional_downloads(self):
        self.assertIn('6) DO_PKGS=1; DO_CONFIGS=1; DO_SCRIPTS=1; DO_SERVICES=0', INSTALL)
        self.assertLess(INSTALL.index('link "configs/awesome"'), INSTALL.index('yay -S'))
        self.assertLess(INSTALL.index('LOCAL_SCRIPTS=('), INSTALL.index('rednotes.git'))
        self.assertIn('|| failed rednotes', INSTALL)
        self.assertIn('|| failed warpd', INSTALL)
        self.assertLess(INSTALL.index('restore-system.sh" --check'), INSTALL.index('pacman -Syu'))

    def test_expected_packages(self):
        def group(name):
            return set(re.search(name + r'=\((.*?)\)', INSTALL, re.S)[1].split())
        main = group('PACMAN_PKGS')
        self.assertTrue({'sddm','keyd','firefox','gammastep','xorg-xrdb'} <= main)
        self.assertFalse(main & {'bleachbit','qbittorrent','nvidia-prime'})
        self.assertTrue({'chatgpt-desktop','throne','ayugram-desktop-bin'} <= group('AUR_PKGS'))


class Compatibility(unittest.TestCase):
    def test_otter_preserves_current_theme(self):
        module = runpy.run_path(str(REPO/'scripts/maintenance/otter-aur.py'))
        text = (REPO/'configs/otter-launcher/config.toml').read_text()
        before = tomllib.loads(text)
        self.assertIsInstance(before['interface']['separator'], str)
        after = module['adapt'](text)
        before['interface']['separator'] = True
        self.assertEqual(tomllib.loads(after), before)
        self.assertEqual(module['adapt'](after), after)

    def test_wispr_only_owned_private_package_directories(self):
        module = runpy.run_path(str(REPO/'scripts/maintenance/wispr-access.py'))
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)/'app'
            root.mkdir(mode=0o700)
            (root/'ordinary').mkdir()
            (root/'ordinary').chmod(0o755)
            (root/'unlisted').mkdir(mode=0o700)
            (root/'link').symlink_to(root/'unlisted')
            paths = [temp+'/',str(root)+'/',str(root/'ordinary')+'/',str(root/'file')]
            self.assertEqual(module['targets'](paths, root, os.getuid()), [str(root)])
            for bad in [str(root/'link')+'/',str(root)+'/../outside/']:
                with self.assertRaises(ValueError):
                    module['targets']([bad], root, os.getuid())
            with self.assertRaises(ValueError):
                module['targets'](paths, root, os.getuid()+1)

    def test_aur_archive_validation(self):
        module = runpy.run_path(str(REPO/'scripts/maintenance/install-aur-cache.py'))
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            target = root/'app.pkg.tar.zst'
            target.write_bytes(b'fixture')
            digest = hashlib.sha256(target.read_bytes()).hexdigest()
            manifest = root/'SHA256SUMS'
            line = f'{digest}  {target.name}\n'
            with mock.patch('subprocess.check_output', return_value='app\n'):
                manifest.write_text(line)
                self.assertEqual(module['collect'](root, {'app'}), {'app':target})
                with self.assertRaises(ValueError):
                    module['collect'](root, {'other'})
                for bad in ['', line+line, line.replace('app.pkg','../app.pkg'), '0'*64+line[64:]]:
                    manifest.write_text(bad)
                    with self.assertRaises(ValueError):
                        module['collect'](root, {'app'})

    def test_multilib_not_repeated_and_no_signature_override(self):
        self.assertEqual(INSTALL.count('restore-system.sh" --check'), 1)
        self.assertEqual(INSTALL.count('sudo_keepalive=$!'), 1)
        for text in [INSTALL, (REPO/'scripts/maintenance/install-aur-cache.py').read_text()]:
            self.assertNotIn('LocalFileSigLevel', text)
            self.assertNotIn('--nosignature', text)


if __name__ == '__main__':
    unittest.main()
