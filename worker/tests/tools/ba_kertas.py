"""Bantuan uji: BA hasil di kertas dari disusun sampai berlaku, memakai akun yang sedang aktif (Section Head)."""
import json, uuid


def kunci(one, kode):
    p = one("select ba_rinci(%s)", (kode,))["pihak_rinci"]
    one("select ba_kunci(%s,%s,'Catatan uji')", (kode, json.dumps([{"urut": x["urut"], "nama": x["nama"] or "Wakil " + x["peran"], "jabatan": x["jabatan"] or x["peran"]} for x in p])))


def berkas(one, kode, nama="pindaian.pdf"):
    b = one("select ba_rinci(%s)", (kode,)); i = str(uuid.uuid4())
    one("insert into survey_files(id,project_id,assignment_id,file_name,format,bucket,storage_path,stage,survey_date,metadata) values (%s,%s,%s,%s,'PDF','processed',%s,'processed',current_date,%s)", (i, b["project_id"], b["assignment_id"], nama, f"{b['project_id']}/hasil/ba/{i}.pdf", json.dumps({"kategori": "berita_acara", "ba": kode})))
    return i


def pindaian(one, kode, **k):
    return one("select ba_pindaian(%s)", (json.dumps({"kode": kode, "file_id": k.pop("file_id", None) or berkas(one, kode), "terbaca": kode, "cara": "qr", "tgl": str(one("select wib_today()")), "lengkap": True, **k}),))


def berlaku(one, kode):
    kunci(one, kode); pindaian(one, kode); one("select ba_sahkan(%s,true)", (kode,)); return one("select ba_rinci(%s)", (kode,))["nomor"]
