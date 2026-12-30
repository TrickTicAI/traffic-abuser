"""Compose the neutral detail sheet and six phases of each perspective clip."""
import json
from PIL import Image, ImageDraw, ImageFont, ImageOps


def sheets(frames, reference, dest, clips):
    dest.parent.mkdir(parents=True,exist_ok=True)
    ref = Image.open(reference).convert("RGB")
    ink, label = "#efebe6", "#d8d3cd"
    background = "#2e3135"
    def tile(key):
        im = Image.open(frames/(key+".png")).convert("RGBA")
        return Image.alpha_composite(Image.new("RGBA",im.size,"#64676b"),im).convert("RGB")
    def title(draw, xy, text, size=18, color=ink):
        draw.text(xy,text,fill=color,font=ImageFont.load_default(size=size))
    side = tile("back-r").width
    margin, gap = 16, 8
    refwidth = max(300, round(side*.9))
    left = refwidth + 2*margin
    def start(width, height, name):
        sheet = Image.new("RGB",(width,height),background)
        draw = ImageDraw.Draw(sheet)
        title(draw,(margin,12),name,22)
        shown = ImageOps.contain(ref,(refwidth,height-95))
        sheet.paste(shown,(margin,68))
        title(draw,(margin,45),"Design reference",14,label)
        return sheet,draw
    # Crop only the orthographic studio tiles; perspective frames stay full bleed.
    cell = round(side*.60)
    neutral, draw = start(left+4*(cell+gap),104+2*side,"Runner gloves   /   neutral bind pose")
    views = [("back-l","Left · dorsal"),("back-r","Right · dorsal"),("palm-l","Left · palmar"),
             ("palm-r","Right · palmar"),("radial-l","Left · radial"),("ulnar-l","Left · ulnar"),
             ("radial-r","Right · radial"),("ulnar-r","Right · ulnar")]
    for j,(key,caption) in enumerate(views):
        x, y = left+(j%4)*(cell+gap),68+(j//4)*(side+30)
        title(draw,(x,y-20),caption,15,label)
        raw = Image.open(frames/(key+".png")).convert("RGBA")
        box = raw.getchannel("A").getbbox()
        mid = (box[0]+box[2])//2
        neutral.paste(tile(key).crop((mid-cell//2,0,mid-cell//2+cell,side)),(x,y))
    neutral.save(dest,quality=92)
    loops = json.loads((frames/"loops.json").read_text())
    contact_w = min(360,side)
    contact_h = round(contact_w*9/16)
    contact = Image.new("RGB",(160+6*(contact_w+gap),50+len(clips)*(contact_h+gap)),background)
    contact_draw = ImageDraw.Draw(contact)
    title(contact_draw,(margin,12),"Runner gestures   /   90° vertical",22)
    for index,(clip,length) in enumerate(clips.items()):
        cy = 48 + index*(contact_h+gap)
        title(contact_draw,(margin,cy+10),clip,15)
        title(contact_draw,(margin,cy+32),f"{length/30:.2f} s",14,label)
        for i in range(6):
            img = tile(f"{clip}-90-{i}").resize((contact_w,contact_h),Image.Resampling.LANCZOS)
            contact.paste(img,(160+i*(contact_w+gap),cy))

        h = tile(f"{clip}-90-0").height
        row = h+28
        canvas,draw = start(left+6*(side+gap),62+3*row,
                            f"Runner gloves   /   {clip}     {length/30:.2f} s")
        for j,fov in enumerate((70,90,110)):
            for i in range(6):
                x,y = left+i*(side+gap),68+j*row
                title(draw,(x,y-20),f"{fov}° vertical   ·   {i*length/(6 if clip in loops else 5)/30:.2f} s",14,label)
                canvas.paste(tile(f"{clip}-{fov}-{i}"),(x,y))
        if clip == "kill_switch_hold":
            grip = tile("case-grip")
            grip.thumbnail((refwidth,round(refwidth*9/16)))
            y = 102 + round(refwidth*ref.height/ref.width)
            if y+grip.height < canvas.height:
                title(draw,(margin,y-21),"Handle in the right palm",15,label)
                canvas.paste(grip,(margin,y))
        canvas.save(dest.with_name(dest.stem+"-"+clip+dest.suffix),quality=92)
    contact.save(dest.with_name(dest.stem+"-all"+dest.suffix),quality=92)
