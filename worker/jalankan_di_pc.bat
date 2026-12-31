@echo off
rem =====================================================================
rem LINTANG - mesin olah di PC atau laptop kantor (Windows), pengganti GitHub Actions.
rem Syarat: Python 3.10 sampai 3.13 (python.org), sambungan internet ke Supabase.
rem 1. Salin lgip.env.contoh menjadi lgip.env di folder ini, isi tiga nilainya.
rem    lgip.env berisi kunci rahasia: jangan diunggah, jangan dibagikan.
rem 2. Klik dua kali berkas ini. Jendela dibiarkan terbuka selama jam kerja.
rem 3. Di GitHub: Settings - Secrets and variables - Actions - Variables,
rem    buat LGIP_WORKER_GITHUB = mati, supaya worker GitHub berhenti.
rem =====================================================================
cd /d "%~dp0"
if not exist lgip.env (echo Berkas lgip.env belum ada. Salin dari lgip.env.contoh lalu isi. & pause & exit /b 1)
for /f "usebackq eol=# tokens=1,* delims==" %%a in ("lgip.env") do set "%%a=%%b"
if not exist .venv (python -m venv .venv || (echo Python belum terpasang. & pause & exit /b 1))
call .venv\Scripts\activate.bat
python -m pip install -q --upgrade pip
python -m pip install -q -r requirements.txt || (echo Pustaka gagal dipasang. & pause & exit /b 1)
set LGIP_STORAGE=supabase
if "%LGIP_WORKER_NAME%"=="" set LGIP_WORKER_NAME=pc-kantor-%COMPUTERNAME%
echo Mesin olah LINTANG berjalan. Tutup jendela ini untuk berhenti.
python -m lgip_worker --loop
pause
