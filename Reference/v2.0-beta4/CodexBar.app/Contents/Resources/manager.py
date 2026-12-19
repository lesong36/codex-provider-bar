"""CodexBar configuration core: no network or platform dependencies."""
import copy, datetime, fcntl, hashlib, json, os, re, tempfile, time, tomllib
from pathlib import Path
from urllib.parse import urlsplit
import localenv,discovery

BUILTINS={'openai':'OpenAI','ollama':'Ollama','lmstudio':'LM Studio','amazon-bedrock':'Amazon Bedrock','amazon-bedrock-runtime':'Amazon Bedrock Runtime','gcp':'Google Vertex AI'}
ID=re.compile(r'^[a-zA-Z0-9_-]{1,64}$')
ENV=re.compile(r'^[A-Za-z_][A-Za-z0-9_]*$')
AUTH_FIELDS=('env_key','experimental_bearer_token','requires_openai_auth','auth','gateway_oauth')
GLOBAL=('model_provider','model','model_catalog_json','model_reasoning_effort')
def require(ok,msg):
    if not ok:raise ValueError(msg)
def sha(b):return hashlib.sha256(b).hexdigest()
def load(data):return tomllib.loads(data.decode('utf-8'))
def encode(v):
    if isinstance(v,str):return json.dumps(v,ensure_ascii=False)
    if isinstance(v,bool):return 'true' if v else 'false'
    if isinstance(v,(int,float)):return str(v).lower()
    if isinstance(v,list):return '['+', '.join(encode(x) for x in v)+']'
    if isinstance(v,dict):return '{ '+', '.join(encode(k)+' = '+encode(x) for k,x in v.items())+' }'
    if isinstance(v,(datetime.date,datetime.datetime,datetime.time)):return v.isoformat()
    raise ValueError('存在无法保留的 TOML 值。')
def header_path(line):
    if not re.match(r'^\s*\[',line):return None
    try:d=tomllib.loads(line+'\n')
    except Exception:return None
    path=[]
    while isinstance(d,dict) and len(d)==1:
        k,d=next(iter(d.items()));path.append(k)
    return tuple(path) if path and d=={} else None
def rewrite(old,globals=None,provider_id=None,provider_table=None):
    """Replace only the indicated top-level scalars or one provider's table.
    Reparse and compare every remaining TOML value before writing.
    """
    globals=globals or {}
    original=load(old)
    expected=copy.deepcopy(original)
    lines=old.decode().splitlines(keepends=True)
    # Root scalar entries are always before the first table. Validation below
    # rejects unusual/multiline constructs rather than guessing their range.
    cut=next((i for i,l in enumerate(lines) if re.match(r'^\s*\[',l)),len(lines))
    head=lines[:cut];tail=lines[cut:]
    for k,v in globals.items():
        require(k in GLOBAL,'Unsupported root edit')
        pat=re.compile(r'^\s*(?:'+re.escape(k)+r'|"'+re.escape(k)+r'"|\''+re.escape(k)+r'\')\s*=')
        head=[l for l in head if not pat.match(l)]
        if v is None:expected.pop(k,None)
        else:expected[k]=v;head.insert(0,k+' = '+encode(v)+'\n')
    if provider_id is not None:
        require(ID.fullmatch(provider_id) and provider_id not in BUILTINS,'供应商 ID 不合法或为系统保留。')
        p=expected.setdefault('model_providers',{})
        if provider_table is None:
            p.pop(provider_id,None)
            if not p:expected.pop('model_providers',None)
        else:p[provider_id]=provider_table
        keep=[];skip=False
        for line in tail:
            if re.match(r'^\s*\[',line):
                path=header_path(line)
                skip=bool(path and path[:2]==('model_providers',provider_id))
            if not skip:keep.append(line)
        tail=keep
        if provider_table is not None:
            # Preserve unknown nested values using inline tables; never strip
            # other provider definitions or unrelated settings.
            tail+=['\n[model_providers.'+provider_id+']\n']
            tail += [encode(k)+' = '+encode(v)+'\n' for k,v in provider_table.items()]
    result=''.join(head+tail).encode()
    require(load(result)==expected,'配置使用了特殊 TOML 写法，无法安全修改。原文件保持不变。')
    return result

def url_ok(s,allow_blank=False):
    if not s and allow_blank:return True
    try:
        p=urlsplit(s)
        return bool(p.hostname and p.scheme in ('http','https') and not p.username and not p.password and not p.fragment and not p.query)
    except ValueError:return False
def secure_endpoint(s):
    p=urlsplit(s)
    return p.scheme=='https' or p.hostname in ('localhost','127.0.0.1','::1')
def validate_catalog(path,model=None):
    path=Path(path).expanduser()
    require(path.is_file(),'找不到模型清单文件')
    require(path.stat().st_size<=20*1024*1024,'模型清单过大')
    d=json.loads(path.read_text())
    require(isinstance(d,dict) and isinstance(d.get('models'),list),'需要 Codex 原生 JSON 清单（models 数组）')
    models=[x['slug'] for x in d['models'] if isinstance(x,dict) and isinstance(x.get('slug'),str) and x.get('visibility','list')=='list']
    require(models,'清单没有可见模型')
    require(not model or model in models,'默认模型不在该清单中。')
    return list(dict.fromkeys(models))
def validate_pref(pref,model_required=True):
    mode=pref.get('catalog_mode','auto');model=pref.get('model','').strip()
    require(not pref.get('catalog_conflict'),'当前全局清单可能来自其他供应商，请在管理界面确认并重新设置。')
    require(mode in ('auto','local','url'),'Invalid catalog mode')
    require(not model_required or model,'请选择或填写默认模型。')
    require(not model or ('\n' not in model and '\r' not in model),'模型 ID 不合法')
    if mode=='local':validate_catalog(pref.get('catalog_path',''),model or None)
    if mode=='url':require(url_ok(pref.get('catalog_url','')),'请输入有效模型清单 URL')
    return model

def build_provider(pid,existing,fields,env_name):
    require(ID.fullmatch(pid) and pid not in BUILTINS,'供应商 ID 不合法或为系统保留。')
    t=copy.deepcopy(existing or {})
    name=fields['name'].strip();url=fields['base_url'].strip()
    require(name,'请输入供应商名称。')
    require(url_ok(url),'请输入有效的 HTTP(S) Base URL，不含凭证或查询参数。')
    require(secure_endpoint(url),'带凭证的远程地址必须使用 HTTPS。')
    require(isinstance(env_name,str) and ENV.fullmatch(env_name),'请输入 API Key，以生成局部环境变量。')
    # Only env_key is managed. Preserve unrelated provider capabilities already configured elsewhere.
    for k in AUTH_FIELDS:t.pop(k,None)
    t.update(name=name,base_url=url,wire_api='responses',env_key=env_name)
    pref=fields['pref'];validate_pref(pref,False)
    if pref['catalog_mode']=='url':t['model_catalog_url']=pref['catalog_url']
    else:t.pop('model_catalog_url',None)
    return t

def new_id(name,tables):
    slug=re.sub(r'[^a-z0-9_-]+','-',name.lower()).strip('-_')[:48]
    if not slug:slug='provider-'+sha(name.encode())[:8]
    if slug in BUILTINS:slug+='-custom'
    base=slug;n=2
    while slug in tables:slug=base+'-'+str(n);n+=1
    return slug

def catalog_pref(text,model,effort,home):
    text=text.strip()
    p={'model':model.strip(),'effort':effort,'catalog_mode':'auto','catalog_url':'','catalog_path':''}
    if text.startswith(('https://','http://')):p.update(catalog_mode='url',catalog_url=text)
    elif text:
        path=Path(text).expanduser()
        if not path.is_absolute():path=Path(home)/path
        p.update(catalog_mode='local',catalog_path=str(path.absolute()))
    return p

def env_only(table):
    return bool(table.get('env_key')) and not any(table.get(k) for k in AUTH_FIELDS if k!='env_key')

class Core:
    def __init__(self,home,appdir):
        self.home=Path(home).expanduser().absolute();self.appdir=Path(appdir).expanduser().absolute()
        self.path=self.home/'config.toml'
        self.env_path=self.home/'.env'
        self.pref_path=self.appdir/'settings.json'
    def read(self):
        require(not self.path.is_symlink(),'config.toml 是符号链接，请选择真实配置目录。')
        require(self.path.is_file(),'未找到 config.toml，请先配置 Codex 或选择正确目录。')
        data=self.path.read_bytes();return data,load(data)
    def prefs(self):
        if not self.pref_path.exists():return {}
        d=json.loads(self.pref_path.read_text())
        require(isinstance(d,dict),'无法读取 CodexBar 偏好')
        return d
    def pref_key(self,pid):return str(self.home)+'|'+pid
    def savepref(self,pid,pref):
        d=self.prefs()
        _,cfg=self.read()
        safe={k:pref[k] for k in ('model','effort','catalog_mode','catalog_url','catalog_path','model_source_url','available_path') if k in pref}
        safe['observed_catalog_url']=cfg.get('model_providers',{}).get(pid,{}).get('model_catalog_url')
        d[self.pref_key(pid)]=safe
        self.appdir.mkdir(parents=True,exist_ok=True,mode=0o700)
        write_atomic(self.pref_path,json.dumps(d,ensure_ascii=False,indent=2).encode())
    def entries(self,d):
        p={'openai':{'name':'OpenAI（内置）'}}
        p.update(d.get('model_providers',{}))
        active=d.get('model_provider','openai')
        if active not in p:p[active]={'name':BUILTINS.get(active,active)}
        return p
    def pref(self,pid,d):
        p=copy.deepcopy(self.prefs().get(self.pref_key(pid),{}))
        t=d.get('model_providers',{}).get(pid,{})
        if not p:
            legacy=d.get('profiles',{}).get(pid,{})
            if legacy.get('model_provider')==pid:
                p['model']=legacy.get('model','');p['effort']=legacy.get('model_reasoning_effort','')
                if legacy.get('model_catalog_json'):p.update(catalog_mode='local',catalog_path=legacy['model_catalog_json'])
            local=self.home/'model-catalogs'/(pid+'.json')
            if not p.get('catalog_path') and pid not in BUILTINS and ID.fullmatch(pid) and local.is_file():
                p.update(catalog_mode='local',catalog_path=str(local))
            if not p.get('catalog_mode') and t.get('model_catalog_url'):
                p.update(catalog_mode='url',catalog_url=t['model_catalog_url'])
        current_url=t.get('model_catalog_url')
        if 'observed_catalog_url' in p and p['observed_catalog_url']!=current_url:
            p.update(catalog_mode='url' if current_url else 'auto',catalog_url=current_url or '')
        if d.get('model_provider','openai')==pid:
            p['model']=d.get('model','');p['effort']=d.get('model_reasoning_effort','')
            if d.get('model_catalog_json'):
                path=d['model_catalog_json']
                p.update(catalog_mode='local',catalog_path=path)
                owners=[k.split('|',1)[1] for k,v in self.prefs().items()
                        if k.startswith(str(self.home)+'|') and isinstance(v,dict) and v.get('catalog_mode')=='local' and v.get('catalog_path')==path]
                if owners and pid not in owners:p['catalog_conflict']=True
            elif t.get('model_catalog_url'):p.update(catalog_mode='url',catalog_url=t['model_catalog_url'])
            else:p['catalog_mode']='auto'
        p.setdefault('catalog_mode','auto');p.setdefault('model','');p.setdefault('effort','')
        p.setdefault('catalog_path','');p.setdefault('catalog_url',t.get('model_catalog_url',''))
        if (pid not in BUILTINS and ID.fullmatch(pid) and p['catalog_mode']=='url'
            and p['catalog_url']=='http://127.0.0.1:51187/'+pid+'.json'):
            fallback=self.home/'model-catalogs'/(pid+'.json')
            if fallback.is_file():p.update(catalog_mode='local',catalog_path=str(fallback))
        if pid=='openai' and p.get('catalog_conflict'):p.update(model='',effort='',catalog_mode='auto',catalog_conflict=False)
        return p
    def switch_plan(self,pid,pref,old=None,table=None):
        if pid=='openai':pref={**pref,'catalog_mode':'auto','catalog_conflict':False}
        current,d=self.read()
        require(old is None or old==current,'Codex 配置已在别处修改，请重新加载。')
        require('profile' not in d,'存在旧版全局 profile，请迁移或在 Codex 中处理后重试。')
        require(pid in self.entries(d) or table is not None or pid in BUILTINS,'供应商未配置')
        model=validate_pref(pref,pid!='openai')
        effort=pref.get('effort','')
        g={'model_provider':pid,'model':model or None,'model_reasoning_effort':effort or None,
           'model_catalog_json':str(Path(pref['catalog_path']).expanduser().absolute()) if pref['catalog_mode']=='local' else None}
        if pid not in BUILTINS:
            if table is None:table=copy.deepcopy(d['model_providers'][pid])
            if pref['catalog_mode']=='url':table['model_catalog_url']=pref['catalog_url']
            else:table.pop('model_catalog_url',None)
            return current,rewrite(current,g,pid,table)
        require(pref['catalog_mode']!='url','内置供应商远程目录使用 Codex 自己的发现机制。')
        return current,rewrite(current,g)
    def save_plan(self,pid,table,pref,old):
        cur,d=self.read();require(old==cur,'Codex 配置已在别处修改，请重新加载。')
        active=d.get('model_provider','openai')==pid
        # Saving the active provider updates its scoped model and catalog together.
        if active:return self.switch_plan(pid,pref,old,table)
        return cur,rewrite(cur,provider_id=pid,provider_table=table)
    def delete_plan(self,pid,old):
        cur,d=self.read();require(cur==old,'配置已修改，请重新加载。')
        require(pid!=d.get('model_provider','openai'),'请先切换到其他供应商。')
        require(pid in d.get('model_providers',{}),'供应商不存在')
        return cur,rewrite(cur,provider_id=pid,provider_table=None)
    def commit(self,old,new,env_plan=None):
        load(new);require(self.read()[0]==old,'配置已修改，请重新加载。')
        if new==old and env_plan is None:return
        backup=self.home/'provider-switch-backups'
        require(not backup.is_symlink(),'不安全的备份目录。')
        backup.mkdir(mode=0o700,exist_ok=True)
        with (backup/'.lock').open('a') as lock:
            fcntl.flock(lock,fcntl.LOCK_EX)
            require(self.read()[0]==old,'配置已修改，请重新加载。')
            if env_plan is not None:
                require(localenv.read(self.env_path)==env_plan[0],'局部环境文件已修改，请重新加载。')
                localenv.apply(self.env_path,*env_plan)
            try:
                if new!=old:
                    with (backup/(str(time.time_ns())+'-'+sha(new)+'.toml')).open('xb') as b:
                        os.fchmod(b.fileno(),0o600);b.write(old);b.flush();os.fsync(b.fileno())
                    write_atomic(self.path,new,old)
            except Exception:
                if env_plan is not None and env_plan[0]!=env_plan[1]:localenv.restore(self.env_path,*env_plan)
                raise
    def undo_plan(self):
        cur,d=self.read();files=sorted((self.home/'provider-switch-backups').glob('*.toml'))
        require(files and not files[-1].is_symlink(),'没有可撤销的配置备份。')
        require(files[-1].stem.endswith('-'+sha(cur)),'配置已经变化，不能自动撤销。')
        return cur,files[-1].read_bytes()

def write_atomic(path,data,expected=None):
    require(not path.is_symlink(),'不允许覆盖符号链接。')
    with tempfile.NamedTemporaryFile(dir=path.parent,delete=False) as f:
        tmp=Path(f.name);os.fchmod(f.fileno(),0o600);f.write(data);f.flush();os.fsync(f.fileno())
    try:
        require(expected is None or path.read_bytes()==expected,'配置已修改，请重新加载。')
        os.replace(tmp,path)
    finally:tmp.unlink(missing_ok=True)

def catalog_bytes_path(home,pid,items,chosen,default):
    require(ID.fullmatch(pid) and pid not in BUILTINS,'Invalid provider')
    data=json.dumps(discovery.make_catalog(items,chosen,default),ensure_ascii=False,indent=2).encode()
    folder=Path(home)/'model-catalogs'/'codexbar'/pid
    return folder/(sha(data)+'.json'),data

def install_catalog(path,data):
    # Content-addressed files are immutable, so rollback can still use the previous file.
    path=Path(path)
    for p in (path,path.parent,path.parent.parent,path.parent.parent.parent):
        require(not p.is_symlink(),'模型清单目录存在符号链接。')
    path.parent.mkdir(parents=True,exist_ok=True,mode=0o700)
    if path.exists():require(path.read_bytes()==data,'已有模型清单内容异常。')
    else:write_atomic(path,data)

def available_bytes_path(home,pid,items):
    require(ID.fullmatch(pid) and pid not in BUILTINS,'Invalid provider')
    data=json.dumps(items,ensure_ascii=False,indent=2).encode()
    require(len(data)<=discovery.MAX_BYTES,'模型缓存体积过大。')
    folder=Path(home)/'model-catalogs'/'codexbar'/pid
    return folder/('available-'+sha(data)+'.json'),data

def load_available(path):
    if not path:return []
    try:
        path=Path(path)
        if not path.is_file() or path.stat().st_size>discovery.MAX_BYTES:return []
        arr=json.loads(path.read_text())
        if not isinstance(arr,list) or not all(isinstance(m,dict) and discovery.valid_id(m.get('id')) for m in arr):return []
        return arr
    except (OSError,ValueError):return []
