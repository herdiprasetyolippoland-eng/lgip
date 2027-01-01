// LINTANG Portal v3.30.1 — Head dan Executive melihat tanpa mengunduh. Penjaganya di server; di sini hanya pesannya.
{ const lihat = () => ['head_geodetic', 'executive'].includes(S.me?.role), f = window.dl; window.dl = async (b, p) => lihat() && b !== 'field-photos' ? toast('Unduhan hanya untuk Data Processing dan Section Head.', true) : f(b, p); }
