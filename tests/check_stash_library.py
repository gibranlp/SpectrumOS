import argparse,os,subprocess,tempfile,json,socket,time,wave,signal,pty,select,stat,fcntl,termios,struct
from pathlib import Path

def exchange(root,request):
    with socket.socket(socket.AF_UNIX,socket.SOCK_STREAM) as connection:
        connection.settimeout(2)
        connection.connect(str(root/'runtime/stash-player.sock'))
        connection.sendall((json.dumps(request)+'\n').encode())
        data=b''
        while not data.endswith(b'\n'):data+=connection.recv(65536)
        return json.loads(data)

parser=argparse.ArgumentParser()
parser.add_argument('--stash',required=True)
parser.add_argument('--questline-test',required=True)
args=parser.parse_args()

with tempfile.TemporaryDirectory() as tmp:
    root=Path(tmp)
    for directory in ('home','config/stash','cache','data','state','runtime','Music With Spaces'):(root/directory).mkdir(parents=True,mode=0o700)
    music=root/'Music With Spaces'
    for name in ('First Song','Second Song'):
        with wave.open(str(music/(name+'.wav')),'wb') as output:
            output.setnchannels(1);output.setsampwidth(2);output.setframerate(8000);output.writeframes(b'\0\0'*8000*30)
    (root/'config/stash/config.json').write_text(json.dumps({'music_folders':[str(music)],'default_volume':0,'theme':'default','show_hidden':False,'auto_resume':False,'auto_mount':False,'auto_update':False,'download_album_art':False,'embed_album_art':False}))
    binary=Path(args.stash).resolve()
    env={**os.environ,'HOME':str(root/'home'),'XDG_CONFIG_HOME':str(root/'config'),'XDG_CACHE_HOME':str(root/'cache'),'XDG_DATA_HOME':str(root/'data'),'XDG_STATE_HOME':str(root/'state'),'XDG_RUNTIME_DIR':str(root/'runtime'),'STASH_BINARY':str(binary),'SPECTRUM_STASH_PLAYER':'1','TERM':'xterm-256color'}
    engines=[]
    try:
        test=Path(args.questline_test).resolve()
        subprocess.run([str(test),'library_starts_a_background_engine_and_plays_without_another_window','--ignored','--nocapture'],env=env,cwd=tmp,check=True,timeout=30)
        state=exchange(root,{'action':'snapshot'})
        pid=state['pid'];engines.append(pid)
        assert state['total']==2 and state['status']=='Paused',state
        assert stat.S_IMODE((root/'runtime/stash-player.sock').stat().st_mode)==0o600
        assert exchange(root,{'action':'snapshot','query':'Second'})['total']==1
        invalid=exchange(root,{'action':'play','path':'/etc/passwd'})
        assert 'error' in invalid
        missing=exchange(root,{'action':'add_folder','path':'/does/not/exist'})
        assert 'does not exist' in missing['error']
        assert exchange(root,{'action':'snapshot'})['pid']==pid
        duplicate=subprocess.run([str(binary),'--service'],env=env,capture_output=True,timeout=5)
        assert duplicate.returncode==0
        assert exchange(root,{'action':'snapshot'})['pid']==pid
        def wait_for(predicate, master, timeout=5):
            deadline=time.monotonic()+timeout
            while time.monotonic()<deadline:
                if select.select([master],[],[],.02)[0]:os.read(master,65536)
                if predicate():return
            raise AssertionError('Full Stash frontend did not update the shared engine')

        for arguments in ([],['--client']):
            exchange(root,{'action':'play','path':state['tracks'][0]['path']})
            time.sleep(.2)
            exchange(root,{'action':'pause'})
            master,slave=pty.openpty()
            fcntl.ioctl(slave,termios.TIOCSWINSZ,struct.pack("HHHH",30,120,0,0))
            client=subprocess.Popen([str(binary),*arguments],stdin=slave,stdout=slave,stderr=slave,env=env,cwd=music,start_new_session=True)
            os.close(slave)
            try:
                deadline=time.monotonic()+5;output=b''
                while time.monotonic()<deadline and b'Path:' not in output:
                    assert client.poll() is None,output[-1000:]
                    if select.select([master],[],[],.1)[0]:output+=os.read(master,65536)
                assert b'Path:' in output and b'Shared Player' not in output,output[-1000:]
                assert exchange(root,{'action':'state'})['pid']==pid
                assert subprocess.check_output(['playerctl','-l'],env=env,text=True).splitlines()==['stash']
                exchange(root,{'action':'pause'})
                wait_for(lambda:exchange(root,{'action':'state'})['status']=='Paused',master)
                os.write(master,b'2')
                time.sleep(.2)
                os.write(master,b'p')
                wait_for(lambda:exchange(root,{'action':'state'})['status']=='Playing',master)
                os.write(master,b'+')
                wait_for(lambda:exchange(root,{'action':'state'})['volume']>0,master)
                before=exchange(root,{'action':'state'})['current_path']
                os.write(master,b'n')
                wait_for(lambda:exchange(root,{'action':'state'})['current_path']!=before,master)
                shared=exchange(root,{'action':'state','include_queue':True})
                assert len(shared['queue'])==2,shared
                os.write(master,b'q');client.wait(timeout=5)
                assert client.returncode==0
                assert exchange(root,{'action':'snapshot'})['pid']==pid
            finally:
                if client.poll() is None:client.terminate();client.wait(timeout=5)
                os.close(master)
        print('PASS: Questline auto-starts Stash without a terminal, browses and plays the library, pauses, and opens the full native UI for both direct and --client launches with shared playback, queue, and one MPRIS player')
    finally:
        try:
            pid=exchange(root,{'action':'snapshot'})['pid']
            if pid not in engines:engines.append(pid)
        except Exception:pass
        for pid in engines:
            try:os.kill(pid,signal.SIGTERM)
            except ProcessLookupError:pass
