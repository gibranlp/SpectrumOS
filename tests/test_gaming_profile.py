from importlib.machinery import SourceFileLoader
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]


def load(detection=False, effects=False):
    loader = SourceFileLoader('gaming_session', str(ROOT / 'scripts/spectrum-gaming-session'))
    spec = importlib.util.spec_from_loader(loader.name, loader)
    module = importlib.util.module_from_spec(spec)
    loader.exec_module(module)
    if not detection:
        module.steam_game_active = mock.Mock(return_value=False)
    module.run = mock.Mock(return_value=mock.Mock(returncode=0))
    if not effects:
        module.CompositorEffects = mock.Mock()
    return module


class GamingEffectsTests(unittest.TestCase):
    def test_batch_query_validates_each_effect_before_changing_anything(self):
        module = load(effects=True)
        values = [
            {'option':'decoration:blur:enabled','bool':True},
            {'option':'decoration:active_opacity','float':0.92},
            {'option':'decoration:inactive_opacity','float':0.81},
            {'option':'decoration:fullscreen_opacity','float':0.97},
        ]
        module.run.return_value = mock.Mock(returncode=0, stdout='\n\n'.join(map(json.dumps, values)))
        self.assertEqual(module.effect_state(), dict(blur=True, active_opacity=0.92, inactive_opacity=0.81, fullscreen_opacity=0.97))
        for invalid in [values[:-1], values + values[:1], [dict(values[0],bool='true'),*values[1:]],
                        [values[0],dict(values[1],float=2),*values[2:]],
                        [values[0],dict(values[1],float=float('nan')),*values[2:]]]:
            module.run.return_value.stdout='\n'.join(map(json.dumps, invalid))
            with self.assertRaises(RuntimeError):
                module.effect_state()

    def test_reload_reapplies_override_without_overwriting_previous_state(self):
        module = load(effects=True)
        prior = dict(blur=True, active_opacity=0.9, inactive_opacity=0.8, fullscreen_opacity=0.95)
        with mock.patch.object(module,'effect_state',side_effect=[prior,module.GAMING_EFFECTS,prior]), \
             mock.patch.object(module,'set_effects') as apply:
            effects=module.CompositorEffects()
            effects.start()
            effects.maintain()
            effects.maintain()
            effects.stop()
            effects.stop()
        self.assertEqual(apply.call_args_list,[mock.call(module.GAMING_EFFECTS),mock.call(module.GAMING_EFFECTS),mock.call(prior)])

    def test_failed_manual_activation_restores_effects_and_animations(self):
        module=load(effects=True)
        prior=dict(blur=True,active_opacity=0.9,inactive_opacity=0.8,fullscreen_opacity=1)
        with mock.patch.object(module,'effect_state',return_value=prior), \
             mock.patch.object(module,'set_effects') as apply, \
             mock.patch.object(module,'animation_state',return_value=True), \
             mock.patch.object(module,'set_animations') as animations, \
             mock.patch.object(module.ctypes,'CDLL',side_effect=OSError('GameMode unavailable')):
            with self.assertRaises(OSError):
                module.GamingSession().start()
        self.assertEqual(apply.call_args_list,[mock.call({k:v for k,v in module.GAMING_EFFECTS.items() if prior[k] != v}),mock.call(prior)])
        self.assertEqual(animations.call_args_list,[mock.call(False),mock.call(True)])

    def test_automatic_session_restores_originally_disabled_effects(self):
        module=load(effects=True)
        prior=dict(blur=False,active_opacity=1,inactive_opacity=1,fullscreen_opacity=1)
        with mock.patch.object(module,'effect_state',return_value=prior), \
             mock.patch.object(module,'set_effects') as apply, \
             mock.patch.object(module,'animation_state',return_value=False), \
             mock.patch.object(module,'set_animations'):
            session=module.AutomaticGamingSession()
            session.start()
            session.stop()
        self.assertEqual(apply.call_args_list,[mock.call(prior)])

    def test_live_effect_options_restore_only_the_requested_override(self):
        module = load(effects=True)
        initial = dict(blur=True, active_opacity=.9, inactive_opacity=.8, fullscreen_opacity=.95)
        current = dict(initial)
        with mock.patch.object(module, 'effect_state', side_effect=lambda: dict(current)), \
             mock.patch.object(module, 'set_effects', side_effect=current.update) as apply:
            effects = module.CompositorEffects()
            effects.start()
            effects.options = {"blur": False}
            effects.maintain()
            self.assertEqual(apply.call_args.args, ({"blur": True},))
            self.assertEqual(current["active_opacity"], 1)
            current["blur"] = False
            effects.stop()
            self.assertEqual(current, dict(initial, blur=False))


class GamingProfileTests(unittest.TestCase):
    def test_gaming_preserves_and_restores_monitor_preferences(self):
        with tempfile.TemporaryDirectory() as directory:
            config = Path(directory) / 'spectrumos/shell.json'
            config.parent.mkdir()
            original = {'bar_profile': 'minimal', 'bar_profiles': {'DP-1': 'detailed', 'HDMI-A-1': 'multimedia'},
                        'igor_enabled': True, 'desktop_logo_enabled': True, 'widget_bounce_enabled': True}
            config.write_text(json.dumps(original))
            env = dict(os.environ, XDG_CONFIG_HOME=directory, XDG_RUNTIME_DIR=directory + "/runtime")
            for args, active in [(('set-profile', 'gaming', 'DP-1'), True), (('set-gaming', 'off'), False)]:
                subprocess.run([str(ROOT / 'scripts/spectrum-shell-layout'), *args], env=env, check=True)
                state = json.loads(config.read_text())
                self.assertEqual(state.pop('gaming_enabled'), active)
                self.assertEqual(state, original)

    def test_automatic_session_never_registers_or_changes_power(self):
        module = load()
        for previous in (True, False):
            with mock.patch.object(module, 'animation_state', return_value=previous), \
                 mock.patch.object(module, 'set_animations') as animations, \
                 mock.patch.object(module, 'run') as run, \
                 mock.patch.object(module.ctypes, 'CDLL') as library:
                session = module.AutomaticGamingSession()
                session.start()
                session.stop()
                session.stop()
                self.assertEqual(animations.call_args_list, [mock.call(False), mock.call(previous)])
                library.assert_not_called()
                run.assert_not_called()

    def test_automatic_profile_tracks_last_external_client_without_feedback(self):
        module = load()
        with tempfile.TemporaryDirectory() as directory, \
             mock.patch.object(module, 'RUNTIME', Path(directory)), \
             mock.patch.object(module, 'game_active', side_effect=[False, True, True, False]), \
             mock.patch.object(module, 'AutomaticGamingSession') as automatic, \
             mock.patch.object(module, 'GamingSession') as manual:
            controller = module.GamingController()
            automatic.return_value.stop.return_value = ''
            self.assertFalse(controller.update(False)['active'])
            self.assertTrue(controller.update(False)['automatic'])
            self.assertTrue(controller.update(False)['automatic'])
            self.assertFalse(controller.update(False)['active'])
            automatic.return_value.start.assert_called_once()
            automatic.return_value.stop.assert_called_once()
            manual.assert_not_called()

    def test_manual_and_automatic_sessions_transfer_animation_ownership(self):
        module = load()
        with tempfile.TemporaryDirectory() as directory, \
             mock.patch.object(module, 'RUNTIME', Path(directory)), \
             mock.patch.object(module, 'game_active', return_value=True), \
             mock.patch.object(module, 'AutomaticGamingSession') as automatic, \
             mock.patch.object(module, 'GamingSession') as manual:
            automatic.return_value.stop.return_value = manual.return_value.stop.return_value = ''
            controller = module.GamingController()
            self.assertTrue(controller.update(False)['automatic'])
            self.assertFalse(controller.update(True)['automatic'])
            automatic.return_value.stop.assert_called_once()
            self.assertTrue(controller.update(False)['automatic'])
            manual.return_value.stop.assert_called_once()
            controller.stop()
            self.assertEqual(automatic.return_value.stop.call_count, 2)

    def test_explicit_profile_override_lasts_until_game_exits(self):
        module = load()
        with tempfile.TemporaryDirectory() as directory, \
             mock.patch.object(module, 'RUNTIME', Path(directory)), \
             mock.patch.object(module, 'game_active', side_effect=[True, True, False, True]), \
             mock.patch.object(module, 'AutomaticGamingSession') as automatic:
            marker = Path(directory) / 'gaming-auto-suppressed'
            automatic.return_value.stop.return_value = ''
            controller = module.GamingController()
            self.assertTrue(controller.update(False)['automatic'])
            marker.touch()
            self.assertFalse(controller.update(False)['automatic'])
            self.assertFalse(controller.update(False)['automatic'])
            self.assertFalse(marker.exists())
            self.assertTrue(controller.update(False)['automatic'])

    def test_temporary_query_failure_preserves_automatic_profile(self):
        module = load()
        with tempfile.TemporaryDirectory() as directory, \
             mock.patch.object(module, 'RUNTIME', Path(directory)), \
             mock.patch.object(module, 'game_active', side_effect=[True, RuntimeError('Bus unavailable'), False]), \
             mock.patch.object(module, 'AutomaticGamingSession') as automatic:
            automatic.return_value.stop.return_value = ''
            controller = module.GamingController()
            self.assertTrue(controller.update(False)['automatic'])
            status = controller.update(False)
            self.assertTrue(status['automatic'])
            self.assertEqual(status['error'], 'Bus unavailable')
            self.assertFalse(controller.update(False)['automatic'])

    def test_automatic_shutdown_restores_animations(self):
        module = load()
        with tempfile.TemporaryDirectory() as directory, \
             mock.patch.object(module, 'RUNTIME', Path(directory)), \
             mock.patch.object(module, 'game_active', return_value=True), \
             mock.patch.object(module, 'AutomaticGamingSession') as automatic:
            automatic.return_value.stop.return_value = ''
            controller = module.GamingController()
            controller.update(False)
            self.assertEqual(controller.stop(), '')
            automatic.return_value.stop.assert_called_once()

    def test_failed_registration_restores_animation_and_power(self):
        module = load()
        library = mock.Mock()
        library.real_gamemode_request_start.return_value = -1
        with mock.patch.object(module, 'animation_state', return_value=True), \
             mock.patch.object(module, 'set_animations') as animations, \
             mock.patch.object(module, 'run', return_value=mock.Mock(returncode=0)) as run, \
             mock.patch.object(module.ctypes, 'CDLL', return_value=library):
            session = module.GamingSession()
            with self.assertRaises(RuntimeError):
                session.start()
            self.assertEqual(animations.call_args_list, [mock.call(False), mock.call(True)])
            self.assertEqual([call.args[1:] for call in run.call_args_list], [('--game-start', 'session'), ('--game-end', 'session')])
            library.real_gamemode_request_end.assert_not_called()

    def test_successful_session_restores_both_prior_animation_states(self):
        for previous in (True, False):
            module = load()
            library = mock.Mock()
            library.real_gamemode_request_start.return_value = 0
            library.real_gamemode_request_end.return_value = 0
            library.real_gamemode_query_status.return_value = 2
            with mock.patch.object(module, 'animation_state', return_value=previous), \
                 mock.patch.object(module, 'set_animations') as animations, \
                 mock.patch.object(module, 'run', return_value=mock.Mock(returncode=0)), \
                 mock.patch.object(module.ctypes, 'CDLL', return_value=library):
                session = module.GamingSession()
                session.start()
                session.stop()
                session.stop()
                self.assertEqual(animations.call_args_list, [mock.call(False), mock.call(previous)])
                library.real_gamemode_request_end.assert_called_once()

    def test_session_power_requests_use_separate_owner(self):
        module = load()
        library = mock.Mock()
        library.real_gamemode_request_start.return_value = 0
        library.real_gamemode_request_end.return_value = 0
        library.real_gamemode_query_status.side_effect = [2, 0]
        with mock.patch.object(module, 'animation_state', return_value=True), \
             mock.patch.object(module, 'set_animations'), \
             mock.patch.object(module, 'run', return_value=mock.Mock(returncode=0)) as run, \
             mock.patch.object(module.ctypes, 'CDLL', return_value=library):
            session = module.GamingSession()
            session.start()
            session.stop()
            self.assertEqual([call.args[1:] for call in run.call_args_list],
                             [('--game-start', 'session'), ('--game-end', 'session')])

    def test_configuration_reload_cannot_enable_animation_during_gaming(self):
        module = load()
        session = module.GamingSession()
        session.library = mock.Mock()
        session.library.real_gamemode_query_status.return_value = 2
        with mock.patch.object(module, 'animation_state', return_value=True), \
             mock.patch.object(module, 'set_animations') as animations:
            session.maintain()
            animations.assert_called_once_with(False)

    def test_library_failure_restores_animation_without_claiming_power(self):
        module = load()
        with mock.patch.object(module, 'animation_state', return_value=True), \
             mock.patch.object(module, 'set_animations') as animations, \
             mock.patch.object(module, 'run') as run, \
             mock.patch.object(module.ctypes, 'CDLL', side_effect=OSError('GameMode is unavailable')):
            with self.assertRaises(OSError):
                module.GamingSession().start()
            self.assertEqual(animations.call_args_list, [mock.call(False), mock.call(True)])
            run.assert_not_called()


class SteamDetectionTests(unittest.TestCase):
    def test_game_environment_detected_but_launcher_and_other_users_ignored(self):
        module = load(detection=True)
        with tempfile.TemporaryDirectory() as directory, mock.patch.object(module, 'PROC', Path(directory)):
            process = Path(directory) / '123'
            process.mkdir()
            environment = process / 'environ'
            for content, expected in [(b'SteamAppId=0\0', False), (b'PATH=/usr/bin\0', False),
                                      (b'SteamAppId=12345\0', True), (b'SteamGameId=98765\0', True), (b'SteamAppId=0\0SteamGameId=98765\0', True)]:
                environment.write_bytes(content)
                self.assertEqual(module.steam_game_active(), expected)
            with mock.patch.object(module.os, 'getuid', return_value=-1):
                self.assertFalse(module.steam_game_active())
            environment.unlink()
            self.assertFalse(module.steam_game_active())

    def test_steam_game_owns_registration_and_releases_without_feedback(self):
        module = load()
        with tempfile.TemporaryDirectory() as directory, \
             mock.patch.object(module, 'RUNTIME', Path(directory)), \
             mock.patch.object(module, 'game_active', side_effect=[False, False, False]), \
             mock.patch.object(module, 'steam_game_active', side_effect=[False, True, False]), \
             mock.patch.object(module, 'GamingSession') as session:
            session.return_value.stop.return_value = ''
            controller = module.GamingController()
            self.assertFalse(controller.update(False)['active'])
            self.assertTrue(controller.update(False)['automatic'])
            self.assertFalse(controller.update(False)['active'])
            session.return_value.start.assert_called_once()
            session.return_value.stop.assert_called_once()
            self.assertEqual([call.args[-1] for call in module.run.call_args_list], ['0', '2', '0'])

    def test_steam_ending_keeps_external_gamemode_session_active(self):
        module = load()
        with tempfile.TemporaryDirectory() as directory, \
             mock.patch.object(module, 'RUNTIME', Path(directory)), \
             mock.patch.object(module, 'game_active', side_effect=[False, True, False]), \
             mock.patch.object(module, 'steam_game_active', side_effect=[True, False, False]), \
             mock.patch.object(module, 'GamingSession') as steam, \
             mock.patch.object(module, 'AutomaticGamingSession') as automatic:
            steam.return_value.stop.return_value = automatic.return_value.stop.return_value = ''
            controller = module.GamingController()
            self.assertTrue(controller.update(False)['automatic'])
            self.assertTrue(controller.update(False)['automatic'])
            steam.return_value.stop.assert_called_once()
            automatic.return_value.start.assert_called_once()
            self.assertFalse(controller.update(False)['active'])

    def test_own_registration_is_excluded_from_external_detection(self):
        module = load()
        library = mock.Mock()
        library.real_gamemode_query_status.return_value = 2
        with mock.patch.object(module.ctypes, 'CDLL', return_value=library):
            for clients, expected in [([[os.getpid(), '/self']], False),
                                      ([[os.getpid(), '/self'], [os.getpid() + 1, '/external']], True)]:
                module.run.return_value = mock.Mock(returncode=0, stdout=json.dumps({'data': [clients]}))
                self.assertEqual(module.game_active(), expected)


class LauncherRegistrationTests(unittest.TestCase):
    def test_registered_launcher_resolves_unregistered_game_in_same_app_scope(self):
        module = load()
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            scopes = {
                120: ("user.slice/user-1000.slice/app.slice/app-game.scope", "120\n125\n"),
                130: ("user.slice/user-1000.slice/session-3.scope", "130\n131\n"),
            }
            for pid, (scope, members) in scopes.items():
                process = root / "proc" / str(pid)
                group = root / "cgroup" / scope
                process.mkdir(parents=True)
                group.mkdir(parents=True)
                (process / "cgroup").write_text(f"0::/{scope}\n")
                (group / "cgroup.procs").write_text(members)
            with mock.patch.object(module, 'PROC', root / "proc"), \
                 mock.patch.object(module, 'CGROUP', root / "cgroup"):
                self.assertEqual(module.game_window_pids([120, 130, 150]), [120, 125, 130, 150])

    def test_launcher_clients_hold_gaming_until_final_registration_exits(self):
        module = load()
        library = mock.Mock()
        library.real_gamemode_query_status.return_value = 1
        clients = [[2432, '/wrapper'], [2520, '/container']]
        with tempfile.TemporaryDirectory() as directory, \
             mock.patch.object(module, 'RUNTIME', Path(directory)), \
             mock.patch.object(module.ctypes, 'CDLL', return_value=library), \
             mock.patch.object(module, 'AutomaticGamingSession') as automatic:
            automatic.return_value.stop.return_value = ''
            controller = module.GamingController()
            for remaining, active in [(clients, True), (clients[1:], True), ([], False)]:
                module.run.return_value = mock.Mock(returncode=0, stdout=json.dumps({'data': [remaining]}))
                self.assertEqual(controller.update(False)['active'], active)
            automatic.return_value.start.assert_called_once()
            automatic.return_value.stop.assert_called_once()
            reconciles = [call.args[-1] for call in module.run.call_args_list
                          if '--game-reconcile' in call.args]
            self.assertEqual(reconciles, ['1', '0'])

    def test_failed_client_query_preserves_session(self):
        module = load()
        library = mock.Mock()
        library.real_gamemode_query_status.return_value = 1
        with mock.patch.object(module.ctypes, 'CDLL', return_value=library):
            module.run.return_value = mock.Mock(returncode=1)
            with self.assertRaisesRegex(RuntimeError, 'external GameMode clients'):
                module.game_active()
