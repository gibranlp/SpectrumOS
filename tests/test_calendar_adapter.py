from contextlib import contextmanager
from datetime import date
import json
import os
from pathlib import Path
import runpy
import tempfile
import unittest
from unittest.mock import patch
from urllib.parse import parse_qs, urlsplit
from zoneinfo import ZoneInfo

ROOT=Path(__file__).resolve().parents[1]


class CalendarAdapterTests(unittest.TestCase):
    def setUp(self):
        self.api=runpy.run_path(str(ROOT/'scripts/calendar-adapter'))
        self.ECal,_,self.ICal,_,_=self.api['libraries']()
        self.temp=tempfile.TemporaryDirectory()
        self.environment=patch.dict(os.environ,XDG_CONFIG_HOME=self.temp.name,TZ='America/Cancun')
        self.environment.start()
        self.source=dict(uid='source',name='Work',color='#88aaee')

    def tearDown(self):
        self.environment.stop();self.temp.cleanup()

    def expand(self,body,month='2026-11',zone='America/Cancun'):
        component=self.ICal.Component.new_from_string('BEGIN:VEVENT\r\nUID:fixture\r\nSUMMARY:Appointment\r\n'+body.replace('\n','\r\n')+'\r\nEND:VEVENT\r\n')
        first,last=self.api['month_range'](month)
        start=self.ICal.Time.new_from_string(first.strftime('%Y%m%d')+'T000000Z')
        end=self.ICal.Time.new_from_string(last.strftime('%Y%m%d')+'T000000Z')
        rows=[]
        def collect(component,a,b,*_):
            rows.extend(self.api['event_rows'](component,a,b,self.source,first,last,ZoneInfo(zone),self.ICal));return True
        default=self.ICal.Timezone.get_builtin_timezone(zone)
        self.ECal.recur_generate_instances_sync(component,start,end,collect,None,
            lambda tzid,*_:self.ICal.Timezone.get_builtin_timezone_from_tzid(tzid) or self.ICal.Timezone.get_builtin_timezone(tzid),None,default,None)
        return rows

    def test_utc_event_uses_local_day_and_time(self):
        rows=self.expand('DTSTART:20261125T020000Z\nDTEND:20261125T030000Z')
        self.assertEqual([(r['date'],r['start_text'],r['end_text']) for r in rows],[('2026-11-24','21:00','22:00')])
        self.assertFalse(rows[0]['all_day'])

    def test_all_day_exclusive_end_and_month_clipping(self):
        rows=self.expand('DTSTART;VALUE=DATE:20261030\nDTEND;VALUE=DATE:20261103')
        self.assertEqual([r['date'] for r in rows],['2026-11-01','2026-11-02'])
        self.assertTrue(all(r['all_day'] for r in rows))

    def test_overnight_and_midnight_end(self):
        rows=self.expand('DTSTART:20261125T040000Z\nDTEND:20261125T060000Z')
        self.assertEqual([r['date'] for r in rows],['2026-11-24','2026-11-25'])
        self.assertEqual(rows[0]['end_text'],'24:00')
        self.assertEqual(rows[1]['start_text'],'00:00')
        rows=self.expand('DTSTART:20261125T040000Z\nDTEND:20261125T050000Z')
        self.assertEqual([r['date'] for r in rows],['2026-11-24'])

    def test_recurring_event_excludes_exdate_and_has_unique_occurrence_ids(self):
        rows=self.expand('DTSTART:20261124T140000Z\nDTEND:20261124T150000Z\nRRULE:FREQ=DAILY;COUNT=3\nEXDATE:20261125T140000Z')
        self.assertEqual([r['date'] for r in rows],['2026-11-24','2026-11-26'])
        self.assertEqual(len({r['id'] for r in rows}),2)
        self.assertEqual(rows[1]['recurrence_id'],'20261126T140000Z')

    def test_dst_recurrence_keeps_wall_clock_time(self):
        rows=self.expand('DTSTART;TZID=America/New_York:20261101T090000\nDTEND;TZID=America/New_York:20261101T100000\nRRULE:FREQ=DAILY;COUNT=2',zone='America/New_York')
        self.assertEqual([r['start_text'] for r in rows],['09:00','09:00'])

    def test_floating_event_uses_local_timezone(self):
        rows=self.expand('DTSTART:20261124T090000\nDTEND:20261124T100000')
        self.assertEqual(rows[0]['start_text'],'09:00')
        self.assertTrue(rows[0]['start'].endswith('-05:00'))

    def test_cancelled_event_is_excluded(self):
        self.assertEqual(self.expand('DTSTART:20261124T140000Z\nDTEND:20261124T150000Z\nSTATUS:CANCELLED'),[])

    def test_open_uri_escapes_identity_without_injecting_query_fields(self):
        uri=self.api['event_uri']('source & x','uid?next=evil','20261124T140000Z')
        self.assertEqual(urlsplit(uri).scheme,'calendar')
        self.assertEqual(parse_qs(urlsplit(uri).query),{'source-uid':['source & x'],'comp-uid':['uid?next=evil'],'comp-rid':['20261124T140000Z']})
        with self.assertRaises(ValueError):self.api['event_uri']('source','bad\nuid')

    def test_selection_writes_only_private_spectrum_settings(self):
        known=[self.source,dict(uid='other',name='Other')]
        self.api['select_source']('source',False,known)
        self.api['select_source']('other',True,known)
        self.assertEqual(self.api['read_settings'](),{'source':False,'other':True})
        self.assertEqual(self.api['settings_path']().stat().st_mode&0o077,0)
        for uid,value in [('unknown',True),('source',1)]:
            with self.assertRaises(ValueError):self.api['select_source'](uid,value,known)

    def test_snapshot_tolerates_one_unavailable_calendar(self):
        sources=[dict(self.source,selected=True),dict(uid='bad',name='Offline',color='#aa8855',selected=True)]
        def worker(action,payload):
            if action=='sources':return dict(ok=True,calendars=sources)
            if payload['uid']=='bad':raise ValueError('calendar_unavailable')
            return dict(ok=True,events=[],limited=False)
        with patch.dict(self.api['snapshot'].__globals__,worker=worker):
            result=self.api['snapshot'](dict(month='2026-11'))
        self.assertTrue(result['available'])
        self.assertEqual(result['errors'],['bad'])
        self.assertEqual(len(result['calendars']),2)

    def test_unavailable_registry_does_not_raise_or_require_questline(self):
        def worker(*_):raise ValueError('calendar_unavailable')
        with patch.dict(self.api['snapshot'].__globals__,worker=worker):
            self.assertFalse(self.api['snapshot'](dict(month='2026-11'))['available'])

    def test_month_range_validation_and_leap_year(self):
        self.assertEqual(self.api['month_range']('2028-02'),(date(2028,2,1),date(2028,3,1)))
        for value in ['2026-13','2026-01;bad','1800-01',None]:
            with self.assertRaises(ValueError):self.api['month_range'](value)

    def test_color_validation(self):
        self.assertEqual(self.api['source_color']('#12abcdff','id'),'#12abcd')
        self.assertRegex(self.api['source_color']('white;bad','id'),r'^#[0-9a-f]{6}$')
