import sys,tempfile,json,os,stat
from pathlib import Path
sys.path.insert(0,str(Path(__file__).parent/'CodexBar.app/Contents/Resources'))
from manager import *
import rpc, localenv

with tempfile.TemporaryDirectory() as td:
    r=Path(td);home=r/'codex';home.mkdir();(home/'model-catalogs').mkdir()
    c=Core(home,r/'support')
    c.path.write_text('''# User config
model = "gpt-official"
model_provider = "openai"
model_reasoning_effort = "high"
[desktop]
detail = true
[model_providers.aicodewith]
name = "ACW"
base_url = "https://api.example.test/v1"
env_key = "OPENAI_API_KEY"
model_catalog_url = "http://127.0.0.1:51187/aicodewith.json"
[model_providers.deepseek]
name = "DS"
base_url = "https://api.example.test"
env_key = "DEEPSEEK_API_KEY"
request_max_retries = 6
[profiles.deepseek]
model = "deepseek-flash"
model_provider = "deepseek"
[profiles.aicodewith]
model = "gpt-custom"
model_provider = "aicodewith"
[plugins.test]
enabled = true
''')
    orig=c.path.read_bytes()
    env_orig=b'# local test\r\nOPENAI_API_KEY="fake-existing"\r\nDEEPSEEK_API_KEY=old-fake-key\r\nOTHER=unchanged\r\n'
    c.env_path.write_bytes(env_orig)
    for pid,models in [('aicodewith',['gpt-custom']),('deepseek',['deepseek-flash','deepseek-pro'])]:
        (home/'model-catalogs'/f'{pid}.json').write_text(json.dumps({'models':[{'slug':m,'visibility':'list'} for m in models]}))
    old,d=c.read();op=c.pref('openai',d);c.savepref('openai',op)
    p=c.pref('deepseek',d);assert p['catalog_mode']=='local';assert p['model']=='deepseek-flash'
    c.commit(*c.switch_plan('deepseek',p,old));_,d=c.read()
    assert d['model_provider']=='deepseek' and 'deepseek.json' in d['model_catalog_json']
    assert d['model_providers']['deepseek']['request_max_retries']==6 and d['plugins']==load(orig)['plugins']
    assert c.env_path.read_bytes()==env_orig
    c.commit(*c.switch_plan('openai',op));_,d=c.read();assert 'model_catalog_json' not in d and d['model']=='gpt-official'
    assert c.pref('aicodewith',d)['catalog_mode']=='local'
    secret='fake-new-token-$-#-spaces'
    pid=new_id('New Provider',c.entries(d));assert pid=='new-provider'
    pref=catalog_pref('','new-model','',home)
    table=build_provider(pid,{},dict(name='New Provider',base_url='https://api.example.test/v1',pref=pref),localenv.generated_name(pid))
    assert set(table)=={'name','base_url','env_key','wire_api'}
    cur,d=c.read();ep=(localenv.read(c.env_path),localenv.plan(localenv.read(c.env_path),table['env_key'],secret))
    c.commit(*c.save_plan(pid,table,pref,cur),ep)
    assert c.read()[1]['model_providers'][pid]==table
    assert secret not in c.path.read_text() and secret in c.env_path.read_text()
    assert stat.S_IMODE(c.env_path.stat().st_mode)==0o600 and c.env_path.read_bytes().startswith(env_orig)
    # Secret-only update still writes the local file; unrelated entries remain unchanged.
    before=c.path.read_bytes();e=localenv.read(c.env_path);ep=(e,localenv.plan(e,table['env_key'],'fake-rotated'))
    c.commit(before,before,ep);assert 'fake-rotated' in c.env_path.read_text() and secret not in c.env_path.read_text() and c.path.read_bytes()==before
    c.savepref(pid,pref);assert 'fake-rotated' not in c.pref_path.read_text()
    c.commit(*c.switch_plan(pid,pref));assert c.read()[1]['model']=='new-model'
    c.commit(*c.undo_plan());assert c.read()[1]['model_provider']=='openai'
    c.commit(*c.delete_plan(pid,c.read()[0]));assert pid not in c.read()[1]['model_providers']
    # Shared and reserved variables are never overwritten by newly entered API Keys.
    assert localenv.variable_for('aicodewith',d['model_providers']['aicodewith'],d['model_providers'],True)!='OPENAI_API_KEY'
    assert localenv.variable_for('x',{'env_key':'CODEX_CUSTOM_KEY'},{},True).startswith('CB_')
    assert localenv.variable_for('x',{'env_key':'SHARED'},{'y':{'env_key':'SHARED'}},True)!='SHARED'
    assert localenv.variable_for('deepseek',{'env_key':'DEEPSEEK_API_KEY'},{},True)=='DEEPSEEK_API_KEY'
    # Migrate prior auth only on an intentional save; preserve unrelated capabilities.
    prev={'auth':{'command':'legacy-helper'},'experimental_bearer_token':'fake','future_option':'keep'}
    t=build_provider('old',prev,dict(name='Old',base_url='https://api.example.test',pref=pref),'OLD_API_KEY')
    assert t['env_key']=='OLD_API_KEY' and 'auth' not in t and 'experimental_bearer_token' not in t and t['future_option']=='keep'
    def reject(fn):
        before=c.path.read_bytes();e=localenv.read(c.env_path)
        try:fn()
        except (ValueError,tomllib.TOMLDecodeError):pass
        else:raise AssertionError('Expected failure')
        assert c.path.read_bytes()==before and localenv.read(c.env_path)==e
    cur,d=c.read();plan=c.switch_plan('deepseek',p,cur);c.path.write_bytes(cur+b'\n# external edit\n')
    reject(lambda:c.commit(*plan));reject(c.undo_plan)
    reject(lambda:c.switch_plan('deepseek',dict(p,model='gpt-official')))
    reject(lambda:localenv.plan(b'X=one\nX=two\n','X','x'))
    reject(lambda:localenv.plan(b'X="multi\nline"\n','NEW','x'))
    reject(lambda:localenv.plan(b'','NEW',"bad'key"))
    cur,d=c.read();e=localenv.read(c.env_path);ep=(e,localenv.plan(e,'OTHER','fake-new'));c.env_path.write_bytes(e+b'\nANOTHER=test\n')
    reject(lambda:c.commit(cur,cur,ep))
    # Roll back secret change if config write fails after env write (simulated).
    import manager
    cur,d=c.read();oldenv=localenv.read(c.env_path)
    ep=(oldenv,localenv.plan(oldenv,'OTHER','fake-new'))
    orig_write=manager.write_atomic
    def fail(path,*args,**kw):
        if path==c.path:raise OSError('test write failure')
        return orig_write(path,*args,**kw)
    manager.write_atomic=fail
    try:
        try:c.commit(cur,rewrite(cur,{'model':'new-model'}),ep)
        except OSError:pass
        else:raise AssertionError
        assert localenv.read(c.env_path)==oldenv and c.path.read_bytes()==cur
    finally:manager.write_atomic=orig_write
    assert localenv.plan(None,'ONLY','new')==b"ONLY='new'\n"
    assert localenv.has_key(b"export ONLY='abc' # comment\n",'ONLY')
    # Explicit config home is detected by the RPC process; no secret argv.
    fake=r/'fake-codex'
    fake.write_text('''#!/usr/bin/env python3
import json,sys,os
assert sys.argv[1:]==["app-server"]
for line in sys.stdin:
 x=json.loads(line)
 if x.get("method")=="initialize": result={}
 elif x.get("method")=="model/list":
  assert x["params"]["modelProvider"]=="deepseek"
  result={"data":[{"model":"deepseek-flash"}],"nextCursor":None}
 else:continue
 print(json.dumps({"id":x["id"],"result":result}),flush=True)
''')
    fake.chmod(0o700);assert rpc.models(str(fake),home,'deepseek')[0]['model']=='deepseek-flash'
    print('PASS: simple form config, per-provider environment keys, permission 0600, secret-only update, shared-variable protection, conflict detection, rollback, model catalogs, mock RPC')
