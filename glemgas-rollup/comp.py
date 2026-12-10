import sys
from PIL import Image, ImageDraw, ImageFilter, ImageChops, ImageEnhance
import numpy as np
SRC=sys.argv[1]; OUT=sys.argv[2]
ov=Image.open(SRC+'/3.jpg').convert('RGB')
# --- cutout white bg via flood fill from border
w,h=ov.size
mark=ov.copy()
for p in [(0,0),(w-1,0),(0,h-1),(w-1,h-1),(w//2,5),(w//2,h-5),(5,h//2),(w-5,h//2),(w//2,1700),(w//2,1640)]:
    if sum(mark.getpixel(p))>700:
        ImageDraw.floodfill(mark,p,(255,0,255),thresh=14)
m=np.asarray(mark)
bg=(m[:,:,0]==255)&(m[:,:,1]==0)&(m[:,:,2]==255)
alpha=Image.fromarray(np.where(bg,0,255).astype('uint8')).filter(ImageFilter.GaussianBlur(1.2))
# --- lamb into window
WX0,WY0,WX1,WY1=175,932,1240,1255
ww,wh=WX1-WX0,WY1-WY0
lamb=Image.open(SRC+'/9.webp').convert('RGB')
lc=lamb.crop((0,430,756,905))           # burner glow edge -> lamb -> veggies top
s=wh/lc.size[1]; lc=lc.resize((int(lc.size[0]*s),wh),Image.LANCZOS)
# warm grade
lc=ImageEnhance.Contrast(lc).enhance(1.08); lc=ImageEnhance.Color(lc).enhance(1.02)
layer=Image.new('RGB',(ww,wh),(16,14,18))
x0=(ww-lc.size[0])//2
# horizontal fade mask
mk=Image.new('L',lc.size,255); md=np.asarray(mk).astype(float)
xs=np.linspace(0,1,lc.size[0]); fade=np.clip(np.minimum(xs,1-xs)/0.18,0,1)
ys=np.linspace(0,1,lc.size[1]); vf=np.clip(np.minimum(ys,1-ys)/0.12,0,1)
md=(np.outer(vf,fade)*255).astype('uint8')
layer.paste(lc,(x0,0),Image.fromarray(md))
# warm glow spill to sides
glow=Image.new('RGB',(ww,wh),(0,0,0)); gd=ImageDraw.Draw(glow)
gd.ellipse((ww*0.18,-wh*0.3,ww*0.82,wh*1.1),fill=(70,30,6))
glow=glow.filter(ImageFilter.GaussianBlur(70))
layer=ImageChops.add(layer,glow)
# glass tint + diagonal reflection
arr=np.asarray(layer).astype(float)*0.86
yy,xx=np.mgrid[0:wh,0:ww]
band=np.exp(-(((xx*0.35+yy)-wh*0.25)/(wh*0.18))**2)*28
arr=np.clip(arr+band[...,None],0,255).astype('uint8')
ov.paste(Image.fromarray(arr),(WX0,WY0))
# inner shadow on glass edge
ov=ov.convert('RGBA'); ov.putalpha(alpha)
bbox=(40,395,1372,1620)
ov.crop(bbox).save(OUT+'/oven.png')
# logo badge
Image.open(SRC+'/3.jpg').crop((612,1368,801,1412)).save(OUT+'/logo.png')
print('done',bbox)
