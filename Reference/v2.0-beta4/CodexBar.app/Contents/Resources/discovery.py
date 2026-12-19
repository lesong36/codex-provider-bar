"""Fetch provider model IDs and create a Codex-native catalog.
The minimal ModelInfo shape follows OpenAI's gateway documentation.
"""
import copy, json, urllib.request, urllib.error, re
from urllib.parse import urlsplit

MAX_BYTES=8*1024*1024
MAX_MODELS=10000
class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self,req,fp,code,msg,headers,newurl):return None
def normalize_base(base):
    """Normalize documented AiCodeWith legacy URLs without changing unknown hosts."""
    raw=base.strip().rstrip('/')
    p=urlsplit(raw)
    if (p.scheme=='https' and p.netloc.lower()=='api.aicodewith.ai'
            and not p.query and not p.fragment
            and p.path in ('','/v1','/chatgpt/v1','/v1/responses','/chatgpt/v1/responses','/v1/models','/chatgpt/v1/models')):
        return 'https://api.aicodewith.ai/v1'
    return base.strip()

def models_url(base):
    base=normalize_base(base)
    p=urlsplit(base)
    if p.scheme not in ('https','http') or not p.hostname or p.username or p.password or p.query or p.fragment:
        raise ValueError('请输入有效 API Base URL。')
    if p.scheme!='https' and p.hostname not in ('localhost','127.0.0.1','::1'):
        raise ValueError('带 API Key 的远程请求需要 HTTPS。')
    return base.strip().rstrip('/')+'/models'

def error_detail(e,key):
    # Only display a bounded JSON error message, never request headers or raw response bodies.
    try:
        body=json.loads(e.read(16384))
        err=body.get('error',body) if isinstance(body,dict) else {}
        msg=err.get('message','') if isinstance(err,dict) else err
        if not isinstance(msg,str):return ''
        msg=msg.replace(key,'[已隐藏]') if key else msg
        msg=re.sub(r'(?i)bearer\s+[^\s,;]+','Bearer [已隐藏]',msg)
        msg=re.sub(r'(?i)sk-[a-z0-9_-]{6,}','[已隐藏]',msg)
        return ' '.join(msg.split())[:240]
    except Exception:return ''

def fetch(base,key,timeout=18):
    url=models_url(base)
    if not key or any(c in key for c in ('\r','\n','\x00')):raise ValueError('请输入该供应商的 API Key。')
    headers={'Accept':'application/json','Authorization':'Bearer '+key,'User-Agent':'CodexBar/2.0'}
    req=urllib.request.Request(url,headers=headers,method='GET')
    try:
        with urllib.request.build_opener(NoRedirect()).open(req,timeout=timeout) as res:
            body=res.read(MAX_BYTES+1)
            if len(body)>MAX_BYTES:raise ValueError('模型列表响应过大。')
    except urllib.error.HTTPError as e:
        if e.code in (401,403):raise ValueError('供应商拒绝认证（HTTP '+str(e.code)+'），请检查 API Key。') from None
        if e.code==404:raise ValueError('该 API 地址未提供 /models 接口，请检查 Base URL。') from None
        if 300<=e.code<400:raise ValueError('模型接口返回重定向。请使用正确的 API Base URL。') from None
        detail=error_detail(e,key)
        raise ValueError('模型接口返回 HTTP '+str(e.code)+'。\n请求：'+url+('\n供应商：'+detail if detail else '')+('\n请检查 API 地址和 Key 是否对应。' if e.code==400 else '')) from None
    except (urllib.error.URLError,TimeoutError,OSError):raise ValueError('无法连接模型接口，请检查 URL、网络和代理设置。') from None
    try:return parse(json.loads(body))
    except (UnicodeError,json.JSONDecodeError):raise ValueError('模型接口没有返回有效 JSON。') from None

def valid_id(s):
    return isinstance(s,str) and bool(s.strip()) and len(s)<=300 and not any(ord(c)<32 or ord(c)==127 for c in s)

def parse(data):
    if not isinstance(data,dict):raise ValueError('模型列表格式不受支持。')
    # Do not accidentally create a partial catalog from a paginated response.
    if data.get('has_more') or data.get('next_page') or data.get('next_cursor'):
        raise ValueError('供应商返回分页模型清单，本版本尚未支持该分页格式。')
    native=isinstance(data.get('models'),list)
    raw=data.get('models') if native else data.get('data')
    if not isinstance(raw,list) or len(raw)>MAX_MODELS:raise ValueError('模型列表格式不受支持或条目过多。')
    result=[];seen=set()
    for item in raw:
        if not isinstance(item,dict):continue
        mid=item.get('slug') if native else item.get('id')
        if not valid_id(mid) or mid in seen:continue
        if native and (item.get('visibility','list')!='list' or item.get('supported_in_api') is False):continue
        seen.add(mid)
        result.append({'id':mid,'name':str(item.get('display_name') or mid)[:200],
                       'metadata':copy.deepcopy(item) if native else None})
    if not result:raise ValueError('供应商返回空模型列表。')
    return result

def from_catalog(path):
    try:
        with open(path,'rb') as f:body=f.read(MAX_BYTES+1)
        if len(body)>MAX_BYTES:raise ValueError('已有清单体积过大。')
        return parse(json.loads(body))
    except (OSError,ValueError):return []

def merge_metadata(items,prior):
    old={m['id']:m.get('metadata') for m in prior}
    return [{**m,'metadata':m.get('metadata') or old.get(m['id'])} for m in items]

def make_catalog(items,chosen,default):
    ids=list(dict.fromkeys(chosen))
    by={x['id']:x for x in items}
    if not ids or default not in ids or any(i not in by for i in ids):raise ValueError('请至少选择一个模型，并指定其中一个为默认模型。')
    entries=[]
    for pos,mid in enumerate([default]+[i for i in ids if i!=default]):
        item=by[mid]
        # Minimal conservative gateway model metadata from the official reference.
        # Do not infer context length, vision, reasoning, or tools from the model name.
        minimal={'slug':mid,'display_name':mid,'base_instructions':'Help the user with their coding tasks.',
                 'supported_reasoning_levels':[],'shell_type':'shell_command','visibility':'list',
                 'supported_in_api':True,'priority':pos,'support_verbosity':False,
                 'truncation_policy':{'mode':'tokens','limit':10000},'experimental_supported_tools':[]}
        if isinstance(item.get('metadata'),dict):
            minimal.update(copy.deepcopy(item['metadata']))
        minimal.update(slug=mid,visibility='list',priority=pos)
        entries.append(minimal)
    return {'models':entries}
