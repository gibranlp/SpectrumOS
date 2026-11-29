import argparse
import json
import os
from pathlib import Path
import subprocess
import tempfile
import time

parser=argparse.ArgumentParser()
parser.add_argument('--questline-test',required=True)
args=parser.parse_args()
with tempfile.TemporaryDirectory(prefix='questline-stash-download-') as tmp:
 root=Path(tmp);binary=root/'xdg-open';log=root/'opened.jsonl'
 binary.write_text('#!/usr/bin/env python3\nimport os,sys,json\nwith open(os.environ["STASH_DOWNLOAD_TEST_LOG"],"a") as output: output.write(json.dumps(sys.argv[1:])+"\\n")\n')
 binary.chmod(0o755)
 env={**os.environ,'PATH':str(root)+os.pathsep+os.environ['PATH'],'STASH_BINARY':str(root/'missing-stash'),'SPECTRUM_STASH_PLAYER':'1','STASH_DOWNLOAD_TEST_LOG':str(log)}
 subprocess.run([str(Path(args.questline_test).resolve()),'missing_stash_shows_github_download_and_opens_the_verified_link','--ignored','--nocapture'],env=env,check=True,timeout=15)
 deadline=time.monotonic()+3
 calls=[]
 while time.monotonic()<deadline:
  if log.exists():calls=[json.loads(line) for line in log.read_text().splitlines()]
  if len(calls)>=4:break
  time.sleep(.03)
 download=['https://github.com/gibranlp/stash/releases/latest/download/stash-linux-x86_64']
 releases=['https://github.com/gibranlp/stash/releases/latest']
 assert calls.count(download)==3 and calls.count(releases)==1,calls
 print('PASS: missing-install prompt renders; Enter, d, and mouse open the verified direct download; g opens official releases; no real browser or download started')
