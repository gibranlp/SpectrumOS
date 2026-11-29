import importlib.machinery
import importlib.util
import os
from pathlib import Path
import sqlite3
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
loader = importlib.machinery.SourceFileLoader('questline_settings_action', str(ROOT / 'scripts/questline-action'))
spec = importlib.util.spec_from_loader(loader.name, loader)
ACTION = importlib.util.module_from_spec(spec)
loader.exec_module(ACTION)
ADAPTER = ACTION.runpy.run_path(str(ROOT / 'scripts/questline-adapter'))


class QuestlineSettingsTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.environment = patch.dict(os.environ, QUESTLINE_STORAGE_DIR=self.directory.name)
        self.environment.start()
        self.addCleanup(self.environment.stop)
        self.connection = sqlite3.connect(Path(self.directory.name) / 'questline.db')
        self.addCleanup(self.connection.close)
        self.connection.executescript('''
            CREATE TABLE users(id TEXT);
            INSERT INTO users VALUES ('hero');
            CREATE TABLE settings(key TEXT PRIMARY KEY,value TEXT);
            CREATE TABLE sync_log(id TEXT,entity_type TEXT,entity_id TEXT,operation TEXT,timestamp TEXT,synced INTEGER);
            CREATE TABLE sync_entity_versions(entity_type TEXT,entity_id TEXT,timestamp TEXT,event_id TEXT,deleted INTEGER,PRIMARY KEY(entity_type,entity_id));
        ''')
        self.values = dict(ADAPTER['SETTINGS_DEFAULTS'])

    def save(self, profile='hero:'):
        return ACTION.configure_settings(dict(profile_key=profile,settings=self.values))

    def test_roundtrip_and_sync_deduplication(self):
        self.values.update(hydration_enabled=True,streak_workday_mask=31,hydration_interval_mins=45)
        self.assertTrue(self.save()['ok'])
        self.assertEqual(ADAPTER['settings_snapshot'](self.connection),self.values)
        self.save()
        self.assertEqual(self.connection.execute('SELECT COUNT(*) FROM sync_log').fetchone()[0],10)
        self.values['hydration_interval_mins'] = 90
        self.save()
        self.assertEqual(self.connection.execute('SELECT COUNT(*) FROM sync_log').fetchone()[0],10)
        self.assertEqual(self.connection.execute('SELECT COUNT(*) FROM sync_entity_versions').fetchone()[0],10)

    def test_profile_change_rejects_without_writes(self):
        with self.assertRaises(ValueError):
            self.save('other:')
        self.assertEqual(self.connection.execute('SELECT COUNT(*) FROM settings').fetchone()[0],0)

    def test_invalid_inputs_rejected(self):
        for key,value in [('streak_workday_mask',0),('hydration_target',True),('hydration_interval_mins',0),('quest_visibility_horizon_days',2)]:
            with self.subTest(key=key):
                self.values = dict(ADAPTER['SETTINGS_DEFAULTS'], **{key:value})
                with self.assertRaises(ValueError):
                    self.save()
        self.assertEqual(self.connection.execute('SELECT COUNT(*) FROM settings').fetchone()[0],0)

    def test_external_changes_reject_stale_form(self):
        expected = ADAPTER['settings_snapshot'](self.connection)
        self.connection.execute("INSERT INTO settings VALUES ('hydration_target','12')")
        self.connection.commit()
        with self.assertRaises(ValueError):
            ACTION.configure_settings(dict(profile_key='hero:',settings=self.values,expected_settings=expected))
        self.assertEqual(ADAPTER['settings_snapshot'](self.connection)['hydration_target'],12)

    def test_transaction_rolls_back_if_sync_fails(self):
        self.connection.execute('DROP TABLE sync_entity_versions')
        self.connection.commit()
        with self.assertRaises(sqlite3.Error):
            self.save()
        self.assertEqual(self.connection.execute('SELECT COUNT(*) FROM settings').fetchone()[0],0)


if __name__ == '__main__':
    unittest.main()
