import re,sys
vcd=open(sys.argv[1]).read().split('\n')
ids={}; 
for l in vcd:
    m=re.match(r'\$var \w+ (\d+) (\S+) (\w+)',l)
    if m: ids[m.group(2)]=m.group(3)
want=['clk','rst','p3_p0','p7_p4','rx','tx']
ch={v:[] for v in want}; t=0
for l in vcd:
    if l.startswith('#'): t=int(l[1:]); continue
    if not l: continue
    if l[0] in '01xz' and l[1:] in ids: n=ids[l[1:]]; v=l[0]
    elif l[0]=='b':
        v,i=l[1:].split(); n=ids.get(i); 
    else: continue
    if n in ch: ch[n].append((t,v))
T=770e6  # ps
W,LX,RX=1150,150,1135; rowh=60; top=30
def x(tt): return LX+(RX-LX)*tt/T
out=[f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{top+rowh*6+50}" font-family="Liberation Sans" font-size="19">',
     f'<rect width="100%" height="100%" fill="white"/>']
labels={'clk':'clk 25 MHz','rst':'rst','p3_p0':'P3-P0 (in)','p7_p4':'P7-P4 (out)','rx':'rx (in)','tx':'tx (out)'}
for r,n in enumerate(want):
    y0=top+r*rowh; hi=y0+8; lo=y0+38; mid=(hi+lo)/2
    out.append(f'<text x="8" y="{mid+6}" fill="#222">{labels[n]}</text>')
    out.append(f'<line x1="{LX}" y1="{y0+rowh-6}" x2="{RX}" y2="{y0+rowh-6}" stroke="#ddd"/>')
    ev=ch[n]+[(T,None)]
    if n=='clk':
        out.append(f'<rect x="{LX}" y="{hi}" width="{RX-LX}" height="{lo-hi}" fill="#bbb" stroke="#555"/>')
        out.append(f'<text x="{(LX+RX)/2}" y="{mid+6}" text-anchor="middle" fill="#222">19,238 clock cycles</text>')
        continue
    if n in ('p3_p0','p7_p4'):
        for (t0,v),(t1,_) in zip(ev,ev[1:]):
            if t1<=t0: continue
            a,b=x(t0),x(min(t1,T)); 
            out.append(f'<polygon points="{a+3},{hi} {b-3},{hi} {b},{mid} {b-3},{lo} {a+3},{lo} {a},{mid}" fill="#eee" stroke="#333" stroke-width="1.5"/>')
            try: val='0x%X'%int(v,2)
            except: val=v
            if b-a>40: out.append(f'<text x="{(a+b)/2}" y="{mid+6}" text-anchor="middle" fill="#111">{val}</text>')
        continue
    pts=[]; prev=None
    for t0,v in ch[n]:
        yy=hi if v=='1' else lo
        if prev is not None: pts.append(f'{x(t0):.1f},{prev}')
        pts.append(f'{x(t0):.1f},{yy}'); prev=yy
    pts.append(f'{x(T):.1f},{prev}')
    P=[tuple(map(float,p.split(','))) for p in pts]
    for (a,b),(c,d) in zip(P,P[1:]):
        out.append(f'<line x1="{a}" y1="{b}" x2="{c}" y2="{d}" stroke="#111" stroke-width="2"/>')
# byte annotations: first falling edge after idle on rx/tx
def frames(n):
    res=[];last=-1e18
    for t0,v in ch[n]:
        if v=='0' and t0-last>9*8680e3: res.append(t0); last=t0
    return res
bit=8680e3
for n,row in (('rx',4),('tx',5)):
    y0=top+row*rowh
    for f in frames(n):
        # decode
        val=0
        for k in range(8):
            ts=f+bit*1.5+k*bit; lv='1'
            for t0,v in ch[n]:
                if t0<=ts: lv=v
                else: break
            val|=(lv=='1')<<k
        xe=x(f+10*bit)
        if xe+110<RX: out.append(f'<text x="{xe+8}" y="{y0+30}" fill="#111" font-weight="bold">byte 0x{val:02X}</text>')
        else: out.append(f'<text x="{x(f)-8}" y="{y0+30}" text-anchor="end" fill="#111" font-weight="bold">byte 0x{val:02X}</text>')
# time axis
ya=top+6*rowh+10
out.append(f'<line x1="{LX}" y1="{ya}" x2="{RX}" y2="{ya}" stroke="#333"/>')
for us in range(0,771,100):
    xx=x(us*1e6); out.append(f'<line x1="{xx}" y1="{ya}" x2="{xx}" y2="{ya+6}" stroke="#333"/><text x="{xx}" y="{ya+24}" text-anchor="middle" fill="#333">{us} µs</text>')
out.append('</svg>'); open(sys.argv[2],'w').write('\n'.join(out))
print({n:len(v) for n,v in ch.items()})
