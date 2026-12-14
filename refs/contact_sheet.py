"""One picture with every fighter's T-pose and profile side by side: refs/contact_sheet.png"""
import os
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
ids = sorted(d for d in os.listdir(HERE) if os.path.isdir(os.path.join(HERE, d)))
W, H, LABEL = 300, 300, 22
cols = 5
rows = (len(ids) + cols - 1) // cols
sheet = Image.new("RGB", (cols * W * 2, rows * (H + LABEL)), "white")
draw = ImageDraw.Draw(sheet)
for i, fid in enumerate(ids):
    x, y = (i % cols) * W * 2, (i // cols) * (H + LABEL)
    for j, name in enumerate(("tpose_front.png", "profile.png")):
        p = os.path.join(HERE, fid, name)
        if os.path.exists(p):
            im = Image.open(p).convert("RGB")
            im.thumbnail((W, H))
            sheet.paste(im, (x + j * W + (W - im.width) // 2, y + LABEL + (H - im.height) // 2))
    draw.text((x + 6, y + 4), fid, fill="black")
out = os.path.join(HERE, "contact_sheet.png")
sheet.save(out)
print(out)
