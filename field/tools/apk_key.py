"""Kunci tanda tangan APK LGIP Field: dibuat sekali, disimpan di lgip_private.settings (tidak terbuka lewat API).
Dijalankan GitHub Actions; tidak pernah menulis kunci / password ke log."""
import base64, os, secrets, subprocess, tempfile
import psycopg

path = os.path.join(os.environ.get("RUNNER_TEMP", tempfile.gettempdir()), "lgip.p12")
with psycopg.connect(os.environ["LGIP_DB_URL"], prepare_threshold=None) as c:
    c.execute("select pg_advisory_xact_lock(724302)")
    d = dict(c.execute("select key, value from lgip_private.settings where key in ('apk_keystore','apk_keystore_pass')").fetchall())
    if len(d) == 1:
        raise SystemExit("Data kunci APK di database tidak lengkap — jangan dibuat ulang tanpa memeriksa cadangan.")
    if not d:
        pw = secrets.token_hex(24)
        if os.path.exists(path):
            os.remove(path)
        subprocess.run(["keytool", "-genkeypair", "-keystore", path, "-storetype", "PKCS12", "-alias", "lgip", "-keyalg", "RSA", "-keysize", "3072",
                        "-validity", "10950", "-dname", "CN=LGIP Field, O=PT Lippoland, C=ID", "-storepass:env", "KSPW", "-keypass:env", "KSPW"],
                       check=True, env=os.environ | {"KSPW": pw}, capture_output=True)
        d = {"apk_keystore": base64.b64encode(open(path, "rb").read()).decode(), "apk_keystore_pass": pw}
        for k, v in d.items():
            c.execute("insert into lgip_private.settings(key, value) values (%s, %s)", (k, v))
        print("Kunci baru dibuat dan disimpan.")
    else:
        with open(path, "wb") as f:
            f.write(base64.b64decode(d["apk_keystore"]))
        print("Memakai kunci yang sudah ada.")
os.chmod(path, 0o600)
print(f"::add-mask::{d['apk_keystore_pass']}")
if os.environ.get("GITHUB_ENV"):
    with open(os.environ["GITHUB_ENV"], "a") as f:
        f.write(f"APK_KS={path}\nAPK_PW={d['apk_keystore_pass']}\n")
