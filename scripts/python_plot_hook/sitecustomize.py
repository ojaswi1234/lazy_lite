"""Automatic matplotlib / seaborn / pandas / scikit-learn plot capture hook
for Lite XL's integrated bottom terminal.

Only activates when LITE_TERM_PLOTS_DIR is present in the environment AND
matplotlib.pyplot is actually imported by user code (zero overhead otherwise).
"""

from __future__ import annotations

import importlib.abc
import importlib.util
import json
import os
import sys
import time


def _delegate_existing_sitecustomize() -> None:
    """Load any user/project sitecustomize.py located after this hook on sys.path."""
    this_dir = os.path.normcase(os.path.abspath(os.path.dirname(__file__)))
    for entry in list(sys.path):
        try:
            cand_dir = os.path.normcase(os.path.abspath(entry or "."))
        except Exception:
            continue
        if cand_dir == this_dir:
            continue
        cand_file = os.path.join(entry or ".", "sitecustomize.py")
        if os.path.isfile(cand_file):
            try:
                spec = importlib.util.spec_from_file_location("_upstream_sitecustomize", cand_file)
                if spec and spec.loader:
                    mod = importlib.util.module_from_spec(spec)
                    spec.loader.exec_module(mod)
            except Exception:
                pass
            break


_delegate_existing_sitecustomize()

_PLOTS_DIR = os.environ.get("LITE_TERM_PLOTS_DIR", "").strip()
_HOOK_INSTALLED = False
_PLOT_SEQ = 0


def _read_viewer_target_size() -> tuple[int, int]:
    """Read current bottom-terminal plot viewport dimensions written by TermView."""
    default_w, default_h = 760, 480
    if not _PLOTS_DIR:
        return default_w, default_h
    try:
        size_file = os.path.join(_PLOTS_DIR, ".viewer_size")
        if os.path.isfile(size_file):
            with open(size_file, "r", encoding="utf-8") as f:
                parts = f.read().strip().split(",")
            if len(parts) == 2:
                w = max(320, min(1400, int(float(parts[0]))))
                h = max(200, min(900, int(float(parts[1]))))
                return w, h
    except Exception:
        pass
    return default_w, default_h


def _write_rects_from_png(png_path: str, out_lua: str, max_w: int, max_h: int) -> bool:
    """Rasterize cropped high-DPI PNG directly via Pillow for crisp 1:1 viewer pixels."""
    try:
        from PIL import Image
        with Image.open(png_path) as im:
            rgb = im.convert("RGB")
            src_w, src_h = rgb.size
            rgb.thumbnail((max_w, max_h), Image.Resampling.LANCZOS)
            width, height = rgb.size
            pix = rgb.load()
            rects = []
            for y in range(height):
                x = 0
                while x < width:
                    r, g, b = pix[x, y]
                    run = 1
                    while x + run < width:
                        nr, ng, nb = pix[x + run, y]
                        if abs(r - nr) + abs(g - ng) + abs(b - nb) < 10:
                            run += 1
                        else:
                            break
                    rects.append(f"{{{x},{y},{run},{r},{g},{b}}}")
                    x += run
        tmp_out = out_lua + ".tmp"
        with open(tmp_out, "w", encoding="utf-8") as f:
            f.write(f"return {{\n  w={width}, h={height}, src_w={src_w}, src_h={src_h},\n  rects={{\n")
            f.write(",\n".join(rects))
            f.write("\n  }\n}\n")
        os.replace(tmp_out, out_lua)
        return True
    except Exception:
        return False


def _write_rects_from_rgba(rgba_bytes: bytes, src_w: int, src_h: int, out_lua: str, max_w: int = 760, max_h: int = 480) -> bool:
    """Downsample RGBA image buffer and write run-length compressed Lua rects atomically."""
    if src_w <= 0 or src_h <= 0:
        return False
    width, height = src_w, src_h

    # Fast path 1: Pillow LANCZOS resize
    try:
        from PIL import Image
        img = Image.frombuffer("RGBA", (src_w, src_h), rgba_bytes, "raw", "RGBA", 0, 1).convert("RGB")
        img.thumbnail((max_w, max_h), Image.Resampling.LANCZOS)
        width, height = img.size
        pix = img.load()
        rects = []
        for y in range(height):
            x = 0
            while x < width:
                r, g, b = pix[x, y]
                run = 1
                while x + run < width:
                    nr, ng, nb = pix[x + run, y]
                    if abs(r - nr) + abs(g - ng) + abs(b - nb) < 10:
                        run += 1
                    else:
                        break
                rects.append(f"{{{x},{y},{run},{r},{g},{b}}}")
                x += run
        tmp_out = out_lua + ".tmp"
        with open(tmp_out, "w", encoding="utf-8") as f:
            f.write(f"return {{\n  w={width}, h={height}, src_w={src_w}, src_h={src_h},\n  rects={{\n")
            f.write(",\n".join(rects))
            f.write("\n  }\n}\n")
        os.replace(tmp_out, out_lua)
        img.close()
        return True
    except Exception:
        pass

    # Fast path 2: NumPy stride resize (matplotlib always ships with numpy)
    try:
        import numpy as np
        arr = np.frombuffer(rgba_bytes, dtype=np.uint8).reshape((src_h, src_w, 4))[:, :, :3]
        scale = min(1.0, max_w / float(src_w), max_h / float(src_h))
        width = max(1, int(round(src_w * scale)))
        height = max(1, int(round(src_h * scale)))
        yi = np.linspace(0, src_h - 1, height).astype(np.int32)
        xi = np.linspace(0, src_w - 1, width).astype(np.int32)
        small = arr[np.ix_(yi, xi)]
        rects = []
        for y in range(height):
            row = small[y]
            x = 0
            while x < width:
                r, g, b = int(row[x, 0]), int(row[x, 1]), int(row[x, 2])
                run = 1
                while x + run < width:
                    nr, ng, nb = int(row[x + run, 0]), int(row[x + run, 1]), int(row[x + run, 2])
                    if abs(r - nr) + abs(g - ng) + abs(b - nb) < 10:
                        run += 1
                    else:
                        break
                rects.append(f"{{{x},{y},{run},{r},{g},{b}}}")
                x += run
        tmp_out = out_lua + ".tmp"
        with open(tmp_out, "w", encoding="utf-8") as f:
            f.write(f"return {{\n  w={width}, h={height}, src_w={src_w}, src_h={src_h},\n  rects={{\n")
            f.write(",\n".join(rects))
            f.write("\n  }\n}\n")
        os.replace(tmp_out, out_lua)
        return True
    except Exception:
        return False


def _save_figure(fig, explicit_png: str | None = None) -> None:
    global _PLOT_SEQ
    if not _PLOTS_DIR:
        return
    try:
        os.makedirs(_PLOTS_DIR, exist_ok=True)
        _PLOT_SEQ += 1
        stamp = int(time.time() * 1000)
        pid = os.getpid()
        stem = f"plot_{stamp}_{pid}_{_PLOT_SEQ:03d}"
        png_path = os.path.join(_PLOTS_DIR, stem + ".png")
        lua_path = os.path.join(_PLOTS_DIR, stem + ".rects.lua")
        meta_path = os.path.join(_PLOTS_DIR, stem + ".meta.json")

        # Determine figure title if set
        title = ""
        try:
            if getattr(fig, "_suptitle", None) and fig._suptitle.get_text():
                title = fig._suptitle.get_text().strip()
            elif getattr(fig, "axes", None):
                for ax in fig.axes:
                    t = ax.get_title()
                    if t and t.strip():
                        title = t.strip()
                        break
        except Exception:
            pass
        if not title and explicit_png:
            title = os.path.basename(explicit_png)
        if not title:
            title = f"Figure {_PLOT_SEQ}"

        fig.savefig(png_path, dpi=200, bbox_inches="tight")
        target_w, target_h = _read_viewer_target_size()

        # Prefer tightly-cropped 200-DPI PNG for exact 1:1 viewer sharpness; fallback to RGBA canvas
        ok_rects = _write_rects_from_png(png_path, lua_path, max_w=target_w, max_h=target_h)
        if not ok_rects:
            try:
                fig.canvas.draw()
                cw, ch = fig.canvas.get_width_height()
                rgba = bytes(fig.canvas.buffer_rgba())
                _write_rects_from_rgba(rgba, cw, ch, lua_path, max_w=target_w, max_h=target_h)
            except Exception:
                pass

        tmp_meta = meta_path + ".tmp"
        with open(tmp_meta, "w", encoding="utf-8") as f:
            json.dump({"title": title, "png": png_path, "rects": lua_path, "ts": time.time()}, f)
        os.replace(tmp_meta, meta_path)
    except Exception:
        pass


def _patch_pyplot(plt_mod) -> None:
    global _HOOK_INSTALLED
    if _HOOK_INSTALLED:
        return
    _HOOK_INSTALLED = True

    try:
        # Force non-blocking Agg backend inside integrated terminal unless already initialized GUI-safe
        import matplotlib
        try:
            if not getattr(matplotlib, "_litexl_backend_set", False):
                matplotlib.use("Agg", force=True)
                matplotlib._litexl_backend_set = True
        except Exception:
            pass
    except Exception:
        pass

    orig_show = getattr(plt_mod, "show", None)

    def _litexl_show(*args, **kwargs):
        try:
            fignums = list(plt_mod.get_fignums())
            for fnum in fignums:
                fig = plt_mod.figure(fnum)
                _save_figure(fig)
            if fignums:
                sys.stdout.write(f"\n[LiteXL Plots] Captured {len(fignums)} figure(s) -> PLOTS tab\n")
                sys.stdout.flush()
        except Exception:
            pass
        if orig_show and os.environ.get("LITE_TERM_ALLOW_GUI_SHOW") == "1":
            return orig_show(*args, **kwargs)
        # Clear figures after show just like interactive modal close so subsequent plots start fresh
        try:
            plt_mod.close("all")
        except Exception:
            pass

    plt_mod.show = _litexl_show

    # Also capture explicit fig.savefig() calls when user writes scripts without plt.show()
    try:
        from matplotlib.figure import Figure
        if not getattr(Figure, "_litexl_savefig_patched", False):
            orig_savefig = Figure.savefig

            def _litexl_savefig(self, fname, *args, **kwargs):
                res = orig_savefig(self, fname, *args, **kwargs)
                try:
                    if isinstance(fname, (str, os.PathLike)):
                        fstr = os.fspath(fname)
                        norm_p = os.path.normcase(os.path.abspath(fstr))
                        norm_dir = os.path.normcase(os.path.abspath(_PLOTS_DIR))
                        if not norm_p.startswith(norm_dir) and fstr.lower().endswith((".png", ".jpg", ".jpeg", ".webp", ".bmp")):
                            _save_figure(self, explicit_png=fstr)
                except Exception:
                    pass
                return res

            Figure.savefig = _litexl_savefig
            Figure._litexl_savefig_patched = True
    except Exception:
        pass


if _PLOTS_DIR:
    # Ensure interactive matplotlib/pyplot doesn't fail on display check on Linux/WSL or pop blocking Tk windows
    if not os.environ.get("MPLBACKEND"):
        os.environ["MPLBACKEND"] = "Agg"

    class _LiteXLPlotLoader(importlib.abc.Loader):
        def __init__(self, wrapped_loader):
            self._wrapped = wrapped_loader

        def create_module(self, spec):
            if hasattr(self._wrapped, "create_module"):
                return self._wrapped.create_module(spec)
            return None

        def exec_module(self, module):
            self._wrapped.exec_module(module)
            if module.__name__ == "matplotlib.pyplot":
                _patch_pyplot(module)

    class _LiteXLPlotFinder(importlib.abc.MetaPathFinder):
        _in_lookup = False

        def find_spec(self, fullname, path, target=None):
            if fullname != "matplotlib.pyplot" or self._in_lookup:
                return None
            self._in_lookup = True
            try:
                spec = importlib.util.find_spec(fullname)
                if spec and spec.loader:
                    spec.loader = _LiteXLPlotLoader(spec.loader)
                    return spec
            except Exception:
                pass
            finally:
                self._in_lookup = False
            return None

    sys.meta_path.insert(0, _LiteXLPlotFinder())
