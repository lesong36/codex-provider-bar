"""Only explicit model-list requests. No inference turns or credentials printed."""
import json, os, queue, subprocess, threading, time
from pathlib import Path
def cli_for(path=None):
    opts=[]
    if path:opts.extend([Path(path)/'Contents/Resources/codex-cli/bin/codex',Path(path)/'Contents/Resources/codex'])
    for app in ('ChatGPT.app','Codex.app'):
        for parent in (Path('/Applications'),Path.home()/'Applications'):
            opts.extend([parent/app/'Contents/Resources/codex-cli/bin/codex',parent/app/'Contents/Resources/codex'])
    opts.extend(map(Path,['/opt/homebrew/bin/codex','/usr/local/bin/codex']))
    return next((str(p) for p in opts if p.is_file() and os.access(p,os.X_OK)),None)
def models(cli,home,provider,timeout=20):
    if not cli:raise ValueError('未找到支持 app-server 的 Codex 程序。')
    proc=subprocess.Popen([cli,'app-server'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,
                          text=True,cwd=home,env=dict(os.environ,CODEX_HOME=str(home)))
    q=queue.Queue()
    def read():
        try:
            for line in proc.stdout:
                try:q.put(json.loads(line))
                except ValueError:pass
        finally:q.put(None)
    threading.Thread(target=read,daemon=True).start()
    end=time.monotonic()+timeout
    def rpc(id,method,params):
        obj={'method':method,'params':params}
        if id is not None:obj['id']=id
        proc.stdin.write(json.dumps(obj)+'\n');proc.stdin.flush()
        if id is None:return
        while True:
            remaining=end-time.monotonic()
            if remaining<=0:raise ValueError('Codex 模型发现超时。')
            try:r=q.get(timeout=remaining)
            except queue.Empty:raise ValueError('Codex 模型发现超时。')
            if r is None:raise ValueError('Codex app-server 已退出。')
            if isinstance(r,dict) and r.get('id')==id:
                if 'error' in r:raise ValueError('Codex 拒绝模型发现，请检查配置、认证或版本。')
                return r.get('result',{})
    try:
        rpc(1,'initialize',{'clientInfo':{'name':'codexbar','title':'CodexBar','version':'2.0'},'capabilities':{'experimentalApi':True}})
        rpc(None,'initialized',{})
        result=[];cursor=None
        for i in range(2,52):
            params={'modelProvider':provider,'includeHidden':False,'limit':50}
            if cursor:params['cursor']=cursor
            r=rpc(i,'model/list',params)
            for m in r.get('data',[]):
                if isinstance(m,dict) and isinstance(m.get('model') or m.get('id'),str) and not m.get('hidden',False):
                    result.append({'model':m.get('model') or m['id'],'default':bool(m.get('isDefault')),'effort':m.get('defaultReasoningEffort','')})
            cursor=r.get('nextCursor')
            if not cursor:return result
        raise ValueError('模型清单分页过多。')
    finally:
        if proc.poll() is None:
            proc.terminate()
            try:proc.wait(timeout=2)
            except subprocess.TimeoutExpired:proc.kill();proc.wait()
        proc.stdin.close();proc.stdout.close()
