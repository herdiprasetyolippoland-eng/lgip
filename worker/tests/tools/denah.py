"""Denah unit karangan untuk uji paket 6.1: 5 unit, 30 pancang, kolom, garis as. Argumen: berkas keluaran, lalu (opsional) versi milimeter."""
import ezdxf, math, sys, numpy as np
d=ezdxf.new('R2018'); d.units=6; m=d.modelspace()
for l in ('A-KAVLING','A-KAV-TXT','S-PILE','S-GRID AS','S-KOLOM','S-PILECAP','A-WALL','A-FURN'): d.layers.add(l)
b=d.blocks.new('PILE40'); b.add_circle((0,0),.2); b.add_line((-.3,0),(.3,0))
X0,Y0=678925.,9311825.; t=math.radians(15); c,s=math.cos(t),math.sin(t); W=lambda x,y:(X0+c*x-s*y,Y0+s*x+c*y)
for u in range(5):
    ox=-40+u*16; R=lambda x,y:W(ox+x,-5+y)
    m.add_lwpolyline([R(0,0),R(8,0),R(8,15),R(0,15)],close=True,dxfattribs={'layer':'A-KAVLING'})
    m.add_text(f'Kav. A1/{u+1}',height=.5,dxfattribs={'layer':'A-KAV-TXT'}).set_placement(R(4,7))
    for x in (1,7):
        for y in (2,7,12):
            m.add_blockref('PILE40',R(x,y),dxfattribs={'layer':'S-PILE','rotation':15})
            m.add_lwpolyline([R(x-.15,y-.15),R(x+.15,y-.15),R(x+.15,y+.15),R(x-.15,y+.15)],close=True,dxfattribs={'layer':'S-KOLOM'})
    for x in (1,7): m.add_line(R(x,.5),R(x,14),dxfattribs={'layer':'S-GRID AS'})
    for y in (2,7,12): m.add_line(R(.2,y),R(7.8,y),dxfattribs={'layer':'S-GRID AS'})
    m.add_lwpolyline([R(1,2),R(7,2),R(7,12),R(1,12)],close=True,dxfattribs={'layer':'A-WALL'})
    m.add_circle(R(4,4),.3,dxfattribs={'layer':'A-FURN'})
m.add_circle(W(-60,0),.2,dxfattribs={'layer':'S-PILE'})
d.saveas(sys.argv[1])
if len(sys.argv)>2:
    d.header['$INSUNITS']=4
    from ezdxf.math import Matrix44
    for e in m: e.transform(Matrix44.scale(1000))
    d.saveas(sys.argv[2])
