import ctypes as C,os,json,subprocess,time,sys,threading,queue
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
from manager import *
import localenv,rpc,discovery
# Native AppKit via the Objective-C runtime. Use explicit argument types on arm64.
P=C.c_void_p; N=C.c_long; B=C.c_bool; S=C.c_char_p
class NSSize(C.Structure):
    _fields_=[('width',C.c_double),('height',C.c_double)]
def fn(lib,name,out,*args):
    return C.CFUNCTYPE(out,*args)((name,lib))
def send(obj,name,*args,out=P):
    return fn(lib,'objc_msgSend',out,P,P,*(k for k,v in args))(obj,sel(name.encode()),*(v for k,v in args))
def cls(name):return lookup(name.encode())
def string(s):return send(cls('NSString'),'stringWithUTF8String:',(S,s.encode()))
def make(name):return send(send(cls(name),'alloc'),'init')
def void(obj,name,*args):send(obj,name,*args,out=None)
def alert(title,msg,buttons=('好',)):
    a=make('NSAlert')
    void(a,'setMessageText:',(P,string(title)))
    void(a,'setInformativeText:',(P,string(msg)))
    for s in buttons:send(a,'addButtonWithTitle:',(P,string(s)))
    void(app,'activateIgnoringOtherApps:',(B,True))
    result=send(a,'runModal',out=N)
    void(a,'release')
    return result==1000
class NSPoint(C.Structure):_fields_=[('x',C.c_double),('y',C.c_double)]
class NSRect(C.Structure):_fields_=[('origin',NSPoint),('size',NSSize)]
def rect(x,y,w,h):return NSRect(NSPoint(x,y),NSSize(w,h))
def sget(obj,selector='stringValue'):
    p=send(obj,selector)
    return (send(p,'UTF8String',out=S) or b'').decode() if p else ''
def setstr(obj,txt):void(obj,'setStringValue:',(P,string(str(txt))))
def place(obj,x,y,w,h):
    void(obj,'setFrame:',(NSRect,rect(x,y,w,h)));void(view,'addSubview:',(P,obj));void(obj,'release');return obj
def label(text,x,y,w,h=22,size=12,bold=False):
    o=send(send(cls('NSTextField'),'alloc'),'init')
    void(o,'setEditable:',(B,False));void(o,'setSelectable:',(B,False));void(o,'setBezeled:',(B,False));void(o,'setDrawsBackground:',(B,False));setstr(o,text)
    font=send(cls('NSFont'),'boldSystemFontOfSize:' if bold else 'systemFontOfSize:',(C.c_double,size));void(o,'setFont:',(P,font))
    return place(o,x,y,w,h)
def entry(key,value,x,y,w,h=25,secret=False):
    o=make('NSSecureTextField' if secret else 'NSTextField');setstr(o,value);fields[key]=place(o,x,y,w,h);return o
def button_at(title,tag,x,y,w=100):
    o=make('NSButton');void(o,'setTitle:',(P,string(title)));void(o,'setBezelStyle:',(N,1));void(o,'setTarget:',(P,handler));void(o,'setAction:',(P,sel(b'chosen:')));void(o,'setTag:',(N,tag))
    return place(o,x,y,w,28)
def popup(key,items,index,x,y,w):
    o=send(send(cls('NSPopUpButton'),'alloc'),'initWithFrame:pullsDown:',(NSRect,rect(x,y,w,28)),(B,False))
    for s in items:void(o,'addItemWithTitle:',(P,string(s)))
    void(o,'selectItemAtIndex:',(N,max(0,index)));fields[key]=place(o,x,y,w,28);return o
def pick(key):return send(fields[key],'indexOfSelectedItem',out=N)
def check_at(key,title,val,x,y,w):
    o=make('NSButton');void(o,'setButtonType:',(N,3));void(o,'setTitle:',(P,string(title)));void(o,'setState:',(N,1 if val else 0));fields[key]=place(o,x,y,w,24)
def value(key):return sget(fields[key]).strip()
def enable(key,state):void(fields[key],'setEnabled:',(B,state))
def add_menu(text,tag=0,checked=False):
    item=send(send(cls('NSMenuItem'),'alloc'),'initWithTitle:action:keyEquivalent:',(P,string(text)),(P,sel(b'chosen:') if tag else None),(P,string('')))
    if tag:void(item,'setTarget:',(P,handler));void(item,'setTag:',(N,tag))
    if checked:void(item,'setState:',(N,1))
    void(menu,'addItem:',(P,item));void(item,'release')
def sep():void(menu,'addItem:',(P,send(cls('NSMenuItem'),'separatorItem')))
APPDIR=Path.home()/'Library/Application Support/CodexBar'
APPDIR.mkdir(mode=0o700,parents=True,exist_ok=True)
homefile=APPDIR/'location.json'
def detect():
    if homefile.is_file():
        try:return Path(json.loads(homefile.read_text())['codex_home'])
        except Exception:pass
    if os.environ.get('CODEX_HOME'):return Path(os.environ['CODEX_HOME']).expanduser()
    try:
        p=subprocess.run(['/bin/launchctl','getenv','CODEX_HOME'],capture_output=True,text=True,timeout=3)
        if p.returncode==0 and p.stdout.strip():return Path(p.stdout.strip()).expanduser()
    except Exception:pass
    return Path.home()/'.codex'
core=Core(detect(),APPDIR)
window=None;view=None;fields={};selected=None;snapshot=None;menu_ids=[];edit_ids=[]
busy=False;new_mode=False;editor_dirty_baseline=None
env_snapshot=None;editor_pref={}
model_items=[];chosen=[];models_source_url="";models_key_marker="";models_loaded=False
def display(t,pid):return str(t.get('name') or BUILTINS.get(pid,pid))
def refresh():
    global menu_ids
    void(menu,'removeAllItems')
    try:
        _,d=core.read();entries=core.entries(d);active=d.get('model_provider','openai');name=display(entries[active],active)
        label_short={'openai':'GPT','aicodewith':'ACW','deepseek':'DS'}.get(active,active[:8])
        void(status_button,'setTitle:',(P,string(label_short)));void(status_button,'setToolTip:',(P,string(name+' · '+str(d.get('model','自动')))))
        add_menu('当前本地默认模型 · '+str(d.get('model','自动')));sep()
        menu_ids=list(entries)
        for i,pid in enumerate(menu_ids):add_menu(display(entries[pid],pid),1000+i,pid==active)
    except Exception:
        void(status_button,'setTitle:',(P,string('…')));add_menu('未找到可读的 Codex 配置')
    sep();add_menu('管理供应商…',10);add_menu('打开 Codex',13);sep();add_menu('选择配置目录…',11);add_menu('撤销配置修改…',12);add_menu('退出 CodexBar',14)
def choose_path(directory=False):
    p=send(cls('NSOpenPanel'),'openPanel');void(p,'setCanChooseDirectories:',(B,directory));void(p,'setCanChooseFiles:',(B,not directory));void(p,'setAllowsMultipleSelection:',(B,False))
    void(app,'activateIgnoringOtherApps:',(B,True))
    if send(p,'runModal',out=N)==1:return sget(send(p,'URL'),'path')
def choose_home():
    global core,selected,new_mode
    path=choose_path(True)
    if path:
        c=Core(path,APPDIR);c.read();write_atomic(homefile,json.dumps({'codex_home':path}).encode());core=c;selected=None;new_mode=False;refresh();show()
def desktop_paths():
    res=[]
    apps=send(send(cls('NSWorkspace'),'sharedWorkspace'),'runningApplications')
    for i in range(send(apps,'count',out=N)):
        a=send(apps,'objectAtIndex:',(N,i));b=sget(a,'bundleIdentifier')
        url=send(a,'bundleURL')
        if url and (b in ('com.openai.chat','com.openai.codex') or Path(sget(url,'path')).name in ('ChatGPT.app','Codex.app')):
            res.append((a,sget(url,'path')))
    return res
def launch(path=None):
    if not path:
        opts=[Path('/Applications')/n for n in ('ChatGPT.app','Codex.app')]+[Path.home()/'Applications'/n for n in ('ChatGPT.app','Codex.app')]
        path=next((str(p) for p in opts if p.is_dir()),None)
    if not path or subprocess.call(['/usr/bin/open',path])!=0:alert('未打开 Codex','请从应用程序文件夹启动实际使用的 Codex 客户端。')
def commit(plan,description,env_plan=None):
    old,new=plan
    if old==new and env_plan is None:return True
    # Do not quit the host while the user may have active work. Ask only when committing.
    apps=desktop_paths()
    if apps:
        if not alert(description,'Codex/ChatGPT 正在运行。保存工作后，可正常退出、更新本地配置并重开。现有对话可能仍沿用原模型。',('更新并重开','取消')):return False
        if len(apps)>1:raise ValueError('同时检测到多个 Codex/ChatGPT 客户端，请手动关闭后再保存。')
        a,path=apps[0]
        void(a,'retain')
        try:
            if not send(a,'terminate',out=B):raise ValueError('客户端未接受退出请求。')
            for _ in range(100):
                if send(a,'isTerminated',out=B):break
                time.sleep(.12)
            else:raise ValueError('客户端仍在运行，未强制关闭，配置未修改。')
            try:
                require(core.read()[0]==old,"配置已经变化，请重新加载。")
                core.commit(old,new,env_plan)
            finally:launch(path)
        finally:void(a,'release')
    else:
        require(core.read()[0]==old,"配置已经变化，请重新加载。")
        core.commit(old,new,env_plan)
    refresh();return True
def status_line(msg):setstr(fields['message'],msg)
def show():
    global window,view,fields,snapshot,selected,edit_ids,new_mode,editor_dirty_baseline,env_snapshot,editor_pref,model_items,chosen,models_source_url,models_key_marker,models_loaded
    if not window:
        window=send(send(cls('NSWindow'),'alloc'),'initWithContentRect:styleMask:backing:defer:',(NSRect,rect(0,0,650,440)),(N,1|2|4),(N,2),(B,False))
        void(window,'setTitle:',(P,string('CodexBar')));void(window,'setReleasedWhenClosed:',(B,False));void(window,'center')
    try:
        snapshot,d=core.read();entries=core.entries(d);env_snapshot=localenv.read(core.env_path)
    except Exception:
        alert('配置目录不可读','请选择有效的 Codex 用户配置目录，确认 config.toml 与 .env 可读。')
        return
    active=d.get('model_provider','openai')
    if not new_mode and selected not in entries:selected=active
    pid=selected or '';t=entries.get(pid,{}) if not new_mode else {}
    pref=core.pref(pid,d) if not new_mode else {'model':'','effort':'','catalog_mode':'auto'}
    editor_pref=pref;model_items=[];chosen=[];models_key_marker='';models_source_url=t.get('base_url','');models_loaded=False
    builtin=pid in BUILTINS and not new_mode
    if not builtin and not new_mode and not pref.get('catalog_conflict') and pref.get('catalog_mode')=='local':
        if pref.get('model_source_url',t.get('base_url',''))==t.get('base_url',''):
            model_items=discovery.from_catalog(pref['catalog_path']);chosen=[m['id'] for m in model_items];models_loaded=bool(chosen)
            cached=load_available(pref.get('available_path')) if pref.get('model_source_url')==t.get('base_url','') else []
            if cached:
                # Saved selection comes from the actual catalog, not the cache.
                ids={m['id'] for m in cached}
                model_items=cached+[m for m in model_items if m['id'] not in ids]
    elif builtin and pref.get('model'):
        model_items=[{'id':pref['model'],'name':pref['model'],'metadata':None}];chosen=[pref['model']]
    view=send(send(cls('NSView'),'alloc'),'initWithFrame:',(NSRect,rect(0,0,650,440)))
    void(window,'setContentView:',(P,view));void(view,'release');fields={}
    label('供应商',22,397,150,28,21,True)
    edit_ids=list(entries);titles=[('●  ' if x==active else '')+display(entries[x],x) for x in edit_ids]+['＋ 添加供应商']
    pp=popup('providers',titles,len(edit_ids) if new_mode else edit_ids.index(pid),22,355,428)
    void(pp,'setTarget:',(P,handler));void(pp,'setAction:',(P,sel(b'chosen:')));void(pp,'setTag:',(N,20))
    button_at('添加',22,464,355,76);button_at('删除…',23,550,355,78)
    label('名称',22,310,110);entry('name',display(t,pid) if not new_mode else '',136,308,492)
    label('API 地址',22,264,110);entry('base_url',t.get('base_url',''),136,262,492)
    label('API Key',22,218,110);keyfield=entry('secret','',136,216,492,secret=True)
    if builtin:keyhint='沿用 Codex 内置登录'
    else:
        try:keyhint='已配置 · 留空保持' if localenv.has_key(env_snapshot,t.get('env_key')) else '输入 API Key'
        except ValueError:keyhint='局部环境文件需检查'
    void(keyfield,'setPlaceholderString:',(P,string(keyhint)))
    label('模型',22,171,110);fields['selection_label']=label('',136,171,250,24,13)
    button_at('获取模型…',24,391,167,117);choose_btn=button_at('选择模型…',25,513,167,115)
    if builtin:void(choose_btn,'setEnabled:',(B,False))
    label('默认模型',22,125,110);popup('model',['由 Codex 自动选择'],0,136,121,492)
    update_model_popup(pref.get('model',''))
    fields['message']=label('内置供应商由 Codex 管理模型清单。' if builtin else '获取模型后勾选可用模型，再选择默认模型。',22,79,606,25,12)
    button_at('重新读取',21,22,27,113);button_at('保存',27,390,27,100);button_at('保存并切换',28,500,27,128)
    for k in ('name','base_url','secret'):enable(k,not builtin)
    editor_dirty_baseline=read_form()
    void(window,'makeKeyAndOrderFront:',(P,None));void(app,'activateIgnoringOtherApps:',(B,True))
def update_model_popup(previous=''):
    p=fields['model'];void(p,'removeAllItems')
    options=(['由 Codex 自动选择']+chosen) if selected in BUILTINS and not new_mode else chosen or ['请先获取并选择模型']
    for m in options:void(p,'addItemWithTitle:',(P,string(m)))
    void(p,'selectItemAtIndex:',(N,options.index(previous) if previous in options else 0))
    setstr(fields['selection_label'],str(len(chosen))+' 个已选模型' if chosen else '尚未选择模型')
def read_form():
    if not fields or 'name' not in fields:return {}
    i=pick('model')-(1 if selected in BUILTINS and not new_mode else 0);model=chosen[i] if 0<=i<len(chosen) else ''
    return {**{k:value(k) for k in ('name','base_url')},'secret':sget(fields['secret']),'model':model,'selected_models':tuple(chosen)}
def ask_discard():
    return read_form()==editor_dirty_baseline or alert('放弃未保存内容？','更改尚未写入配置。',('放弃','继续编辑'))
def key_marker(s):return sha(s.encode()) if s else ''
def save_form(switch):
    global selected,new_mode
    f=read_form();old,d=core.read()
    require(old==snapshot,'配置已被桌面版或其他程序修改。请重新读取。')
    require(localenv.read(core.env_path)==env_snapshot,'局部环境文件已被其他程序修改。请重新读取。')
    pid=new_id(f['name'],core.entries(d)) if new_mode else selected
    effort=editor_pref.get('effort','') if f['model']==editor_pref.get('model','') else ''
    pref={'model':f['model'],'effort':effort,'catalog_mode':'auto','catalog_path':'','catalog_url':''}
    if pid in BUILTINS:
        if switch or d.get('model_provider','openai')==pid:
            if not commit(core.switch_plan(pid,pref,snapshot),'切换到 '+pid):return
        core.savepref(pid,pref);show();return
    require(f['name'],'请输入供应商名称。')
    require(models_loaded and chosen and f['model'] in chosen,'请先获取并勾选模型，再选择默认模型。')
    require(f['base_url']==models_source_url and key_marker(f['secret'])==models_key_marker,'API 地址或 Key 已变化，请重新获取模型。')
    oldtable=d.get('model_providers',{}).get(pid,{})
    key=f['secret'];variable=localenv.variable_for(pid,oldtable,d.get('model_providers',{}),bool(key))
    if not key:
        require(env_only(oldtable),'请输入 API Key，旧认证不会被自动迁移。')
        require(variable,'当前供应商缺少局部环境变量，请输入 API Key。')
    if oldtable and f['base_url']!=oldtable.get('base_url'):
        if not alert('确认新的 API 地址','后续请求将向新地址发送该供应商的凭证。请确认服务可信。',('确认','取消')):return
    path,data=catalog_bytes_path(core.home,pid,model_items,chosen,f['model'])
    # Internal immutable catalog. Preparing this file never changes an active provider.
    install_catalog(path,data)
    available_path,available_data=available_bytes_path(core.home,pid,model_items)
    install_catalog(available_path,available_data)
    pref.update(catalog_mode='local',catalog_path=str(path),model_source_url=f['base_url'],available_path=str(available_path))
    f['pref']=pref;table=build_provider(pid,oldtable,f,variable)
    plan=core.switch_plan(pid,pref,old,table) if switch else core.save_plan(pid,table,pref,old)
    env_plan=(env_snapshot,localenv.plan(env_snapshot,variable,key)) if key else None
    previous=d.get('model_provider','openai')
    if switch and previous!=pid:
        previous_pref=core.pref(previous,d)
        if not previous_pref.get('catalog_conflict'):core.savepref(previous,previous_pref)
    if not commit(plan,'保存 '+f['name'],env_plan):return
    core.savepref(pid,pref);selected=pid;new_mode=False;show();status_line('已保存选定模型，可在 CodexBar 菜单中切换。')
def discover():
    f=read_form();old,d=core.read();pid=selected;builtin=pid in BUILTINS and not new_mode
    require(old==snapshot and localenv.read(core.env_path)==env_snapshot,'本地配置已变化，请重新读取。')
    require(not busy,'已有模型查询正在运行。')
    if builtin:
        require(not d.get('model_catalog_json'),'先切换内置 OpenAI，让 Codex 恢复官方动态模型清单后查询。')
        apps=desktop_paths();cli=rpc.cli_for(apps[0][1] if apps else None)
        start_discovery(f,old,lambda:[{'id':m['model'],'name':m['model'],'metadata':None} for m in rpc.models(cli,core.home,pid)],True)
    else:
        normalized=discovery.normalize_base(f['base_url'])
        discovery.models_url(normalized)
        if normalized!=f['base_url']:
            setstr(fields['base_url'],normalized)
            f=read_form()
        t=d.get('model_providers',{}).get(pid,{})
        # API key is used only for this explicit request to the selected provider.
        key=f['secret'] or localenv.get_key(env_snapshot,t.get('env_key'))
        require(key,'请输入 API Key。现有外部环境变量未写入 Codex 本地 .env 时，请在此重新输入。')
        if not f['secret'] and f['base_url']!=t.get('base_url'):
            if not alert('确认 API 地址','此查询会将现有 Key 发送至新的 API 地址。',('查询','取消')):return
        prior=model_items if models_source_url==f['base_url'] else []
        start_discovery(f,old,lambda:discovery.merge_metadata(discovery.fetch(f['base_url'],key),prior),False)
    status_line('正在查询供应商模型…')
def choose_models():
    global chosen
    require(model_items,'请先获取模型。')
    require(len(model_items)<=2000,'模型数量过多，本版本暂时支持最多 2000 个模型。')
    previous=read_form()['model']
    a=make('NSAlert');void(a,'setMessageText:',(P,string('勾选需要的模型')))
    void(a,'setInformativeText:',(P,string('共 '+str(len(model_items))+' 个模型。只将勾选的模型加入 Codex 清单，实际推理兼容性仍需验证。')))
    scroll=send(send(cls('NSScrollView'),'alloc'),'initWithFrame:',(NSRect,rect(0,0,520,250)))
    void(scroll,'setHasVerticalScroller:',(B,True));void(scroll,'setBorderType:',(N,1))
    height=max(250,28*len(model_items)+12)
    doc=send(send(cls('NSView'),'alloc'),'initWithFrame:',(NSRect,rect(0,0,500,height)))
    controls=[];existing=set(chosen)
    for i,m in enumerate(model_items):
        o=make('NSButton');void(o,'setButtonType:',(N,3));void(o,'setTitle:',(P,string(m['id'])));void(o,'setState:',(N,1 if m['id'] in existing else 0))
        void(o,'setFrame:',(NSRect,rect(10,height-36-28*i,482,25)));void(doc,'addSubview:',(P,o));void(o,'release');controls.append((m['id'],o))
    void(scroll,'setDocumentView:',(P,doc));void(doc,'release')
    clip=send(scroll,'contentView');void(clip,'scrollToPoint:',(NSPoint,NSPoint(0,height-250)));void(scroll,'reflectScrolledClipView:',(P,clip))
    void(a,'setAccessoryView:',(P,scroll));void(scroll,'release')
    for label_text in ('应用选择','全部选择','取消'):send(a,'addButtonWithTitle:',(P,string(label_text)))
    result=send(a,'runModal',out=N)
    if result in (1000,1001):
        picked=[mid for mid,o in controls if result==1001 or send(o,'state',out=N)==1]
        if picked:chosen=picked;update_model_popup(previous);status_line('已选 '+str(len(chosen))+' 个模型。选择默认模型后保存。')
        else:status_line('至少勾选一个模型。现有选择没有改变。')
    void(a,'release')
results=queue.Queue()
def start_discovery(form,old,work_fn,builtin):
    global busy
    busy=True;home=core.home;pid=selected;was_new=new_mode;old_env=env_snapshot
    def work():
        try:result=work_fn();err=None
        except ValueError as e:result=[];err=str(e)
        except Exception:result=[];err='模型查询失败，请检查网络和供应商地址。'
        results.put((home,pid,was_new,form,old,old_env,result,err,builtin))
        pool=make('NSAutoreleasePool')
        try:void(handler,'performSelectorOnMainThread:withObject:waitUntilDone:',(P,sel(b'discoveryFinished:')),(P,None),(B,False))
        finally:void(pool,'drain')
    threading.Thread(target=work,daemon=True).start()
@C.CFUNCTYPE(None,P,P,P)
def discovery_finished(obj,cmd,arg):
    global busy,model_items,chosen,models_source_url,models_key_marker,models_loaded
    busy=False
    try:
        home,pid,was_new,form,old,old_env,items,err,builtin=results.get_nowait()
        if not window or not send(window,'isVisible',out=B) or core.home!=home or selected!=pid or new_mode!=was_new or read_form()!=form or core.read()[0]!=old or localenv.read(core.env_path)!=old_env:return
        if err:status_line(err);alert('获取模型失败',err);return
        require(items,'供应商返回空模型列表。')
        require(builtin or len(items)<=2000,'模型数量过多，本版本暂时支持最多 2000 个模型。')
        previous=form['model'];model_items=items
        models_source_url=form['base_url'];models_key_marker=key_marker(form['secret']);models_loaded=True
        if builtin:
            chosen=[m['id'] for m in model_items];update_model_popup(previous);status_line('已获取官方模型。');return
        chosen=[mid for mid in form['selected_models'] if mid in {m['id'] for m in model_items}]
        # First fetch makes no selection for the user. Existing selections are retained if present.
        update_model_popup(previous);choose_models()
    except ValueError as e:alert('模型查询',str(e))
    except Exception:alert('模型查询','未能读取模型清单。')
def quick_switch(pid):
    global selected,new_mode
    old,d=core.read();pref=core.pref(pid,d)
    try:
        validate_pref(pref,pid!='openai')
        if pid not in BUILTINS:
            require(env_only(d.get('model_providers',{}).get(pid,{})),'请输入 API Key 迁移为局部环境变量。')
            require(pref.get('catalog_mode')=='local','请先获取并选择模型。')
            require(not pref.get('model_source_url') or pref['model_source_url']==d.get('model_providers',{}).get(pid,{}).get('base_url'),'API 地址已变化，请重新获取模型。')
    except Exception:
        selected=pid;new_mode=False;show();status_line('请先设置合适的默认模型和模型清单。');return
    active=d.get('model_provider','openai')
    if active!=pid:
        prior=core.pref(active,d)
        if not prior.get('catalog_conflict'):core.savepref(active,prior)
    if commit(core.switch_plan(pid,pref,old),'切换到 '+pid):
        core.savepref(pid,pref)
        if window and send(window,'isVisible',out=B):selected=pid;new_mode=False;show()
def action(tag):
    global selected,new_mode
    if tag>=1000:
        if window and send(window,'isVisible',out=B) and not ask_discard():return
        return quick_switch(menu_ids[tag-1000])
    if tag==10:
        if window and send(window,'isVisible',out=B):
            void(window,'makeKeyAndOrderFront:',(P,None));void(app,'activateIgnoringOtherApps:',(B,True));return
        new_mode=False;return show()
    if tag==11:
        if window and send(window,'isVisible',out=B) and not ask_discard():return
        return choose_home()
    if tag==12:
        if alert('撤销配置修改','仅在当前配置仍与上次写入一致时恢复。API Key 和偏好不会回滚。',('撤销','取消')):commit(core.undo_plan(),'撤销修改')
    elif tag==13:launch()
    elif tag==14:void(app,'terminate:',(P,None))
    elif tag==20:
        i=pick('providers')
        if not ask_discard():
            void(fields['providers'],'selectItemAtIndex:',(N,len(edit_ids) if new_mode else edit_ids.index(selected)));return
        new_mode=i==len(edit_ids);selected=None if new_mode else edit_ids[i];show()
    elif tag==21:
        if ask_discard():show()
    elif tag==22:
        if ask_discard():new_mode=True;selected=None;show()
    elif tag==23:
        require(not new_mode and selected not in BUILTINS,'不能删除内置供应商。')
        if alert('删除供应商 '+selected,'删除配置定义，不删除历史对话或局部环境变量。',('删除','取消')):
            if commit(core.delete_plan(selected,snapshot),'删除 '+selected):selected=None;show()
    elif tag==24:discover()
    elif tag==25:choose_models()
    elif tag==27:save_form(False)
    elif tag==28:save_form(True)
    elif tag==29:subprocess.call(['/usr/bin/open','-R',str(core.path)])
    elif tag==30:
        if ask_discard():void(window,'orderOut:',(P,None))
@C.CFUNCTYPE(None,P,P,P)
def clicked(obj,cmd,sender):
    try:action(send(sender,'tag',out=N))
    except ValueError as e:alert('配置未完成',str(e))
    except Exception:alert('操作未完成','检查 Codex 配置文件、文件权限、认证和本机运行环境。')
@C.CFUNCTYPE(None,P,P,P)
def update(obj,cmd,m):refresh()
if __name__=='__main__':
    os.umask(0o077)
    kit=C.CDLL('/System/Library/Frameworks/AppKit.framework/AppKit');lib=C.CDLL('/usr/lib/libobjc.A.dylib')
    lookup=fn(lib,'objc_getClass',P,S);sel=fn(lib,'sel_registerName',P,S)
    pool=make('NSAutoreleasePool');app=send(cls('NSApplication'),'sharedApplication');send(app,'setActivationPolicy:',(N,1),out=B)
    h=fn(lib,'objc_allocateClassPair',P,P,S,N)(cls('NSObject'),b'CotyProviderManagerV2',0)
    for name,cb in [(b'chosen:',clicked),(b'menuNeedsUpdate:',update),(b'discoveryFinished:',discovery_finished)]:
        require(fn(lib,'class_addMethod',B,P,P,P,S)(h,sel(name),cb,b'v@:@'),'菜单初始化失败')
    fn(lib,'objc_registerClassPair',None,P)(h);handler=make('CotyProviderManagerV2')
    status=send(send(cls('NSStatusBar'),'systemStatusBar'),'statusItemWithLength:',(C.c_double,-1.0));send(status,'retain');status_button=send(status,'button')
    icon=send(send(cls('NSImage'),'alloc'),'initWithContentsOfFile:',(P,string(str(Path(__file__).with_name('StatusIcon.png')))))
    if icon:
        void(icon,'setTemplate:',(B,True));void(icon,'setSize:',(NSSize,NSSize(18,18)));void(status_button,'setImage:',(P,icon));void(status_button,'setImagePosition:',(N,2));void(icon,'release')
    menu=make('NSMenu');void(menu,'setDelegate:',(P,handler));void(status,'setMenu:',(P,menu));refresh();void(app,'run')
