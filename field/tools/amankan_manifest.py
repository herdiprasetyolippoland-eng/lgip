"""Pengaturan keamanan AndroidManifest yang dibuat Capacitor.
Data aplikasi (sesi masuk, antrean kirim) tidak ikut cadangan awan, pindah perangkat, atau adb; lalu lintas tanpa enkripsi ditolak."""
import pathlib, re, sys
A = pathlib.Path("android/app/src/main"); M = A / "AndroidManifest.xml"; s = M.read_text()
IZIN = """<uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />
    <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />
    <uses-permission android:name="android.permission.CAMERA" />
    <uses-feature android:name="android.hardware.camera" android:required="false" />
    <uses-feature android:name="android.hardware.location.gps" android:required="false" />"""
s, a = re.subn(r'<uses-permission android:name="android.permission.INTERNET" />', IZIN, s, count=1)
s, b = re.subn(r'android:allowBackup="true"', 'android:allowBackup="false"\n        android:fullBackupContent="false"\n        android:dataExtractionRules="@xml/data_extraction_rules"\n        android:usesCleartextTraffic="false"', s, count=1)
if a != 1 or b != 1: sys.exit("Manifest Capacitor berubah bentuk. Periksa tools/amankan_manifest.py.")
M.write_text(s)
D = ["root", "file", "database", "sharedpref", "external"]
isi = "".join(f'\n    <exclude domain="{d}" />' for d in D)
(A / "res/xml/data_extraction_rules.xml").write_text(f'<?xml version="1.0" encoding="utf-8"?>\n<data-extraction-rules>\n  <cloud-backup>{isi}\n  </cloud-backup>\n  <device-transfer>{isi}\n  </device-transfer>\n</data-extraction-rules>\n')
print("Manifest diamankan.")
