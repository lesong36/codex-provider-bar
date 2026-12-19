import sys,tempfile,json,threading
from pathlib import Path
from http.server import HTTPServer,BaseHTTPRequestHandler
sys.path.insert(0,str(Path(__file__).parent/'CodexBar.app/Contents/Resources'))
from manager import *
import discovery,localenv

plain={'data':[{'id':'model-a'},{'id':'model-b'},{'id':'model-a'},{'id':'model-c'}]}
items=discovery.parse(plain);assert [m['id'] for m in items]==['model-a','model-b','model-c']
native=discovery.parse({'models':[{'slug':'model-b','display_name':'B','visibility':'list','context_window':64000,'supported_reasoning_levels':[]},{'slug':'hidden','visibility':'hide'}]})
items=discovery.merge_metadata(items,native)
c=discovery.make_catalog(items,['model-b','model-c'],'model-c')
assert [m['slug'] for m in c['models']]==['model-c','model-b']
assert c['models'][1]['context_window']==64000
assert 'context_window' not in c['models'][0] and c['models'][0]['supported_reasoning_levels']==[]
for bad in ({'data':[]},{'data':[{'id':'test'}],'has_more':True},{'error':{}}):
 try:discovery.parse(bad)
 except ValueError:pass
 else:raise AssertionError
try:discovery.make_catalog(items,['model-b'],'model-c')
except ValueError:pass
else:raise AssertionError
assert localenv.get_key(b"CB_A='literal-$# string'\n",'CB_A')=='literal-$# string'
assert localenv.get_key(b'CB_A="abc" # comment\n','CB_A')=='abc'
assert localenv.get_key(b'CB_A="$OTHER"\n','CB_A') is None
assert localenv.get_key(b'CB_A=abc\n','CB_A')=='abc'

# Exact-host normalization, preserving unknown vendor routes and rejecting credentials.
for alias in ('','/v1/','/chatgpt/v1','/v1/responses','/chatgpt/v1/models'):
 assert discovery.normalize_base('https://api.aicodewith.ai'+alias)=='https://api.aicodewith.ai/v1'
 assert discovery.models_url('https://api.aicodewith.ai'+alias)=='https://api.aicodewith.ai/v1/models'
assert discovery.normalize_base('https://api.aicodewith.ai.evil.test/chatgpt/v1')=='https://api.aicodewith.ai.evil.test/chatgpt/v1'
assert discovery.models_url('https://example.test/custom/v1')=='https://example.test/custom/v1/models'
assert discovery.normalize_base('https://api.aicodewith.ai/custom/v1')=='https://api.aicodewith.ai/custom/v1'
for invalid in ('https://api.aicodewith.ai@evil.test/v1','https://api.aicodewith.ai/v1?key=test'):
 try:discovery.models_url(invalid)
 except ValueError:pass
 else:raise AssertionError
seen=[]
class Fake(BaseHTTPRequestHandler):
 def do_GET(self):
  seen.append((self.path,self.headers.get('Authorization')))
  if self.path=='/bad/models':
   self.send_response(400);self.end_headers();self.wfile.write(json.dumps({'error':{'message':'Wrong endpoint for fake-test-key and sk-acw-fake-example'}}).encode());return
  if self.path=='/redirect/models':
   self.send_response(302);self.send_header('Location','/other/models');self.end_headers();return
  if self.headers.get('Authorization')!='Bearer fake-test-key':
   self.send_response(401);self.end_headers();return
  self.send_response(200);self.send_header('Content-Type','application/json');self.end_headers();self.wfile.write(json.dumps(plain).encode())
 def log_message(self,*a):pass
server=HTTPServer(('127.0.0.1',0),Fake);threading.Thread(target=server.serve_forever,daemon=True).start()
try:
 base='http://127.0.0.1:'+str(server.server_port)+'/v1'
 assert discovery.fetch(base,'fake-test-key')[1]['id']=='model-b'
 try:discovery.fetch(base,'invalid')
 except ValueError as e:assert '401' in str(e)
 else:raise AssertionError
 before=len(seen)
 try:discovery.fetch(base.replace('/v1','/redirect'),'fake-test-key')
 except ValueError:pass
 else:raise AssertionError
 assert len(seen)==before+1
 assert seen[0]==('/v1/models','Bearer fake-test-key')
 try:discovery.fetch(base.replace('/v1','/bad'),'fake-test-key')
 except ValueError as e:
  assert '400' in str(e) and '/bad/models' in str(e) and 'Wrong endpoint' in str(e)
  assert 'fake-test-key' not in str(e) and 'sk-acw-fake-example' not in str(e)
 else:raise AssertionError
finally:server.shutdown();server.server_close()
with tempfile.TemporaryDirectory() as td:
 r=Path(td);home=r/'codex';home.mkdir();app=r/'support';core=Core(home,app)
 core.path.write_text('model_provider="openai"\nmodel="gpt-official"\n')
 old,d=core.read();op=core.pref('openai',d);core.savepref('openai',op)
 selected=['model-a','model-c'];default='model-c'
 path,data=catalog_bytes_path(home,'test',items,selected,default);install_catalog(path,data)
 avail,blob=available_bytes_path(home,'test',items);install_catalog(avail,blob)
 assert len(load_available(avail))==3
 pref=dict(model=default,effort='',catalog_mode='local',catalog_path=str(path),catalog_url='',model_source_url='https://example.test/v1',available_path=str(avail))
 table=build_provider('test',{},dict(name='Test',base_url=pref['model_source_url'],pref=pref),'TEST_API_KEY')
 core.commit(*core.switch_plan('test',pref,old,table))
 core.savepref('test',pref)
 cur,d=core.read();assert d['model_catalog_json']==str(path) and d['model']=='model-c'
 assert validate_catalog(path)==['model-c','model-a']
 newpath,newdata=catalog_bytes_path(home,'test',items,['model-b'],'model-b')
 install_catalog(newpath,newdata)
 assert path!=newpath and path.read_bytes()==data
 core.commit(*core.switch_plan('test',dict(pref,model='model-b',catalog_path=str(newpath)),cur))
 assert core.read()[1]['model_catalog_json']==str(newpath)
 core.commit(*core.undo_plan());assert core.read()[1]['model_catalog_json']==str(path)
 core.commit(*core.switch_plan('openai',op));assert 'model_catalog_json' not in core.read()[1]
 core.commit(*core.switch_plan('openai',dict(op,model='')));assert 'model' not in core.read()[1]
 print('PASS: GET /models, bearer auth, no redirect, empty/pagination/error handling, native metadata, selected-only catalog, immutable rollback, automatic OpenAI selection')
