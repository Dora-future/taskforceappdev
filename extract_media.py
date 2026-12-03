from zipfile import ZipFile
from pathlib import Path
import xml.etree.ElementTree as ET
from PIL import Image, ImageDraw, ImageFont
import io, re
src=Path(r'C:\Users\phddo\OneDrive - University of Wales Trinity Saint David\Level 1 to Level 10\3.  Level 6 Applied Computing BSC\ACCA 6020 Independent Project module\Assignment 2\Interim viva Final 22  10   2026.pptx')
out=Path(r'C:\Users\phddo\taskforceappdev\source_media'); out.mkdir(exist_ok=True)
ns={'a':'http://schemas.openxmlformats.org/drawingml/2006/main','r':'http://schemas.openxmlformats.org/officeDocument/2006/relationships'}
with ZipFile(src) as z:
    media={n.split('/')[-1]:z.read(n) for n in z.namelist() if n.startswith('ppt/media/') and n.lower().endswith(('.png','.jpg','.jpeg'))}
    mapping={}
    for i in range(1,39):
        relname=f'ppt/slides/_rels/slide{i}.xml.rels'
        if relname not in z.namelist(): continue
        relroot=ET.fromstring(z.read(relname)); rels={r.attrib['Id']:r.attrib['Target'].split('/')[-1] for r in relroot}
        root=ET.fromstring(z.read(f'ppt/slides/slide{i}.xml'))
        names=[]
        for el in root.findall('.//a:blip',ns):
            rid=el.attrib.get('{'+ns['r']+'}embed')
            if rid and rid in rels: names.append(rels[rid])
        for n in names: mapping.setdefault(n,[]).append(i)
    thumbs=[]
    for name,data in media.items():
        try:
            im=Image.open(io.BytesIO(data)).convert('RGB'); im.thumbnail((300,190))
            thumbs.append((name, mapping.get(name,[]), im.copy()))
            (out/name).write_bytes(data)
        except Exception: pass
W,H=1000,((len(thumbs)+2)//3)*240
sheet=Image.new('RGB',(W,H),'#f0f0f0'); d=ImageDraw.Draw(sheet)
for i,(name,slides,im) in enumerate(thumbs):
    x=(i%3)*333+12; y=(i//3)*240+10
    sheet.paste(im,(x,y)); d.text((x,y+194),f'{name}  slides:{slides}',fill='black')
sheet.save(out/'contact_sheet.jpg')
print('images',len(thumbs),'files saved',out)
for name,slides,im in thumbs: print(name,slides,im.size)
