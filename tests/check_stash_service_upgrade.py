import argparse
import fcntl
import json
import os
from pathlib import Path
import pty
import select
import signal
import socket
import struct
import subprocess
import tempfile
import termios
import time
import wave

parser=argparse.ArgumentParser()
parser.add_argument('--stash',required=True)
parser.add_argument('--legacy-stash',required=True)
args=parser.parse_args()
binary=Path(args.stash).resolve();legacy=Path(args.legacy_stash).resolve()
with tempfile.TemporaryDirectory(prefix='stash-upgrade-') as tmp:
 root=Path(tmp)
 for name in ('home','config/stash','cache','data','state','runtime','music'):(root/name).mkdir(parents=True,mode=0o700)
 track=root/'music/Fixture.wav'
 with wave.open(str(track),'wb') as output:
  output.setnchannels(1);output.setsampwidth(2);output.setframerate(8000);output.writeframes(b'\0\0'*8000*30)
 (root/'config/stash/config.json').write_text(json.dumps({'music_folders':[str(root/'music')],'default_volume':17,'theme':'default','show_hidden':False,'auto_resume':False,'auto_mount':False,'auto_update':False,'download_album_art':False,'embed_album_art':False}))
 env={**os.environ,'HOME':str(root/'home'),'XDG_CONFIG_HOME':str(root/'config'),'XDG_CACHE_HOME':str(root/'cache'),'XDG_DATA_HOME':str(root/'data'),'XDG_STATE_HOME':str(root/'state'),'XDG_RUNTIME_DIR':str(root/'runtime'),'TERM':'xterm-256color','TERM_PROGRAM':''}
 env.pop('KITTY_WINDOW_ID',None)
 def request(value):
  with socket.socket(socket.AF_UNIX) as connection:
   connection.settimeout(2);connection.connect(str(root/'runtime/stash-player.sock'));connection.sendall((json.dumps(value)+'\n').encode());return json.loads(connection.makefile().readline())
 def wait_for(predicate):
  deadline=time.monotonic()+8
  while time.monotonic()<deadline:
   try:
    value=predicate()
    if value:return value
   except (OSError,ValueError):pass
   time.sleep(.05)
  raise AssertionError('Stash upgrade fixture timed out')
 def stop(pid):
  try:os.kill(pid,signal.SIGTERM)
  except ProcessLookupError:pass
  with (root/'runtime/stash-player.lock').open('a') as lock:
   def unlocked():
    try:fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB);fcntl.flock(lock,fcntl.LOCK_UN);return True
    except BlockingIOError:return False
   wait_for(unlocked)
 pids=[];old=None;ui=None
 try:
  old=subprocess.Popen([str(legacy),'--service'],stdin=subprocess.DEVNULL,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,env=env,cwd=tmp,start_new_session=True);pids.append(old.pid)
  wait_for(lambda:request({'action':'snapshot'}).get('pid')==old.pid)
  assert request({'action':'state'}).get('error')=='Unknown Stash request'
  master,slave=pty.openpty();fcntl.ioctl(slave,termios.TIOCSWINSZ,struct.pack('HHHH',30,120,0,0))
  ui=subprocess.Popen([str(binary)],stdin=slave,stdout=slave,stderr=slave,env=env,cwd=tmp,start_new_session=True);os.close(slave)
  try:
   deadline=time.monotonic()+10;output=b''
   while time.monotonic()<deadline and b'Path:' not in output:
    if select.select([master],[],[],.05)[0]:
     try:output+=os.read(master,65536)
     except OSError:break
    if ui.poll() is not None:break
   assert b'Path:' in output,'Full UI did not open after refreshing the old stopped service'
   current=wait_for(lambda:request({'action':'state'}))
   pids.append(current['pid'])
   assert current['pid']!=old.pid and current['status']=='Stopped' and current['protocol']==2
   wait_for(lambda:request({'action':'state'})['volume']==17)
   os.write(master,b'q');ui.wait(timeout=5);assert ui.returncode==0
   assert request({'action':'state'})['pid']==current['pid']
  finally:os.close(master)
  old.wait(timeout=5)
  stop(current['pid']);pids.remove(current['pid'])
  old=subprocess.Popen([str(legacy),'--service'],stdin=subprocess.DEVNULL,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,env=env,cwd=tmp,start_new_session=True);pids.append(old.pid)
  wait_for(lambda:request({'action':'snapshot'}).get('pid')==old.pid)
  request({'action':'play','path':str(track)})
  wait_for(lambda:request({'action':'snapshot'})['status']=='Playing')
  blocked=subprocess.run([str(binary)],stdin=subprocess.DEVNULL,capture_output=True,text=True,env=env,cwd=tmp,timeout=8)
  assert blocked.returncode!=0 and 'older Stash' in blocked.stderr and str(old.pid) in blocked.stderr,blocked.stderr
  assert 'Unknown Stash request' not in blocked.stderr
  assert request({'action':'snapshot'})['pid']==old.pid and request({'action':'snapshot'})['status']=='Playing'
  print('PASS: old stopped service upgrades automatically with volume preserved and full UI; an old playing service remains untouched and produces an actionable message before terminal setup')
 finally:
  if ui and ui.poll() is None:ui.terminate();ui.wait(timeout=5)
  for pid in pids:
   try:os.kill(pid,signal.SIGTERM)
   except ProcessLookupError:pass
  if old:
   try:old.wait(timeout=5)
   except subprocess.TimeoutExpired:old.kill();old.wait()
