import math
class D:
    def __init__(s,w,h): s.w,s.h=w,h; s.o=[f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" font-family="Liberation Sans" font-size="16"><rect width="100%" height="100%" fill="white"/>']
    def box(s,x,y,w,h,lines,fill='#f2f2f2',stroke='#333',bold0=True,size=16,sw=1.6,dash=False):
        d=' stroke-dasharray="6,4"' if dash else ''
        s.o.append(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="6" fill="{fill}" stroke="{stroke}" stroke-width="{sw}"{d}/>')
        n=len(lines); lh=size*1.3; y0=y+h/2-(n-1)*lh/2+size*0.35
        for i,t in enumerate(lines):
            fw=' font-weight="bold"' if (i==0 and bold0) else ''
            sz=size if i==0 else size-2
            s.o.append(f'<text x="{x+w/2}" y="{y0+i*lh}" text-anchor="middle" font-size="{sz}" fill="#111"{fw}>{t}</text>')
    def text(s,x,y,t,anchor='middle',size=14,bold=False,fill='#333',italic=False):
        s.o.append(f'<text x="{x}" y="{y}" text-anchor="{anchor}" font-size="{size}" fill="{fill}"{" font-weight=\"bold\"" if bold else ""}{" font-style=\"italic\"" if italic else ""}>{t}</text>')
    def arrow(s,x1,y1,x2,y2,both=False,sw=2,col='#222'):
        s.o.append(f'<line x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}" stroke="{col}" stroke-width="{sw}"/>')
        def head(xa,ya,xb,yb):
            a=math.atan2(yb-ya,xb-xa); L=11; W=5.5
            p=[(xb,yb),(xb-L*math.cos(a)+W*math.sin(a),yb-L*math.sin(a)-W*math.cos(a)),(xb-L*math.cos(a)-W*math.sin(a),yb-L*math.sin(a)+W*math.cos(a))]
            s.o.append('<polygon points="'+' '.join(f'{u:.1f},{v:.1f}' for u,v in p)+f'" fill="{col}"/>')
        head(x1,y1,x2,y2)
        if both: head(x2,y2,x1,y1)
    def line(s,x1,y1,x2,y2,sw=2,col='#222'):
        s.o.append(f'<line x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}" stroke="{col}" stroke-width="{sw}"/>')
    def save(s,f): s.o.append('</svg>'); open(f,'w').write('\n'.join(s.o))

# ---------- Figure: system context
d=D(1100,340)
d.box(10,20,285,270,[],fill='#fafafa')
d.text(152,52,'Host PC running ./emu',bold=True,size=19,fill='#111')
d.box(25,72,255,95,['HQ via satellite','commands, log, status'],fill='#e6e6e6',size=19)
d.box(25,182,255,95,['River-level gauge','(demo: sent by ./emu)'],fill='#e6e6e6',size=19)
d.arrow(295,120,405,120); d.text(350,108,'rx_i (-t4)',size=16)
d.arrow(405,215,295,215); d.text(350,205,'tx_o (-r)',size=16)
d.text(350,250,'UART 115200',size=15,italic=True); d.text(350,270,'8-N-1',size=15,italic=True)
d.box(405,20,330,270,['RVBL-2 SoC (25 MHz)','RV32I + Zmmul + Xicrc','firmware: flood_terminal.s','CRC check (crcb)','calibration (mul)','classify, ECC log, alarm'],fill='#dcdcdc',size=20)
d.arrow(735,90,845,90); d.text(790,78,'P7-P4 (-o)',size=16)
d.arrow(845,230,735,230); d.text(790,218,'P0 (-i)',size=16)
d.box(845,20,245,150,['Station outputs','P4 Alert lamp','P5 Warning lamp','P6 Danger lamp','P7 Siren'],fill='#eeeeee',size=19)
d.box(845,190,245,100,['Acknowledge','button (P0)'],fill='#eeeeee',size=19)
d.text(550,325,'The alarm is decided on the chip; the satellite link only reports and reconfigures.',size=17,italic=True)
d.save('fig_context.svg')

# ---------- Figure: SoC integration
d=D(1100,470)
d.text(10,28,'clk_i, rst_i to every block',anchor='start',size=16,italic=True)
d.box(10,50,230,360,['RVBL-2 core','Control Unit (FSM)','PC, IR, Register File','ALU','MULT (Zmmul)','CRC16 (Xicrc)','Imm. gen., LSU','Branch comparator','Datapath muxes'],fill='#e6e6e6',size=19)
d.arrow(240,230,320,230,both=True); d.text(280,212,'bus',size=15)
d.box(320,50,170,360,['Address','Decoder','selects the','block from','the address;','returns','o_Data'],fill='#dcdcdc',size=19)
ys=[(50,'IMEM_FLOOD','0x0040_0000 (ROM, 406 words)'),(145,'DMEM','0x1001_0000 (256 B SRAM)'),(240,'GPIO','0xF000_0000 (OUT, IN, DIR)'),(335,'UART','0xF100_0000 (TX, RX, CONTROL)')]
for y,n,a in ys:
    d.arrow(490,y+37,565,y+37,both=True)
    d.box(565,y,290,75,[n,a],fill='#f2f2f2',size=19)
d.arrow(855,262,925,262); d.arrow(855,284,925,284); d.text(890,254,'out, oe',size=14)
d.box(925,240,165,75,['GPIO_PADS','per-pin tristate'],fill='#f2f2f2',size=18)
d.arrow(925,306,855,306); d.text(890,332,'in',size=14)
d.arrow(1007,240,1007,170,both=True); d.text(1007,158,'pins_io[7:0]',bold=True,size=17)
d.arrow(855,360,935,360); d.text(945,366,'tx_o',anchor='start',bold=True,size=17)
d.arrow(935,392,855,392); d.text(945,398,'rx_i',anchor='start',bold=True,size=17)
d.text(550,455,'Only the decoder knows the memory map; GPIO and UART decode address bits 11:2.',size=17,italic=True)
d.save('fig_soc.svg')

# ---------- Figure: firmware flow
d=D(1100,610)
B=lambda x,y,w,h,l,**k: d.box(x,y,w,h,l,**k)
row=[(10,'Boot',['DATADIR |= 0xF0','state to DMEM']),(285,'Wait for CMD',['poll RXDONE forever;','poll P0 meanwhile']),
     (560,'DATA, CRC_LO, CRC_HI',['each with a timeout;','timeout: drop, no reply']),(835,'CRC check',['crcb(CMD, 0xFFFF)','crcb(DATA, crc)'])]
for i,(x,t,l) in enumerate(row):
    B(x,15,245,100,[t]+l,size=19)
    if i<3: d.arrow(x+245,65,x+275,65)
d.arrow(1020,115,1020,170); d.text(1028,150,'mismatch',anchor='start',size=15)
B(880,170,210,70,['reply 0x5A','reject counter +1'],size=18,fill='#e0e0e0')
d.line(890,115,890,205); d.arrow(890,205,760,205); d.text(825,195,'match',size=15)
B(430,165,330,80,['Dispatch on CMD','unknown or bad DATA: 0x3C'],size=19,fill='#dcdcdc')
d.arrow(595,245,595,280)
hs=[(10,'READING 0x20',['level = 200 + 5 x raw','(mul); class vs','thresholds; rapid rise;','ECC log; lamps, siren']),
    (286,'FETCH_LOG 0x30',['decode 4 log words','1 error: correct,','scrub; 2 errors: 0xFF','reply 4 bytes']),
    (562,'SET 0x40-0x44',['STAGE_HIGH, then','SET_ALERT/WARN/','DANGER; commit only if','Alert &lt; Warn &lt; Danger']),
    (838,'STATUS / FLIP',['STATUS 0x50: 4-byte','flags and counters','FLIP 0x31: fault','injection into log'])]
d.line(135,280,963,280)
for x,t,l in hs:
    d.arrow(x+125,280,x+125,305)
    B(x,305,252,160,[t]+l,size=19,fill='#f2f2f2')
    d.line(x+125,465,x+125,495)
d.line(135,495,963,495)
d.arrow(550,495,550,520)
B(150,520,800,75,['Reply via tx_byte (TXDATA, then CONTROL |= TRANSMIT)','then wait for the next CMD; the P0 path also rewrites DATAOUT'],bold0=False,size=19,fill='#e6e6e6')
d.save('fig_flow.svg')
