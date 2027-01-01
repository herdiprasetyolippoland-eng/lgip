"""Menyusun ulang web/volume/pdf.js dari field/www/ba.js dan bersama.js.  python3 web/volume/sumber/susun.py
Model 3D dibundel terpisah: npx esbuild model3d.js --bundle --minify --format=iife --legal-comments=inline --outfile=../model3d.js (three.js 0.160.0)."""
import pathlib, re
A = pathlib.Path(__file__).resolve().parents[3]
def pdf():
    b = (A / "field/www/ba.js").read_text("utf-8"); ll = re.search(r"const LL81 = '([^']+)'", (A / "field/www/bersama.js").read_text("utf-8")).group(0)
    return ("// Mesin PDF berita acara, salinan bagian field/www/ba.js dan logo dari bersama.js. Dicocokkan test_v3280.py: ubah sumbernya, lalu jalankan web/volume/sumber/susun.py.\n"
            + ll + ";\n" + b[b.index("const LB9"):b.index("// ---------- isi baku")] + b[b.index("const ANG9"):b.index("const ISI9")])
if __name__ == "__main__": (A / "web/volume/pdf.js").write_text(pdf(), "utf-8")
