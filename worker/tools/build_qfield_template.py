"""Bangun templat proyek QGIS/QField (lgip_worker/templates/qfield_<EPSG>.qgs).

Dijalankan SEKALI oleh pengembang (bukan oleh worker), dengan Python yang memiliki PyQGIS:
    python3 -m lgip_worker.tools_gpkg_sample /tmp/qf   # (otomatis oleh skrip di bawah)
    /usr/bin/python3.12 tools/build_qfield_template.py <folder_sampel> <folder_templates>

Templat berisi: CRS zona UTM, layer GeoPackage berpath relatif, formulir (daftar kode & alat,
nilai otomatis uuid / waktu / akurasi GNSS, foto), simbologi tema Geodetic Datum, basemap online.
Extent & judul diganti per paket oleh worker (placeholder __XMIN__ … __TITLE__).
"""
import os
import re
import sys

sys.path.insert(0, "/usr/lib/python3/dist-packages")
from qgis.core import (Qgis, QgsApplication, QgsCoordinateReferenceSystem, QgsDefaultValue, QgsEditorWidgetSetup,  # noqa: E402
                       QgsFieldConstraints, QgsFillSymbol, QgsLineSymbol, QgsMarkerSymbol, QgsPalLayerSettings,
                       QgsProject, QgsRasterLayer, QgsRectangle, QgsReferencedRectangle, QgsSingleSymbolRenderer,
                       QgsTextFormat, QgsVectorLayer, QgsVectorLayerSimpleLabeling)
from qgis.PyQt.QtGui import QColor  # noqa: E402

SENT = (111111.111, 222222.222, 333333.333, 444444.444)


def widget(l, f, kind, cfg=None):
    i = l.fields().indexOf(f)
    l.setEditorWidgetSetup(i, QgsEditorWidgetSetup(kind, cfg or {}))


def default(l, f, expr, on_update=False):
    l.setDefaultValueDefinition(l.fields().indexOf(f), QgsDefaultValue(expr, on_update))


def alias(l, mapping):
    for f, a in mapping.items():
        l.setFieldAlias(l.fields().indexOf(f), a)


def reuse(l, fields):
    c = l.editFormConfig()
    for f in fields:
        c.setReuseLastValue(l.fields().indexOf(f), True)
    l.setEditFormConfig(c)


def notnull(l, f):
    l.setFieldConstraint(l.fields().indexOf(f), QgsFieldConstraints.ConstraintNotNull, QgsFieldConstraints.ConstraintStrengthHard)


def label(l, field, color="#10233D", size=8):
    s = QgsPalLayerSettings()
    s.fieldName = field
    tf = QgsTextFormat()
    tf.setSize(size)
    tf.setColor(QColor(color))
    buf = tf.buffer()
    buf.setEnabled(True)
    buf.setColor(QColor("#FFFFFF"))
    buf.setSize(0.8)
    tf.setBuffer(buf)
    s.setFormat(tf)
    l.setLabeling(QgsVectorLayerSimpleLabeling(s))
    l.setLabelsEnabled(True)


def build(sample_dir: str, out_dir: str, epsg: int):
    prj = QgsProject.instance()
    prj.clear()
    prj.setCrs(QgsCoordinateReferenceSystem(f"EPSG:{epsg}"))
    prj.setTitle("__TITLE__")
    prj.setFilePathStorage(Qgis.FilePathType.Relative)
    gpkg = os.path.join(sample_dir, "lgip_lapangan.gpkg")

    def V(name, title):
        l = QgsVectorLayer(f"{gpkg}|layername={name}", title, "ogr")
        assert l.isValid(), name
        return l

    kamus, alat, meta = V("kamus_kode", "Kamus kode"), V("alat", "Alat laik pakai"), V("lgip_paket", "Info paket")
    for t in (kamus, alat, meta):
        t.setReadOnly(True)
    vr = lambda lay: {"Layer": lay.id(), "LayerName": lay.name(), "LayerSource": lay.source(), "LayerProviderName": "ogr",
                      "Key": "kode", "Value": "label", "AllowNull": True, "OrderByValue": True, "AllowMulti": False,
                      "UseCompleter": True, "FilterExpression": ""}
    metode = {"map": [{"GNSS RTK": "GNSS RTK"}, {"GNSS Statik": "GNSS Statik"}, {"Total Station": "Total Station"},
                      {"Waterpass": "Waterpass"}, {"Drone": "Drone"}, {"Lainnya": "Lainnya"}]}
    dt = {"field_format": "yyyy-MM-ddTHH:mm:ss", "display_format": "dd-MM-yyyy HH:mm", "calendar_popup": True, "allow_null": True}
    foto = {"DocumentViewer": 1, "DocumentViewerHeight": 0, "DocumentViewerWidth": 0, "FileWidget": True, "FileWidgetButton": True,
            "RelativeStorage": 1, "StorageMode": 0}

    # --- titik_survey
    tp = V("titik_survey", "Titik survey")
    widget(tp, "fid", "Hidden")
    widget(tp, "uuid", "Hidden")
    default(tp, "uuid", "uuid()")
    default(tp, "no_titik", "to_string(coalesce(maximum(to_int(\"no_titik\")), 0) + 1)")
    widget(tp, "kode", "ValueRelation", vr(kamus))
    notnull(tp, "kode")
    widget(tp, "alat", "ValueRelation", vr(alat))
    widget(tp, "metode", "ValueMap", metode)
    default(tp, "metode", "'GNSS RTK'")
    default(tp, "akurasi_h", "round(@position_horizontal_accuracy, 3)")
    default(tp, "akurasi_v", "round(@position_vertical_accuracy, 3)")
    widget(tp, "waktu", "DateTime", dt)
    default(tp, "waktu", "now()")
    widget(tp, "foto", "ExternalResource", foto)
    widget(tp, "catatan", "TextEdit", {"IsMultiline": True})
    reuse(tp, ["kode", "alat", "metode", "tinggi_antena", "surveyor"])
    alias(tp, {"no_titik": "No. titik", "kode": "Kode", "deskripsi": "Deskripsi", "alat": "Instrumen", "metode": "Metode",
               "akurasi_h": "Akurasi H (m)", "akurasi_v": "Akurasi V (m)", "tinggi_antena": "Tinggi antena / prisma (m)",
               "surveyor": "Surveyor", "waktu": "Waktu", "foto": "Foto", "catatan": "Catatan"})
    tp.setRenderer(QgsSingleSymbolRenderer(QgsMarkerSymbol.createSimple(
        {"name": "circle", "color": "#3B82C4", "outline_color": "#0B1626", "outline_width": "0.3", "size": "2.6"})))
    label(tp, "no_titik")

    # --- garis_survey
    gl = V("garis_survey", "Garis survey")
    widget(gl, "fid", "Hidden")
    widget(gl, "uuid", "Hidden")
    default(gl, "uuid", "uuid()")
    widget(gl, "kode", "ValueRelation", vr(kamus))
    notnull(gl, "kode")
    widget(gl, "alat", "ValueRelation", vr(alat))
    widget(gl, "waktu", "DateTime", dt)
    default(gl, "waktu", "now()")
    reuse(gl, ["kode", "alat", "surveyor"])
    alias(gl, {"kode": "Kode", "deskripsi": "Deskripsi", "alat": "Instrumen", "surveyor": "Surveyor", "waktu": "Waktu", "catatan": "Catatan"})
    gl.setRenderer(QgsSingleSymbolRenderer(QgsLineSymbol.createSimple({"line_color": "#E06C2E", "line_width": "0.7"})))

    # --- area_survey
    ar = V("area_survey", "Area survey")
    widget(ar, "fid", "Hidden")
    widget(ar, "uuid", "Hidden")
    default(ar, "uuid", "uuid()")
    widget(ar, "kode", "ValueRelation", vr(kamus))
    widget(ar, "waktu", "DateTime", dt)
    default(ar, "waktu", "now()")
    widget(ar, "foto", "ExternalResource", foto)
    reuse(ar, ["kode", "surveyor"])
    ar.setRenderer(QgsSingleSymbolRenderer(QgsFillSymbol.createSimple(
        {"color": "224,108,46,40", "outline_color": "#E06C2E", "outline_width": "0.6"})))

    # --- referensi hanya-baca
    tk = V("titik_kontrol", "Titik kontrol BM/CP")
    tk.setReadOnly(True)
    tk.setRenderer(QgsSingleSymbolRenderer(QgsMarkerSymbol.createSimple(
        {"name": "triangle", "color": "#F2B632", "outline_color": "#0B1626", "outline_width": "0.4", "size": "4.2"})))
    label(tk, "no_titik", "#0B1626", 9)
    bp = V("batas_proyek", "Batas proyek")
    bp.setReadOnly(True)
    bp.setRenderer(QgsSingleSymbolRenderer(QgsFillSymbol.createSimple(
        {"color": "0,0,0,0", "outline_color": "#F2B632", "outline_width": "0.9", "outline_style": "dash"})))
    ap = V("area_penugasan", "Area penugasan")
    ap.setReadOnly(True)
    ap.setRenderer(QgsSingleSymbolRenderer(QgsFillSymbol.createSimple(
        {"color": "59,130,196,25", "outline_color": "#3B82C4", "outline_width": "0.8"})))

    esri = QgsRasterLayer("type=xyz&url=https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}"
                          "&zmax=19&zmin=0", "Citra Esri (online)", "wms")
    osm = QgsRasterLayer("type=xyz&url=https://tile.openstreetmap.org/{z}/{x}/{y}.png&zmax=19&zmin=0", "OpenStreetMap (online)", "wms")
    root = prj.layerTreeRoot()
    for l in (tp, gl, ar, tk, ap, bp, kamus, alat, meta, esri, osm):
        prj.addMapLayer(l, False)
        root.addLayer(l)
    root.findLayer(osm.id()).setItemVisibilityChecked(False)
    # titik_survey hanya bisa ditambah di dalam / sekitar area kerja → tidak dibatasi (QField menangani GNSS)
    prj.viewSettings().setDefaultViewExtent(QgsReferencedRectangle(QgsRectangle(*SENT), QgsCoordinateReferenceSystem(f"EPSG:{epsg}")))
    path = os.path.join(sample_dir, f"qfield_{epsg}.qgs")
    assert prj.write(path), prj.error()
    x = open(path, encoding="utf-8").read()
    def fix(m):
        el = m.group(0)
        for a in ("xmin", "ymin", "xmax", "ymax"):
            el = re.sub(rf'{a}="[^"]*"', f'{a}="__{a.upper()}__"', el)
        return el
    x = re.sub(r"<DefaultViewExtent [^>]*>", fix, x)
    assert all(t in x for t in ("__XMIN__", "__YMIN__", "__XMAX__", "__YMAX__"))
    # jalur sumber relatif terhadap folder proyek
    x = x.replace(gpkg, "./lgip_lapangan.gpkg").replace(os.path.abspath(gpkg), "./lgip_lapangan.gpkg")
    os.makedirs(out_dir, exist_ok=True)
    open(os.path.join(out_dir, f"qfield_{epsg}.qgs"), "w", encoding="utf-8").write(x)
    print(f"EPSG:{epsg} → qfield_{epsg}.qgs ({len(x)} byte; placeholder extent {sum(x.count(t) for t in ('__XMIN__','__YMAX__'))})")


if __name__ == "__main__":
    QgsApplication.setPrefixPath("/usr", True)
    app = QgsApplication([], False)
    app.initQgis()
    sample, out = sys.argv[1], sys.argv[2]
    for e in [int(a) for a in sys.argv[3:]]:
        build(os.path.join(sample, str(e)), out, e)
    app.exitQgis()
