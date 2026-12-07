import base64
import contextlib
import datetime
import io
import json
import os
from pathlib import Path
import runpy
import shutil
import signal
import sqlite3
import subprocess
import time
import sys
import tempfile
import unittest
from unittest.mock import Mock, patch
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]


def module(name):
    with patch.object(sys, 'path', [str(ROOT/'scripts'), *sys.path]):
        return runpy.run_path(str(ROOT / 'scripts' / name))


class NightColorTests(unittest.TestCase):
    def setUp(self):
        self.api = module('night-color-adapter')
        self.settings = dict(self.api['DEFAULTS'], enabled=True)

    def test_midnight_and_boundaries(self):
        for hour, minute, expected in [(19,59,False),(20,0,True),(23,59,True),(0,0,True),(6,59,True),(7,0,False)]:
            self.assertEqual(self.api['active'](self.settings, datetime.datetime(2026,11,24,hour,minute)), expected)

    def test_daytime_manual_and_disabled(self):
        self.settings.update(start='09:00',end='17:00')
        self.assertTrue(self.api['active'](self.settings,datetime.datetime(2026,11,24,12)))
        self.assertFalse(self.api['active'](self.settings,datetime.datetime(2026,11,24,20)))
        self.settings.update(scheduled=False)
        self.assertTrue(self.api['active'](self.settings,datetime.datetime(2026,11,24,20)))
        self.settings['enabled']=False
        self.assertFalse(self.api['active'](self.settings))

    def test_invalid_settings_never_generate_config(self):
        for change in [dict(start='24:00'),dict(end='00:99'),dict(start='20:00\nexec=bad'),dict(end='20:00'),dict(temperature=2499),dict(temperature=True),dict(enabled=1),dict(extra='x')]:
            with self.subTest(change=change), self.assertRaises(ValueError):
                self.api['validate'](dict(self.settings,**change))

    def test_installed_engine_parses_isolated_config_without_connecting_to_desktop(self):
        if not shutil.which('hyprsunset'):
            self.skipTest('hyprsunset is not installed')
        with tempfile.TemporaryDirectory() as temporary, patch.dict(os.environ,XDG_CONFIG_HOME=temporary):
            environment=self.api['prepare_engine']()
            environment.update(WAYLAND_DISPLAY='spectrum-no-test-display',XDG_RUNTIME_DIR=temporary)
            result=subprocess.run(['hyprsunset','--identity'],env=environment,capture_output=True,text=True,timeout=5)
            output=result.stdout+result.stderr
            self.assertIn('identity',output)
            self.assertNotIn('Argument not recognized',output)
            self.assertNotIn('Config has errors',output)
            self.assertTrue((Path(environment['XDG_CONFIG_HOME'])/'hypr/hyprsunset.conf').exists())

    def test_transition_is_smooth_monotonic_and_reaches_both_targets(self):
        for start, target in [(6500, 3000), (3000, 6500), (4500, 3800)]:
            values = [self.api['temperature_at'](start, target, i / 10) for i in range(41)]
            self.assertEqual(values[0], start)
            self.assertEqual(values[-1], target)
            self.assertEqual(values, sorted(values, reverse=start > target))
            self.assertLess(abs(values[1] - values[0]), abs(values[20] - values[19]))
            self.assertEqual(self.api['temperature_at'](start, target, 9), target)

    def test_engine_has_no_profiles_that_can_override_transitions(self):
        with tempfile.TemporaryDirectory() as temporary, patch.dict(os.environ,XDG_CONFIG_HOME=temporary):
            environment = self.api['prepare_engine']()
            config = (Path(environment['XDG_CONFIG_HOME'])/'hypr/hyprsunset.conf').read_text()
            self.assertNotIn('profile', config)

    def test_transition_limits_display_updates_and_notifies_at_target(self):
        clock = [0.0]
        commands = []
        handlers = {}
        engine = Mock()
        engine.poll.return_value = None
        notification = Mock()
        settings = dict(self.settings, scheduled=False, temperature=3000)

        def sleep(seconds):
            clock[0] += seconds
            if clock[0] >= 5:
                handlers[signal.SIGTERM](signal.SIGTERM, None)

        with patch.dict(self.api['run_engine'].__globals__,
                        prepare_engine=lambda: {}, read=lambda: settings,
                        engine_command=lambda *args: commands.append(args),
                        notify_temperature=notification), \
                patch('subprocess.Popen', return_value=engine), \
                patch('signal.signal', side_effect=lambda number, handler: handlers.update({number: handler})), \
                patch('time.monotonic', side_effect=lambda: clock[0]), \
                patch('time.sleep', side_effect=sleep):
            self.api['run_engine']()
        updates = [args[1] for args in commands if len(args) == 2]
        self.assertLessEqual(len(updates), 8)
        self.assertGreater(len(updates), 1)
        self.assertEqual(updates, sorted(updates, reverse=True))
        self.assertEqual(updates[-1], 3000)
        notification.assert_called_once_with(3000)
        engine.terminate.assert_called_once()


class ClipboardTests(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        base=Path(self.temp.name)
        self.environment=patch.dict(os.environ,dict(XDG_RUNTIME_DIR=str(base/'runtime'),XDG_STATE_HOME=str(base/'state'),XDG_CONFIG_HOME=str(base/'config')),clear=False)
        self.environment.start()
        self.api=module('clipboard-adapter')
        self.api['runtime']()

    def tearDown(self):
        self.environment.stop()
        self.temp.cleanup()

    def count(self,persistent=None):
        with contextlib.closing(self.api['database'](persistent)) as connection:
            return connection.execute('SELECT count(*) FROM items').fetchone()[0]

    def test_exact_bytes_dedup_and_pin_survive_recapture(self):
        ingest=self.api['ingest']
        ingest('text/plain',b'hello\nworld')
        with contextlib.closing(self.api['database']()) as connection, connection:
            identifier=connection.execute('SELECT id FROM items').fetchone()[0]
            connection.execute('UPDATE items SET pinned=1')
        ingest('text/plain',b'hello\nworld')
        self.assertEqual(self.count(),1)
        with contextlib.closing(self.api['database']()) as connection:
            row=connection.execute('SELECT * FROM items').fetchone()
            self.assertEqual(row['data'],b'hello\nworld')
            self.assertEqual(row['pinned'],1)
        (self.api['runtime']()/'recalled').write_text(identifier)
        ingest('text/plain',b'hello\nworld')
        self.assertEqual(self.count(),1)

    def test_sensitive_empty_oversize_and_nontext_are_not_stored(self):
        for state in ['sensitive','nil','clear']:
            with patch.dict(os.environ,CLIPBOARD_STATE=state):
                self.api['ingest']('text/plain',b'secret')
        for data in [b'',b'\xff',b'x'*(self.api['MAX_ITEM']+1)]:
            self.api['ingest']('text/plain',data)
        self.api['ingest']('image/png',b'not png')
        self.assertEqual(self.count(),0)

    def test_pause_and_session_vs_persistent(self):
        settings=self.api['settings_path']()
        settings.parent.mkdir(parents=True)
        settings.write_text(json.dumps(dict(enabled=False)))
        self.api['ingest']('text/plain',b'paused')
        self.assertEqual(self.count(),0)
        settings.write_text(json.dumps(dict(enabled=True,persistent=True)))
        self.api['ingest']('text/plain',b'persistent')
        self.assertEqual(self.count(True),1)
        self.assertEqual(self.count(False),0)

    def test_large_screenshot_is_searchable_with_thumbnail_and_original_bytes(self):
        original = io.BytesIO()
        Image.effect_noise((1600, 1200), 100).convert("RGB").save(original, format="PNG", compress_level=0)
        data = original.getvalue()
        self.assertGreater(len(data), self.api["MAX_ITEM"])
        self.api["ingest"]("image", data)
        self.api["ingest"]("image/png", data, screenshot=True)
        self.api["ingest"]("image", data)
        with patch("subprocess.run", return_value=Mock(returncode=0)):
            items = self.api["listing"]("screenshot")["items"]
        self.assertEqual(len(items), 1)
        self.assertTrue(items[0]["screenshot"])
        with Image.open(io.BytesIO(base64.b64decode(items[0]["thumbnail"]))) as preview:
            self.assertLessEqual(preview.width, 224)
            self.assertLessEqual(preview.height, 144)
        with contextlib.closing(self.api["database"]()) as connection:
            row = connection.execute("SELECT mime,data FROM items WHERE id=?", (items[0]["id"],)).fetchone()
            self.assertEqual((row["mime"], row["data"]), ("image/png", data))

    def test_legacy_items_get_thumbnails_without_changing_history(self):
        original = io.BytesIO()
        Image.new("RGB", (30, 20)).save(original, format="PNG")
        path = self.api["runtime"]() / "history.sqlite"
        with contextlib.closing(sqlite3.connect(path)) as connection, connection:
            connection.execute("CREATE TABLE items (id TEXT PRIMARY KEY, mime TEXT, data BLOB, created REAL, pinned INTEGER DEFAULT 0)")
            connection.execute("INSERT INTO items VALUES (?, ?, ?, ?, ?)", ("old", "image/png", original.getvalue(), 1, 1))
        original = io.BytesIO()
        Image.new("RGB", (30, 20)).save(original, format="JPEG")
        self.api["ingest"]("image", original.getvalue())
        with patch("subprocess.run", return_value=Mock(returncode=0)):
            old, copied = self.api["listing"]("image")["items"]
        self.assertEqual(old["id"], "old")
        self.assertTrue(old["pinned"] and old["thumbnail"])
        self.assertEqual(copied["mime"], "image/jpeg")
        self.assertTrue(copied["thumbnail"])

    def test_copy_response_does_not_wait_for_background_clipboard_owner(self):
        folder=Path(self.temp.name)/'bin'
        folder.mkdir()
        copy=folder/'wl-copy'
        copy.write_text('#!/usr/bin/env python3\nimport os,sys,time\nfrom pathlib import Path\nPath(os.environ["COPY_FIXTURE"]).write_bytes(sys.stdin.buffer.read())\nif os.fork()==0:\n time.sleep(4)\n os._exit(0)\n')
        copy.chmod(0o755)
        service=folder/'systemctl';service.write_text('#!/bin/sh\nexit 0\n');service.chmod(0o755)
        self.api['ingest']('text/plain',b'copy fixture')
        with contextlib.closing(self.api['database']()) as connection:
            identifier=connection.execute('SELECT id FROM items').fetchone()[0]
        destination=Path(self.temp.name)/'copied'
        environment=dict(os.environ,PATH=str(folder)+os.pathsep+os.environ['PATH'],COPY_FIXTURE=str(destination))
        result=subprocess.run([sys.executable,str(ROOT/'scripts/clipboard-adapter'),'copy',json.dumps(dict(id=identifier))],env=environment,capture_output=True,text=True,timeout=2,check=True)
        self.assertTrue(json.loads(result.stdout)['ok'])
        self.assertEqual(destination.read_bytes(),b'copy fixture')

    def test_history_is_bounded_and_pinned_item_is_retained(self):
        self.api['ingest']('text/plain',b'pin me')
        with contextlib.closing(self.api['database']()) as connection, connection:
            connection.execute('UPDATE items SET pinned=1')
        for value in range(110):
            self.api['ingest']('text/plain',str(value).encode())
        self.assertEqual(self.count(),100)
        with contextlib.closing(self.api['database']()) as connection:
            self.assertEqual(connection.execute('SELECT data FROM items WHERE pinned=1').fetchone()[0],b'pin me')

    def test_waiting_for_clipboard_payload_does_not_lock_history(self):
        command = [sys.executable, str(ROOT / "scripts/clipboard-adapter")]
        env = dict(os.environ, CLIPBOARD_STATE="data")
        with subprocess.Popen([*command, "ingest", "text/plain"], env=env, stdin=subprocess.PIPE) as pending:
            try:
                for _ in range(100):
                    if Path(f"/proc/{pending.pid}/wchan").read_text().strip() == "anon_pipe_read":
                        break
                    time.sleep(0.01)
                else:
                    self.fail("Clipboard ingestion did not reach its input read")
                result = subprocess.run([*command, "list"], env=env, capture_output=True, text=True, timeout=2, check=True)
                self.assertEqual(json.loads(result.stdout)["items"], [])
                pending.communicate(b"clipboard text", timeout=2)
                self.assertEqual(self.count(), 1)
            finally:
                if pending.poll() is None:
                    pending.terminate()


class UnifiedSearchTests(unittest.TestCase):
    def setUp(self):
        self.api=module('unified-search-adapter')

    def test_file_actions_preserve_literal_paths_and_preview_is_bounded(self):
        with tempfile.TemporaryDirectory() as temporary:
            path=Path(temporary)/'literal $(echo bad).txt'
            path.write_text('x'*70000)
            item=dict(kind='file',id=str(path))
            result=self.api['preview'](item)['preview']
            self.assertEqual(result['kind'],'text')
            self.assertLess(len(result['text']),65600)
            self.assertEqual(path.stat().st_size,70000)
            command=Mock()
            with patch.dict(self.api['activate'].__globals__,command=command):
                self.api['activate'](dict(item,action='open'))
                self.assertEqual(command.call_args.args[0],['uwsm','app','--','gio','open',str(path)])
                self.api['activate'](dict(item,action='create-task'))
                self.assertEqual(command.call_args.args[0][-2:],['openTaskFromFile',str(path)])
            with patch('subprocess.run') as run:
                self.api['activate'](dict(item,action='copy-path'))
                self.assertEqual(run.call_args.kwargs['input'],str(path).encode())
                self.assertNotIn('shell',run.call_args.kwargs)
            for action in ['delete','run','install']:
                with self.assertRaises(ValueError):self.api['activate'](dict(item,action=action))

    def test_preview_rejects_missing_relative_and_non_string_paths(self):
        for value in [None,{},'relative.txt','/spectrum-nonexistent-preview']:
            with self.subTest(value=value),self.assertRaises(ValueError):
                self.api['preview'](dict(kind='file',id=value))

    def test_named_commands_are_explicit_and_questline_actions_keep_profile_binding(self):
        command=Mock()
        with patch.dict(self.api['activate'].__globals__,command=command):
            self.api['activate'](dict(kind='command',id='mute-microphone'))
            self.assertEqual(command.call_args.args[0],['wpctl','set-mute','@DEFAULT_AUDIO_SOURCE@','1'])
            self.api['activate'](dict(kind='questline',id='task',section='Tasks',profile='active-profile',action='focus'))
            payload=json.loads(command.call_args.args[0][-1])
            self.assertEqual(payload['profile'],'active-profile')
            self.assertEqual(payload['action'],'focus')
            with self.assertRaises(ValueError):
                self.api['activate'](dict(kind='questline',id='scroll',section='Scrolls',action='complete'))

    def test_tool_search_and_scope(self):
        result=self.api['search'](dict(query='night',scope='tool'))
        self.assertEqual(result['results'][0]['id'],'night-color')
        self.assertIsInstance(result['results'][0]['genericName'],str)
        self.assertEqual(json.loads(json.dumps(result)),result)
        self.assertEqual(self.api['search'](dict(query='anything',scope='application'))['results'],[])
        with self.assertRaises(ValueError):self.api['search'](dict(query='x',scope='invalid'))

    def test_multiword_matching(self):
        self.assertTrue(self.api['matches']('alpha beta','BETA','ALPHA'))
        self.assertFalse(self.api['matches']('alpha missing','alpha beta'))

    def test_activation_rejects_arbitrary_commands_and_window_injection(self):
        for item in [dict(kind='tool',id='reboot'),dict(kind='window',id='0x1";evil'),dict(kind='command',id='echo secret'),dict(kind='file',id='relative.txt')]:
            with self.subTest(item=item), self.assertRaises(ValueError):self.api['activate'](item)

    def test_calculation_uses_existing_numbat_backend(self):
        result=self.api['calculator']('= 2 + 3')
        self.assertEqual(len(result),1)
        self.assertIn('5',result[0]['name'])

    def test_questline_search_uses_readonly_active_profile(self):
        with tempfile.TemporaryDirectory() as temporary, patch.dict(os.environ,QUESTLINE_STORAGE_DIR=temporary):
            path=Path(temporary)/'questline.db'
            with contextlib.closing(sqlite3.connect(path)) as connection, connection:
                connection.executescript("CREATE TABLE users(id TEXT); INSERT INTO users VALUES('hero'); CREATE TABLE settings(key TEXT,value TEXT); CREATE TABLE tasks(id TEXT,title TEXT,description TEXT,completed INTEGER,parent_task_id TEXT,created_at TEXT); INSERT INTO tasks VALUES('t','Alpha task','details',0,NULL,'2026'); CREATE TABLE notes(id TEXT,title TEXT,markdown_content TEXT,updated_at TEXT); INSERT INTO notes VALUES('n','Note','Alpha content','2026'); CREATE TABLE projects(id TEXT,name TEXT,archived INTEGER,completed INTEGER); INSERT INTO projects VALUES('p','Alpha campaign',0,0);")
            before=path.read_bytes()
            result=self.api['questline']('alpha')
            self.assertEqual({item['section'] for item in result},{'Tasks','Scrolls','Campaigns'})
            self.assertEqual({item['profile'] for item in result},{'hero:'})
            self.assertEqual(path.read_bytes(),before)

    @unittest.skipUnless(shutil.which('updatedb') and shutil.which('plocate'), 'plocate is not installed')
    def test_global_index_returns_files_and_folders_with_literal_names_and_filters_deleted_entries(self):
        with tempfile.TemporaryDirectory() as temporary:
            base = Path(temporary)
            home = base / 'home'
            drive = base / 'mounted drive'
            home.mkdir()
            drive.mkdir()
            folder = drive / 'Nebula [mix]* folder'
            folder.mkdir()
            file = home / 'NEBULA [mix]* song\n2026.txt'
            file.write_text('fixture')
            deleted = home / 'Nebula [mix]* deleted.txt'
            deleted.touch()
            database = base / 'index.db'
            subprocess.run(['updatedb', '--config-file', '/dev/null', '--database-root', str(base),
                            '--output', str(database), '--require-visibility', 'no'], check=True, capture_output=True)
            deleted.unlink()
            original_run = subprocess.run
            def indexed(arguments, **options):
                return original_run([arguments[0], '--database', str(database), *arguments[1:]], **options)
            with patch.object(subprocess, 'run', side_effect=indexed):
                results = self.api['files']('nebula [mix]*')
                self.assertEqual({item['id'] for item in results}, {str(file), str(folder)})
                self.assertTrue(next(item for item in results if item['id'] == str(folder))['isDirectory'])
                self.assertEqual(self.api['files']('NEBULA missing'), [])
                self.assertEqual(self.api['files']('-x nothing'), [])
            with patch.object(subprocess, 'Popen') as launch:
                self.api['activate'](dict(kind='file', id=str(folder)))
                self.assertEqual(launch.call_args.args[0], ['thunar', str(folder)])

    def test_file_activation_reveals_in_thunar_without_opening_the_file(self):
        from gi.repository import Gio
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / "config ' café [test] $.json"
            path.write_text('{}')
            with patch.object(Gio, 'bus_get_sync') as bus, patch.object(subprocess, 'Popen') as launch:
                self.assertTrue(self.api['activate'](dict(kind='file', id=str(path)))['ok'])
                arguments = bus.return_value.call_sync.call_args.args
                self.assertEqual(arguments[:4], ('org.xfce.Thunar', '/org/xfce/FileManager',
                                                'org.xfce.FileManager', 'DisplayFolderAndSelect'))
                self.assertEqual(arguments[4].unpack()[:3], (path.parent.as_uri(), path.name, ''))
                launch.assert_not_called()

    def test_file_activation_opens_parent_if_selection_service_is_unavailable(self):
        from gi.repository import Gio, GLib
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / 'unassociated.custom'
            path.touch()
            with patch.object(Gio, 'bus_get_sync', side_effect=GLib.Error('Unavailable')), patch.object(subprocess, 'Popen') as launch:
                self.api['activate'](dict(kind='file', id=str(path)))
                self.assertEqual(launch.call_args.args[0], ['thunar', str(path.parent)])

    def test_deleted_file_result_does_not_launch_anything(self):
        with tempfile.TemporaryDirectory() as temporary, patch.object(subprocess, 'Popen') as launch:
            with self.assertRaises(ValueError):
                self.api['activate'](dict(kind='file', id=str(Path(temporary) / 'missing.json')))
            launch.assert_not_called()

    def test_file_index_unavailable_does_not_hide_other_sources(self):
        with patch.object(subprocess, 'run', side_effect=FileNotFoundError('plocate')):
            result = self.api['search'](dict(query='night', scope='all'))
        self.assertIn('file', result['warnings'])
        self.assertIn('night-color', [item['id'] for item in result['results']])

    def test_favorite_activation_uses_stdin_and_forwards_browser_and_errors(self):
        with tempfile.TemporaryDirectory() as temporary:
            base = Path(temporary)
            helper = base/'favorites-adapter'
            helper.write_text('''#!/usr/bin/env python3
import json,sys
from pathlib import Path
assert sys.argv[1:] == ['open']
request=json.loads(sys.stdin.readline())
Path(__file__).with_name('received.json').write_text(json.dumps(request))
if request['id']=='missing':
 print(json.dumps(dict(ok=False,error='This favorite no longer exists.')))
 sys.exit(1)
print(json.dumps(dict(ok=True)))
''')
            helper.chmod(0o755)
            with patch.dict(self.api['activate'].__globals__, BACKEND=base):
                self.assertTrue(self.api['activate'](dict(kind='favorite',id='bookmark α'))['ok'])
                self.assertEqual(json.loads((base/'received.json').read_text()),dict(id='bookmark α'))
                self.api['activate'](dict(kind='favorite',id='bookmark α',browser='firefox.desktop'))
                self.assertEqual(json.loads((base/'received.json').read_text()),dict(id='bookmark α',browser='firefox.desktop'))
                with self.assertRaisesRegex(ValueError,'no longer exists'):
                    self.api['activate'](dict(kind='favorite',id='missing'))
                with self.assertRaisesRegex(ValueError,'installed browser'):
                    self.api['activate'](dict(kind='favorite',id='bookmark α',browser=['invalid']))
