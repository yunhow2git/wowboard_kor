"""Build deterministic, original UI materials for both renderers (Pillow only).
No generated screenshot is used as an in-game texture; labels and glyphs stay live.
"""
from pathlib import Path
import argparse
import math
import random
from PIL import Image, ImageDraw, ImageFilter, ImageChops
from wow_textures import save_tga

parser=argparse.ArgumentParser()
parser.add_argument('--theme',choices=('horde','alliance'),default='horde')
ALLIANCE=parser.parse_args().theme=='alliance'

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'WowMahjong' / 'Media' / 'Skin'
OUT.mkdir(parents=True, exist_ok=True)

def rounded(size, box, radius):
    scale=4
    mask = Image.new('L', (size[0]*scale,size[1]*scale))
    ImageDraw.Draw(mask).rounded_rectangle(tuple(v*scale for v in box), radius*scale, fill=255)
    return mask.resize(size,Image.Resampling.LANCZOS)

def gradient(size, top, bottom):
    image = Image.new('RGBA', size)
    draw = ImageDraw.Draw(image)
    for y in range(size[1]):
        t = y / max(1, size[1]-1)
        c = tuple(round(a+(b-a)*t) for a,b in zip(top,bottom))
        draw.line((0,y,size[0],y), fill=c+(255,))
    return image

def panel(size, top, bottom, radius, rim=2):
    w,h=size
    image=gradient(size,top,bottom)
    outer=rounded(size,(0,0,w-1,h-1),radius)
    edge=ImageChops.subtract(outer,rounded(size,(rim,rim,w-rim-1,h-rim-1),max(1,radius-rim)))
    shine=gradient(size,(255,255,255),(141,192,179))
    shine.putalpha(edge.point(lambda v:round(v*.6)))
    image=Image.alpha_composite(image,shine)
    image.putalpha(outer)
    return image

def save(name,image):
    if ALLIANCE:
        if name not in ('frame','table','plate','well','button','button-active','announcement'): return
        name='alliance-'+name
    image.save(OUT / (name+'.png'),optimize=True)
    save_tga(image, OUT / (name+'.tga'))
    print(name, image.size)

# The ivory tile face is unchanged: this also preserves the minimap icon.
save('tile-face',panel((128,128),(255,255,251),(234,239,228),10,2))


def surface(size, base, seed, kind='leather'):
    rng = random.Random(seed)
    result = Image.new('RGBA', size)
    pixels = []
    for y in range(size[1]):
        for x in range(size[0]):
            light = 3 * (1 - y / size[1]) - 2 * x / size[0]
            if kind == 'wood':
                grain = 3.0 * math.sin(y * .43 + 1.7 * math.sin(x * .015))
                grain += 1.3 * math.sin(y * 1.9 + x * .018)
            else:
                grain = 1.0 * math.sin(x * 2.1 + y * 1.3)
                grain += .7 * math.cos(x * .19 - y * .37)
            noise = rng.uniform(-2.5, 2.5) + grain + light
            pixels.append(tuple(max(0, min(255, round(v + noise))) for v in base) + (255,))
    result.putdata(pixels)
    return result


def metal_panel(size, top, bottom, radius=8, border=4):
    w, h = size
    result = gradient(size, top, bottom)
    draw = ImageDraw.Draw(result)
    draw.rounded_rectangle((0,0,w-1,h-1),radius,fill=(39,23,12,255))
    draw.rounded_rectangle((1,1,w-2,h-2),radius,outline=(208,160,79,255),width=2)
    draw.rounded_rectangle((3,3,w-4,h-4),max(1,radius-2),outline=(89,53,21,255),width=2)
    interior = gradient(size,top,bottom)
    result.paste(interior,(0,0),rounded(size,(border,border,w-border-1,h-border-1),max(1,radius-border)))
    draw = ImageDraw.Draw(result)
    draw.line((radius+2,5,w-radius-3,5),fill=(255,220,144,130),width=1)
    result.putalpha(rounded(size,(0,0,w-1,h-1),radius))
    return result


def rivet(draw,x,y,r=3):
    draw.ellipse((x-r-1,y-r-1,x+r+1,y+r+1),fill=(28,15,8,255))
    draw.ellipse((x-r,y-r,x+r,y+r),fill=(151,98,40,255))
    draw.arc((x-r,y-r,x+r,y+r),190,350,fill=(245,199,102,255),width=1)
    draw.point((x-1,y-1),fill=(255,222,152,255))


# Warm tile edges, parchment actions and burnished bronze active actions.
save('tile-side',panel((128,128),(176,139,83),(82,54,27),10,1))
shadow=Image.new('RGBA',(128,128),(12,5,2,0))
mask=rounded((128,128),(8,8,119,118),12).filter(ImageFilter.GaussianBlur(7))
shadow.putalpha(mask.point(lambda v:round(v*.42)))
save('shadow',shadow)
save('button',metal_panel((256,64),(184,212,237) if ALLIANCE else (242,221,178),(110,158,202) if ALLIANCE else (193,157,102),8,5))
save('button-active',metal_panel((256,64),(45,93,151) if ALLIANCE else (143,87,25),(18,48,88) if ALLIANCE else (77,40,12),8,5))
save('announcement',metal_panel((256,128),(21,42,65) if ALLIANCE else (55,32,21),(12,24,42) if ALLIANCE else (23,16,13),10,5))

plate=metal_panel((256,256),(21,42,65) if ALLIANCE else (62,44,29),(12,24,42) if ALLIANCE else (33,25,20),10,5)
draw=ImageDraw.Draw(plate)
for x,y in ((10,10),(245,10),(10,245),(245,245)):
    rivet(draw,x,y,3)
save('plate',plate)
save('well',metal_panel((256,256),(9,21,38) if ALLIANCE else (28,24,20),(5,13,25) if ALLIANCE else (17,15,14),10,5))

# The existing window rectangle gets an oak-and-bronze skin; no new UI nodes.
size=(1024,1024)
frame=surface(size,(13,25,43) if ALLIANCE else (43,25,17),20261123,'wood')
draw=ImageDraw.Draw(frame)
for inset,tint in ((0,(19,10,6,255)),(2,(174,120,54,255)),(4,(76,43,19,255)),(8,(21,12,8,255))):
    draw.rounded_rectangle((inset,inset,size[0]-1-inset,size[1]-1-inset),12,outline=tint,width=2)
# The header is already 104 px high in the scene; the grain needs no baked text.
save('frame',frame)

# Deep red leather with fine grain, stitched inner edge, oak rail and bronze
# corner brackets. Decoration stays inside the existing table's perimeter.
size=(1024,512)
table=surface(size,(13,28,48) if ALLIANCE else (47,27,17),20261124,'wood')
leather=surface(size,(16,46,91) if ALLIANCE else (66,18,20),20261125)
table.paste(leather,(0,0),rounded(size,(12,12,1011,499),14))
draw=ImageDraw.Draw(table)
draw.rounded_rectangle((1,1,1022,510),18,outline=(188,130,56,255),width=2)
draw.rounded_rectangle((5,5,1018,506),15,outline=(23,12,7,255),width=3)
draw.rounded_rectangle((11,11,1012,500),14,outline=(107,66,30,255),width=2)
for x in range(30,995,12):
    draw.line((x,19,x+5,19),fill=(69,107,149,255) if ALLIANCE else (136,76,49,255))
    draw.line((x,492,x+5,492),fill=(55,88,130,255) if ALLIANCE else (113,58,39,255))
for y in range(30,481,12):
    draw.line((19,y,19,y+5),fill=(69,107,149,255) if ALLIANCE else (136,76,49,255))
    draw.line((1004,y,1004,y+5),fill=(55,88,130,255) if ALLIANCE else (113,58,39,255))
for cx,cy,sx,sy in ((2,2,1,1),(1021,2,-1,1),(2,509,1,-1),(1021,509,-1,-1)):
    points=[(cx,cy),(cx+29*sx,cy),(cx+7*sx,cy+8*sy),(cx,cy+29*sy)]
    draw.polygon(points,fill=(136,88,34,255),outline=(222,175,83,255))
    rivet(draw,cx+6*sx,cy+6*sy,2)
table.putalpha(rounded(size,(0,0,1023,511),18))
save('table',table)

if ALLIANCE:
    raise SystemExit(0)

# A faction-neutral bronze compass emblem on a navy tile back. PNG is the
# uncropped 3:4 face; WoW uses the same face padded to a power-of-two square.
back=metal_panel((96,128),(26,42,66),(12,22,37),6,4)
draw=ImageDraw.Draw(back)
draw.rounded_rectangle((9,10,86,117),4,outline=(98,77,43,255),width=1)
for points in ([(48,36),(68,64),(48,92),(28,64)],[(48,46),(60,64),(48,82),(36,64)]):
    draw.line(points+[points[0]],fill=(203,157,72,255),width=2)
draw.ellipse((43,59,53,69),fill=(224,180,91,255))
for x,y in ((48,27),(48,101),(20,64),(76,64)):
    draw.ellipse((x-2,y-2,x+2,y+2),fill=(175,124,51,255))
back.save(OUT/'Back.png',optimize=True)
padded=Image.new('RGBA',(128,128),(13,23,37,255))
padded.alpha_composite(back,(16,0))
save_tga(padded, OUT/'Back.tga')
print('Back',back.size,'WoW padded',padded.size)

(OUT/'README.md').write_text('Original procedural tavern UI materials, generated by tools/build_skin.py.\n'
    'Deep red leather, oak, parchment and bronze; no text or tile glyphs are baked into UI panels.\n'
    'Preview builds use PNG. WoW builds use lossless TGA, storing alpha only when needed. Back.png is 96x128; Back.tga is padded to 128x128 for the existing UV crop.\n'
    'The layout, score coordinates, seat wind rotations and hit boxes remain in UI/Scene.lua unchanged.\n',encoding='utf-8')
