import sys
import urllib.request
import os
import json

try:
    from PIL import Image
except ImportError:
    import subprocess
    subprocess.check_call([sys.executable, '-m', 'pip', 'install', 'pillow'])
    from PIL import Image


def image_to_lua_rects(img_path, out_path, max_width=760, max_height=480):
    temp_img = None
    try:
        if img_path.lower().split("?")[0].endswith(".svg"):
            tmp_out = out_path + ".tmp"
            with open(tmp_out, 'w', encoding='utf-8') as f:
                f.write(f'return {{ error = {json.dumps("SVG vector image (preview link above)")} }}')
            os.replace(tmp_out, out_path)
            return

        # If it's a URL, download it first
        if img_path.startswith('http://') or img_path.startswith('https://'):
            temp_img = out_path + ".img"
            req = urllib.request.Request(img_path, headers={'User-Agent': 'Mozilla/5.0'})
            with urllib.request.urlopen(req, timeout=10) as resp, open(temp_img, 'wb') as tf:
                tf.write(resp.read())
            img_path = temp_img

        img = Image.open(img_path).convert('RGB')
        src_w, src_h = img.size

        # Resize preserving aspect ratio (never upscale past sharp source size)
        img.thumbnail((max_width, max_height), Image.Resampling.LANCZOS)

        width, height = img.size
        pixels = img.load()
        img.close()

        rects = []
        for y in range(height):
            x = 0
            while x < width:
                r, g, b = pixels[x, y]
                run = 1
                while x + run < width:
                    nr, ng, nb = pixels[x + run, y]
                    if abs(r - nr) + abs(g - ng) + abs(b - nb) < 10:
                        run += 1
                    else:
                        break
                rects.append(f"{{{x},{y},{run},{r},{g},{b}}}")
                x += run

        tmp_out = out_path + ".tmp"
        with open(tmp_out, 'w', encoding='utf-8') as f:
            f.write("return {\n")
            f.write(f"  w={width}, h={height}, src_w={src_w}, src_h={src_h},\n")
            f.write("  rects={\n")
            f.write(",\n".join(rects))
            f.write("\n  }\n}\n")
        os.replace(tmp_out, out_path)

    except Exception as e:
        tmp_out = out_path + ".tmp"
        with open(tmp_out, 'w', encoding='utf-8') as f:
            f.write(f'return {{ error = {json.dumps(str(e))} }}')
        try:
            os.replace(tmp_out, out_path)
        except Exception:
            pass

    finally:
        if temp_img and os.path.exists(temp_img):
            try:
                os.remove(temp_img)
            except Exception:
                pass


if __name__ == '__main__':
    if len(sys.argv) < 3:
        print("Usage: python img_to_rects.py <in_img> <out_lua> [max_width] [max_height]")
        sys.exit(1)

    max_w = int(sys.argv[3]) if len(sys.argv) > 3 else 760
    max_h = int(sys.argv[4]) if len(sys.argv) > 4 else 480

    image_to_lua_rects(sys.argv[1], sys.argv[2], max_w, max_h)
