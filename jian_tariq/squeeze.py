"""Godot puts pictures into the app unzipped. Zip them: a smaller download, and Android unzips them as they are read.
usage: python squeeze.py <in.apk> <out.apk>   (align and sign afterwards)"""
import sys, zipfile
a, b = sys.argv[1:3]
with zipfile.ZipFile(a) as src, zipfile.ZipFile(b, "w") as dst:
    for i in src.infolist():
        if i.filename.startswith("META-INF/"):
            continue                              # the old signature
        zip_it = i.compress_type == zipfile.ZIP_DEFLATED or i.filename.endswith((".ctex", ".scn"))
        new = zipfile.ZipInfo(i.filename, (1981, 1, 1, 1, 1, 2))
        new.compress_type = zipfile.ZIP_DEFLATED if zip_it else zipfile.ZIP_STORED
        dst.writestr(new, src.read(i), compresslevel=9)
