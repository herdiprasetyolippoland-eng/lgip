"""Simulasi kerja lapangan QField memakai mesin QGIS yang sama (PyQGIS).

    /usr/bin/python3.12 tests/qfield_simulate.py <folder_proyek_hasil_unzip> <kode_alat>

Memeriksa paket (layer valid, formulir, nilai otomatis) lalu menambah 3 titik ber-Z (satu berfoto),
1 garis dan 1 area seperti yang dilakukan surveyor, dan menyimpannya ke GeoPackage.
Mencetak JSON hasil pemeriksaan.
"""
import json
import os
import sys

sys.path.insert(0, "/usr/lib/python3/dist-packages")
from qgis.core import (QgsApplication, QgsExpressionContextUtils, QgsFeature, QgsGeometry, QgsPoint,  # noqa: E402
                       QgsProject, QgsVectorLayerUtils)

QgsApplication.setPrefixPath("/usr", True)
app = QgsApplication([], False)
app.initQgis()
folder, alat = sys.argv[1], sys.argv[2]
prj = QgsProject.instance()
ok = prj.read(os.path.join(folder, "lgip_lapangan.qgs"))
out = {"proyek_terbaca": ok, "crs": prj.crs().authid(), "judul": prj.title(), "layer": {}}
L = {l.name(): l for l in prj.mapLayers().values()}
for n, l in L.items():
    out["layer"][n] = {"valid": l.isValid(), "fitur": l.featureCount() if hasattr(l, "featureCount") else None,
                       "hanya_baca": l.readOnly() if hasattr(l, "readOnly") else None}
tp = L["Titik survey"]
out["widget"] = {f.name(): tp.editorWidgetSetup(i).type() for i, f in enumerate(tp.fields())}
ext = prj.viewSettings().defaultViewExtent()
out["extent"] = [round(ext.xMinimum(), 1), round(ext.yMinimum(), 1), round(ext.xMaximum(), 1), round(ext.yMaximum(), 1)]
# daftar pilihan ValueRelation
out["pilihan_kode"] = L["Kamus kode"].featureCount()
out["pilihan_alat"] = [f["kode"] for f in L["Alat laik pakai"].getFeatures()]
cx, cy = (ext.xMinimum() + ext.xMaximum()) / 2, (ext.yMinimum() + ext.yMaximum()) / 2
ctx = tp.createExpressionContext()
tp.startEditing()
defaults = None
for i, (dx, dy, z, kode, foto) in enumerate([(0, 0, 31.25, "PT", "DCIM/titik_1.jpg"), (5, 0, 31.4, "PT", ""), (5, 5, 30.95, "BM", "")]):
    f = QgsVectorLayerUtils.createFeature(tp, QgsGeometry(QgsPoint(cx + dx, cy + dy, z)), {}, ctx)
    if defaults is None:
        defaults = {k: (str(f[k]) if f[k] is not None else None) for k in ("uuid", "no_titik", "metode", "waktu")}
    f["kode"], f["alat"], f["surveyor"], f["tinggi_antena"] = kode, alat, "Surveyor Uji", 1.8
    f["deskripsi"] = f"titik {i + 1}"
    f["no_titik"] = str(i + 1)
    if foto:
        f["foto"] = foto
    assert tp.addFeature(f)
out["nilai_otomatis"] = defaults
out["simpan_titik"] = tp.commitChanges()
gl = L["Garis survey"]
gl.startEditing()
f = QgsVectorLayerUtils.createFeature(gl, QgsGeometry.fromPolyline([QgsPoint(cx, cy, 31), QgsPoint(cx + 20, cy, 31.2)]), {}, gl.createExpressionContext())
f["kode"], f["deskripsi"], f["alat"] = "JLN", "tepi jalan", alat
gl.addFeature(f)
out["simpan_garis"] = gl.commitChanges()
ar = L["Area survey"]
ar.startEditing()
ring = [QgsPoint(cx, cy, 30), QgsPoint(cx + 10, cy, 30), QgsPoint(cx + 10, cy + 10, 30), QgsPoint(cx, cy, 30)]
f = QgsVectorLayerUtils.createFeature(ar, QgsGeometry.fromPolygonXY([[p for p in []]]), {}, ar.createExpressionContext())
from qgis.core import QgsLineString, QgsPolygon  # noqa: E402
poly = QgsPolygon()
poly.setExteriorRing(QgsLineString(ring))
f.setGeometry(QgsGeometry(poly))
f["kode"], f["deskripsi"] = "BGN", "bangunan"
ar.addFeature(f)
out["simpan_area"] = ar.commitChanges()
out["ro_titik_kontrol_tidak_bisa_edit"] = not L["Titik kontrol BM/CP"].startEditing()
os.makedirs(os.path.join(folder, "DCIM"), exist_ok=True)
open(os.path.join(folder, "DCIM", "titik_1.jpg"), "wb").write(
    bytes.fromhex("ffd8ffe000104a46494600010100000100010000ffd9"))
print(json.dumps(out, default=str))
app.exitQgis()
