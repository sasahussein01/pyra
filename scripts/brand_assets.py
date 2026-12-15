"""Generate Pyra's launcher raster layers and a 1:1 icon size proof."""
import io
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
import cairosvg

root = Path(__file__).resolve().parents[1]
res = root / 'android/app/src/main/res'
brand = root / 'assets/brand'
background = (0, 0, 0, 255)


def bits(n, mode='legacy'):
    big = n * 4
    art = Image.open(io.BytesIO(cairosvg.svg2png(url=str(brand/'pyra-mark.svg'), output_width=big, output_height=big))).convert('RGBA')
    if mode == 'adaptive':
        return art.resize((n, n), Image.Resampling.LANCZOS)
    art = Image.new('RGBA', (big, big), background).convert('RGBA')
    layer = Image.open(io.BytesIO(cairosvg.svg2png(url=str(brand/'pyra-mark.svg'), output_width=big, output_height=big))).convert('RGBA')
    art.alpha_composite(layer)
    if mode == 'round':
        mask = Image.new('L', (big, big)); ImageDraw.Draw(mask).ellipse((0, 0, big-1, big-1), fill=255)
        art.putalpha(mask)
    else:
        mask = Image.new('L', (big, big)); ImageDraw.Draw(mask).rounded_rectangle((0, 0, big-1, big-1), radius=big//5, fill=255)
        art.putalpha(mask)
    return art.resize((n, n), Image.Resampling.LANCZOS)


for density, n in {'mdpi':48, 'hdpi':72, 'xhdpi':96, 'xxhdpi':144, 'xxxhdpi':192}.items():
    dest = res/f'mipmap-{density}'
    for suffix, mode, px in [('', 'legacy', n), ('_round', 'round', n), ('_foreground', 'adaptive', n*9//4)]:
        bits(px, mode).save(dest/f'ic_launcher{suffix}.png')
bits(192).save(brand/'pyra-icon.png')
pro = Image.new('RGB', (760, 346), '#151515')
draw = ImageDraw.Draw(pro)
font = lambda name, size: ImageFont.truetype(str(root/'assets/fonts'/f'Inter-{name}.ttf'), size)
draw.text((32,28), 'Pyra / launcher icon', fill='#fafaf7', font=font('SemiBold',25))
draw.text((32,64), 'Actual pixel sizes · Android masks vary by launcher', fill='#afafac', font=font('Regular',14))
for n,x in [(48,83),(72,229),(96,390),(192,604)]:
    # Default generation makes a round and a rounded-square legacy image.
    im=bits(n); pro.paste(im,(x-n//2,190-n//2),im)
    draw.text((x,299), 'Pyra', anchor='mt', fill='#fafaf7', font=font('Medium',16))
    draw.text((x,324), f'{n} px', anchor='mt', fill='#afafac', font=font('Regular',12))
pro.save('/downloads/pyra_launcher_sizes.png')
