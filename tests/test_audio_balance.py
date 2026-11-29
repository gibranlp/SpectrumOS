import importlib.machinery
import importlib.util
import json
from pathlib import Path
import subprocess
import unittest
from unittest.mock import patch

loader = importlib.machinery.SourceFileLoader('audio_balance_adapter', str(Path(__file__).resolve().parents[1] / 'scripts/control-adapter'))
spec = importlib.util.spec_from_loader(loader.name, loader)
AUDIO = importlib.util.module_from_spec(spec)
loader.exec_module(AUDIO)


def device(names, values):
    return {'name':'fixture', 'channel_map':','.join(names), 'volume':dict(zip(names, ({'value':value} for value in values)))}


class AudioBalanceTests(unittest.TestCase):
    def apply(self, row, operation, setting, kind='sink'):
        replies = [subprocess.CompletedProcess([],0,json.dumps([row]),''), subprocess.CompletedProcess([],0,'','')]
        with patch.object(AUDIO,'run',side_effect=replies) as run:
            AUDIO.audio_level(kind,'fixture',operation,str(setting))
            return run.call_args.args[0]

    def test_device_state_reports_supported_balance_and_peak_volume(self):
        output=device(['front-left','front-right'],[26214,52429])
        output.update(index=1,description='Output')
        output['volume']['front-left']['value_percent']='40%'
        output['volume']['front-right']['value_percent']='80%'
        source=device(['mono'],[32768])
        source.update(name='mic',index=2,description='Input')
        source['volume']['mono']['value_percent']='50%'
        responses=[json.dumps([output]),json.dumps([source]),'fixture','mic','[]','[]']
        with patch.object(AUDIO,'run',side_effect=[subprocess.CompletedProcess([],0,text,'') for text in responses]):
            state=AUDIO.audio_state()
        self.assertTrue(state['sinks'][0]['balance_supported'])
        self.assertEqual(state['sinks'][0]['balance_percent'],50)
        self.assertEqual(state['sinks'][0]['volume_percent'],80)
        self.assertEqual(state['volume'],'80%')
        self.assertFalse(state['sources'][0]['balance_supported'])

    def test_stereo_balance_attenuates_one_side_and_center_restores_it(self):
        row=device(['front-left','front-right'],[40000,40000])
        self.assertEqual(self.apply(row,'balance',50),('pactl','set-sink-volume','fixture','20000','40000'))
        self.assertEqual(self.apply(row,'balance',-100,'source'),('pactl','set-source-volume','fixture','40000','0'))
        row=device(['front-left','front-right'],[40000,0])
        self.assertEqual(self.apply(row,'balance',0)[-2:],('40000','40000'))

    def test_volume_preserves_balance_channel_order_and_mute_is_untouched(self):
        row=device(['front-right','front-left'],[65536,32768])
        row['mute']=True
        self.assertEqual(self.apply(row,'volume',50)[-2:],('32768','16384'))
        self.assertEqual(AUDIO.balance_info(row),(True,50))

    def test_surround_keeps_center_and_lfe_and_relative_levels_on_each_side(self):
        row=device(['front-left','front-right','rear-left','rear-right','front-center','lfe'],[40000,40000,20000,20000,30000,10000])
        self.assertEqual(self.apply(row,'balance',-50)[-6:],('40000','20000','20000','10000','30000','10000'))

    def test_mono_and_missing_devices_are_rejected_without_writes(self):
        row=device(['mono'],[40000])
        self.assertEqual(AUDIO.balance_info(row),(False,0))
        for rows in ([row],[]):
            with patch.object(AUDIO,'run',return_value=subprocess.CompletedProcess([],0,json.dumps(rows),'')) as run:
                with self.assertRaises(ValueError):AUDIO.audio_level('source','fixture','balance','10')
                self.assertEqual(run.call_count,1)

    def test_zero_volume_balance_never_creates_audio(self):
        row=device(['front-left','front-right'],[0,0])
        self.assertEqual(self.apply(row,'balance',100)[-2:],('0','0'))

    def test_validation_and_backend_failure(self):
        for kind,operation,value in [('bad','balance','0'),('sink','bad','0'),('sink','balance','101'),('sink','balance','nan'),('sink','volume','-1')]:
            with patch.object(AUDIO,'run') as run:
                with self.assertRaises(ValueError):AUDIO.audio_level(kind,'fixture',operation,value)
                run.assert_not_called()
        with patch.object(AUDIO,'run',return_value=subprocess.CompletedProcess([],1,'','Device disappeared')):
            with self.assertRaisesRegex(ValueError,'Device disappeared'):AUDIO.audio_level('sink','fixture','balance','0')

    def test_default_output_resolves_before_reading_channel_levels(self):
        row=device(['front-left','front-right'],[40000,20000])
        replies=[subprocess.CompletedProcess([],0,'fixture\n',''),subprocess.CompletedProcess([],0,json.dumps([row]),''),subprocess.CompletedProcess([],0,'','')]
        with patch.object(AUDIO,'run',side_effect=replies) as run:
            AUDIO.audio_level('sink','@DEFAULT_SINK@','volume','50')
            self.assertEqual(run.call_args.args[0],('pactl','set-sink-volume','fixture','32768','16384'))
