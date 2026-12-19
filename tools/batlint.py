import re,sys,io
def lint(path):
    b=open(path,'rb').read(); t=b.decode('utf-8',errors='replace')
    bad=[]
    lf=b.count(b'\n')-b.count(b'\r\n')
    if b'\n' in b and lf>0: bad.append(f'行尾：{lf} 行是纯 LF（Windows 上 goto/标签会失效）')
    if not b[:3]==b'\xef\xbb\xbf': pass
    if 'chcp 65001' not in t: bad.append('缺 chcp 65001（UTF-8 中文会变乱码）')
    lines=t.split('\r\n') if '\r\n' in t else t.split('\n')
    labels={l.strip()[1:].split()[0].lower() for l in lines if l.strip().startswith(':') and not l.strip().startswith('::')}
    for i,l in enumerate(lines,1):
        for m in re.finditer(r'\bgoto\s+([^\s&>]+)', l, re.I):
            tgt=m.group(1).lower()
            if tgt not in labels and tgt!='eof': bad.append(f'第{i}行 goto {m.group(1)} → 没有这个标签')
    # 括号配平（粗略，忽略引号内）
    depth=0
    for i,l in enumerate(lines,1):
        s=re.sub(r'"[^"]*"','""',l)
        s=re.sub(r'rem .*','',s,flags=re.I)
        if re.match(r'\s*@?echo(\s|\.|$)',s,re.I): s=''
        d=s.count('(')-s.count(')')
        depth+=d
        if depth<0: bad.append(f'第{i}行 右括号多了'); depth=0
    if depth!=0: bad.append(f'括号没闭合，还差 {depth} 个 )')
    # 块内用 %VAR% 读同块内刚 set 的变量（必须 !VAR!）
    inblk=0; setin=set()
    for i,l in enumerate(lines,1):
        s=re.sub(r'"[^"]*"','""',l)
        if '(' in s and not s.strip().startswith('rem'): inblk+=1
        for m in re.finditer(r'\bset\s+([A-Za-z_]\w*)=', l): setin.add(m.group(1).lower())
        for m in re.finditer(r'%([A-Za-z_]\w*)%', l):
            if inblk>0 and m.group(1).lower() in setin:
                bad.append(f'第{i}行 块内用了 %{m.group(1)}%（应写 !{m.group(1)}!，否则拿到的是旧值）')
        if ')' in s: inblk=max(0,inblk-1)
    return bad
for p in sys.argv[1:]:
    issues=lint(p)
    print(f'── {p}')
    if not issues: print('   ✓ 没查出问题')
    for x in issues[:8]: print('   ✗',x)
    if len(issues)>8: print(f'   ...共 {len(issues)} 条')
