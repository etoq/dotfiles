"""Local desktop regression tests. No D-Bus connections or live profile edits."""
import json
import os
from pathlib import Path
import runpy
import tempfile
import tomllib
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
BIN = ROOT / 'scripts/local-bin'


def load(name):
    return runpy.run_path(str(BIN / name))


class Desktop(unittest.TestCase):
    def test_ordinary_search_and_shortcuts(self):
        base = ROOT / 'configs/otter-launcher'
        ui = tomllib.loads((base / 'config.toml').read_text())
        commands = json.loads((base / 'commands.json').read_text())
        rows = {m['prefix']: m for m in ui['modules']}
        self.assertEqual(len(rows), len(ui['modules']))
        self.assertNotIn('g', rows)
        action = ui['general']['default_module']
        self.assertTrue(rows[action]['url_encode'])
        self.assertTrue(commands[action]['url_encoded'])
        self.assertIn('google.com/search?q={}', commands[action]['command'])
        self.assertEqual(ui['general']['empty_module'], 'app')
        for name in ('hub','focus','re','sys','pwr','pet','study','net'):
            self.assertIn(name, commands)
            self.assertFalse(rows[name].get('hidden'))
        for row in rows.values():
            if '--module ' in row['cmd']:
                self.assertIn(row['cmd'].split('--module ')[1].split()[0], commands)

    def test_time(self):
        duration = load('study')['duration']
        for value, seconds in [('25',1500),('25m',1500),('1h30m',5400),('02:15',135),('1.5m',90)]:
            self.assertEqual(duration(value), seconds)
        for value in ['0','03:68','1y','-23','8d']:
            with self.assertRaises(ValueError):
                duration(value)

    def test_pet(self):
        pet = load('otter-dolphin')
        sprites = list(pet['labels'])
        last = ''
        queue = []
        for _ in range(3):
            used = set()
            for i in range(len(sprites)):
                current, queue = pet['choose'](sprites, [], last, queue)
                self.assertNotEqual(current,last)
                used.add(current)
                last = current
            self.assertEqual(set(sprites),used)
        self.assertEqual(pet['context'](10,4,True,False,True,None),['sleep'])
        self.assertIn('graph',pet['context'](13,3,False,False,False,None))

    def test_network_correlation(self):
        identify = load('workstation-net')['via_tun']
        log = ('[12 0ms] inbound/tun[tun-in]: inbound connection from 192.0.2.1:4123\n'
               '[12 1ms] outbound/vless[proxy]: outbound connection to example.com:443')
        self.assertTrue(identify(log,'4123'))
        self.assertFalse(identify(log,'412'))
        self.assertFalse(identify(log.replace('[12 1ms]', '[13 1ms]'),'4123'))
        self.assertFalse(identify(log.replace('[proxy]', '[direct]'),'4123'))

    def test_verdict(self):
        verify = load('workstation-update')['verdict']
        self.assertEqual(verify([dict(status='ok')])[1], 0)
        self.assertEqual(verify([dict(status='attention', reboot_suggested=True)])[1],0)
        self.assertEqual(verify([dict(status='attention', name='NVIDIA')])[1],1)
        self.assertEqual(verify([dict(status='unverified')])[1],2)
        self.assertNotEqual(verify([])[1],0)

    def test_silver_and_back(self):
        with tempfile.TemporaryDirectory() as tmp, patch.dict(os.environ, {
            'HOME':tmp,'XDG_CONFIG_HOME':tmp+'/.config','XDG_STATE_HOME':tmp+'/.local/state'
        }):
            theme = load('desktop-theme')
            theme['STATE'].mkdir(parents=True)
            before = {}
            links = {}
            for rel in theme['CHROME_FILES']:
                src = ROOT / rel
                if not src.is_file(): continue
                before[src] = src.read_bytes()
                live = theme['live_path'](rel)
                if rel == 'configs/warpd/config':
                    src, live = src.parent, live.parent
                live.parent.mkdir(parents=True,exist_ok=True)
                live.symlink_to(src)
                links[live] = src
            theme['switch_chrome']('mono')
            self.assertEqual(theme['current_mode'](),'mono')
            for src, raw in before.items():
                self.assertEqual(src.read_bytes(),raw)
            otter = theme['live_path']('configs/otter-launcher/config.toml')
            self.assertIn('silver-view-',str(otter.resolve()))
            self.assertEqual(tomllib.loads(otter.read_text())['general']['default_module'],'__search')
            dunst = theme['live_path']('configs/dunst/dunstrc').read_text().lower()
            self.assertIn('#e6e6e6',dunst)
            self.assertIn('#de7c86',dunst)
            theme['switch_chrome']('tiffany')
            self.assertFalse(theme['LINKS'].exists())
            for live, src in links.items():
                self.assertEqual(live.readlink(),src)
            self.assertFalse(list(theme['STATE'].glob('silver-view-*')))


if __name__ == '__main__':
    unittest.main()
