"""Minimal Codex-local dotenv file editor. Never executes shell syntax."""
import re,os,hashlib,stat,tempfile
from pathlib import Path
ENV=re.compile(r'^[A-Za-z_][A-Za-z0-9_]*$')
ASSIGN=re.compile(r'^\s*(?:export\s+)?([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*)$')
def read(path):
    path=Path(path)
    if path.is_symlink():raise ValueError('Codex .env 是符号链接，请先确认配置目录。')
    if not path.exists():return None
    if not path.is_file():raise ValueError('Codex .env 不是常规文件。')
    if path.stat().st_size>2*1024*1024:raise ValueError('Codex .env 文件过大。')
    return path.read_bytes()
def entries(raw):
    """Recognize simple dotenv assignments. Fail safely on multiline constructs."""
    out=[]
    for i,line in enumerate((raw or b'').decode('utf-8-sig').splitlines(keepends=True)):
        clean=line.rstrip('\r\n')
        if not clean.strip() or clean.lstrip().startswith('#'):continue
        m=ASSIGN.fullmatch(clean)
        if not m:raise ValueError('局部环境文件含复杂语法，请在 Codex 中处理后再编辑。')
        name,val=m.groups()
        if val.startswith(("'",'"')):
            q=val[0];j=1
            while j<len(val):
                if val[j]==q:break
                if q=='"' and val[j]=='\\':j+=2
                else:j+=1
            if j>=len(val) or (val[j+1:].strip() and not val[j+1:].lstrip().startswith('#')):
                raise ValueError('局部环境文件含多行或特殊引号，请先在 Codex 中处理。')
            present=bool(val[1:j])
        else:
            if val.endswith('\\'):raise ValueError('局部环境文件含续行，已停止修改。')
            present=bool(re.split(r'\s+#',val,1)[0].strip() and not val.startswith('#'))
        out.append((name,i,present))
    return out
def has_key(raw,name):
    if not isinstance(name,str) or not ENV.fullmatch(name):return False
    found=[ok for k,i,ok in entries(raw) if k==name]
    return len(found)==1 and found[0]
def plan(raw,name,secret):
    if not isinstance(name,str) or not ENV.fullmatch(name):raise ValueError('局部环境变量名称不合法。')
    if not isinstance(secret,str) or not secret or any(x in secret for x in ('\n','\r','\x00',"'")):
        raise ValueError('API Key 不能为空，且不能包含换行、空字符或单引号。')
    es=entries(raw)
    matches=[i for k,i,ok in es if k==name]
    if len(matches)>1:raise ValueError('局部环境变量重复定义，请先处理重复项。')
    src=(raw or b'');bom=src.startswith(b'\xef\xbb\xbf')
    lines=src.decode('utf-8-sig').splitlines(keepends=True)
    nl='\r\n' if b'\r\n' in src else '\n'
    assignment=name+"='"+secret+"'"+nl
    if matches:lines[matches[0]]=assignment
    else:
        if lines and not lines[-1].endswith(('\r','\n')):lines[-1]+=nl
        lines.append(assignment)
    return (b'\xef\xbb\xbf' if bom else b'')+''.join(lines).encode()
def generated_name(pid):
    slug=re.sub('[^A-Za-z0-9_]','_',pid).upper()[:35]
    return 'CB_'+slug+'_'+hashlib.sha256(pid.encode()).hexdigest()[:8].upper()+'_API_KEY'
def variable_for(pid,existing,tables,changing_key):
    name=existing.get('env_key','')
    if not changing_key:return name if isinstance(name,str) and ENV.fullmatch(name) else ''
    # Do not overwrite shared/common authentication variables.
    if (isinstance(name,str) and ENV.fullmatch(name) and not name.upper().startswith('CODEX_') and name!='OPENAI_API_KEY'
        and name.upper().endswith(('_API_KEY','_TOKEN'))
        and not any(k!=pid and t.get('env_key')==name for k,t in tables.items())):
        return name
    name=generated_name(pid);used={t.get('env_key') for k,t in tables.items() if k!=pid};base=name;n=2
    while name in used:name=base+'_'+str(n);n+=1
    return name
def apply(path,old,new):
    path=Path(path)
    if read(path)!=old:raise ValueError('局部环境变量已被其他程序修改，请重新读取。')
    if old==new:return
    with tempfile.NamedTemporaryFile(dir=path.parent,delete=False) as f:
        temp=Path(f.name);os.fchmod(f.fileno(),0o600);f.write(new);f.flush();os.fsync(f.fileno())
    try:
        if read(path)!=old:raise ValueError('局部环境变量已被其他程序修改，请重新读取。')
        os.replace(temp,path)
    finally:temp.unlink(missing_ok=True)
def restore(path,old,new):
    path=Path(path)
    if read(path)!=new:raise ValueError('局部环境变量又被修改，无法自动恢复，请检查。')
    if old is None:path.unlink()
    else:apply(path,new,old)

def get_key(raw,name):
    """Read exactly one literal provider value for explicit model discovery.
    Do not execute expansions or shell snippets."""
    if not has_key(raw,name):return None
    lines=(raw or b'').decode('utf-8-sig').splitlines()
    entry=next((i for k,i,ok in entries(raw) if k==name),None)
    val=ASSIGN.fullmatch(lines[entry]).group(2)
    if val.startswith("'"):
        return val[1:val.index("'",1)]
    if val.startswith('"'):
        # Accept ordinary double-quoted API keys, but fail on escaped or
        # interpolated values instead of guessing their actual runtime value.
        end=val.find('"',1)
        key=val[1:end]
        if end<1 or any(c in key for c in ('\\','$')):return None
        return key
    key=re.split(r'\s+#',val,1)[0].strip()
    if any(c in key for c in ('\\','$','"',"'",' ','\t')):return None
    return key or None
