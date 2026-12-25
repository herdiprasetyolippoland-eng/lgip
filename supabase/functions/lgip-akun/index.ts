// LGIP — kelola akun dari Portal: buat akun & reset password (v0.4.4)
// Hanya admin / Section Head aktif. Kunci service_role disediakan Supabase di server, tidak pernah ke browser.
// Password awal dibuat acak, dikembalikan SEKALI, tidak dicatat; pemilik akun wajib menggantinya saat masuk.
import { createClient } from "npm:@supabase/supabase-js@2";

// alamat Portal yang boleh memanggil. Di server lain cukup isi secret LGIP_ORIGINS, dipisah koma
const ORIGINS = (Deno.env.get("LGIP_ORIGINS") ?? "https://herdiprasetyolippoland-eng.github.io").split(",").map((x) => x.trim()).filter(Boolean);
const ROLES = ["surveyor", "asisten_surveyor", "data_processor", "team_leader", "head_geodetic", "executive", "admin"];
const REGIONAL = ["surveyor", "asisten_surveyor", "data_processor"];
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
class Fail extends Error { constructor(public status: number, m: string) { super(m); } }

function password(): string {
  const L = "abcdefghjkmnpqrstuvwxyz", U = "ABCDEFGHJKLMNPQRSTUVWXYZ", D = "23456789", all = L + U + D;
  const pick = (s: string) => { const max = 256 - (256 % s.length); let b; do b = crypto.getRandomValues(new Uint8Array(1))[0]; while (b >= max); return s[b % s.length]; };
  let p; do p = Array.from({ length: 14 }, () => pick(all)).join(""); while (!/[a-z]/.test(p) || !/[A-Z]/.test(p) || !/[2-9]/.test(p));
  return p;
}

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("origin") ?? "";
  const h = {
    "Access-Control-Allow-Origin": ORIGINS.includes(origin) ? origin : ORIGINS[0], "Vary": "Origin",
    "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
    "Access-Control-Allow-Methods": "POST, OPTIONS", "Content-Type": "application/json", "Cache-Control": "no-store",
  };
  const out = (status: number, b: unknown) => new Response(JSON.stringify(b), { status, headers: h });
  if (req.method === "OPTIONS") return new Response("ok", { headers: h });
  try {
    if (req.method !== "POST") throw new Fail(405, "Metode tidak didukung.");
    const auth = req.headers.get("authorization") ?? "", token = auth.replace(/^Bearer\s+/i, "");
    if (!token) throw new Fail(401, "Belum masuk.");
    const url = Deno.env.get("SUPABASE_URL")!, opt = { auth: { persistSession: false, autoRefreshToken: false } };
    const me = createClient(url, Deno.env.get("SUPABASE_ANON_KEY")!, { ...opt, global: { headers: { Authorization: auth } } });
    const { data: u, error: ue } = await me.auth.getUser(token);
    if (ue || !u?.user) throw new Fail(401, "Sesi tidak berlaku. Masuk ulang.");
    const { data: p } = await me.from("profiles").select("id,role,active").eq("id", u.user.id).maybeSingle();
    if (!p?.active || !["admin", "team_leader"].includes(p.role)) throw new Fail(403, "Kelola akun: wewenang admin / Section Head.");

    const b = await req.json().catch(() => { throw new Fail(400, "Isi permintaan tidak valid."); });
    const svc = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, opt);
    const audit = (action: string, id: string, d: Record<string, unknown>) =>
      svc.from("audit_log").insert({ actor: p.id, table_name: "akun", row_id: id, action, new_data: d });

    if (b.action === "create") {
      const email = String(b.email ?? "").trim().toLowerCase(), name = String(b.full_name ?? "").trim();
      const region = b.region_id == null || b.region_id === "" ? null : Number(b.region_id);
      if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || email.length > 200) throw new Fail(400, "Email tidak valid.");
      if (!name || name.length > 120) throw new Fail(400, "Nama lengkap wajib diisi.");
      if (!ROLES.includes(b.role)) throw new Fail(400, "Peran tidak dikenal.");
      if (b.role === "admin" && p.role !== "admin") throw new Fail(403, "Hanya admin yang dapat memberi peran admin.");
      if (REGIONAL.includes(b.role) && !region) throw new Fail(400, "Tim regional wajib untuk peran ini.");
      if (region !== null && !Number.isInteger(region)) throw new Fail(400, "Tim regional tidak valid.");
      if (b.personnel_id && !UUID.test(b.personnel_id)) throw new Fail(400, "Data personel tidak valid.");
      const pw = password();
      const { data: c, error } = await svc.auth.admin.createUser({
        email, password: pw, email_confirm: true, user_metadata: { full_name: name, must_change_password: true },
      });
      if (error || !c?.user) throw new Fail(400, /already|exists|registered/i.test(error?.message ?? "") ? "Email ini sudah punya akun. Pakai Reset password bila lupa." : "Akun gagal dibuat: " + error?.message);
      const id = c.user.id, warn: string[] = [];
      await audit("CREATE_USER", id, { email, role: b.role, region_id: region });
      // peran & personel ditetapkan sebagai pemanggil, sehingga aturan database (guard, audit) tetap berlaku
      const r1 = await me.rpc("set_user_access", { p_user: id, p_role: b.role, p_region: region, p_active: true });
      if (r1.error) warn.push("Peran belum tersimpan (" + r1.error.message + ") — tetapkan lewat tombol Atur.");
      if (b.personnel_id) {
        const r2 = await me.from("personnel").update({ profile_id: id, email }).eq("id", b.personnel_id).is("profile_id", null).select("id");
        if (r2.error || !r2.data?.length) warn.push("Data personel belum terhubung — hubungkan lewat Tim & Instrumen › Ubah.");
      }
      return out(200, { id, email, password: pw, warnings: warn });
    }

    if (b.action === "reset") {
      if (!UUID.test(b.user_id ?? "")) throw new Fail(400, "Akun tidak valid.");
      if (b.user_id === p.id) throw new Fail(400, "Untuk akun sendiri gunakan tombol Ganti password.");
      const { data: t } = await svc.from("profiles").select("id,email,role").eq("id", b.user_id).maybeSingle();
      if (!t) throw new Fail(404, "Akun tidak ditemukan.");
      if (t.role === "admin" && p.role !== "admin") throw new Fail(403, "Password admin hanya dapat direset oleh admin.");
      const pw = password();
      const { data: r, error } = await svc.auth.admin.updateUserById(t.id, { password: pw, user_metadata: { must_change_password: true } });
      if (error || !r?.user) throw new Fail(400, "Reset gagal: " + error?.message);
      await audit("RESET_PASSWORD", t.id, { email: r.user.email });
      return out(200, { id: t.id, email: r.user.email, password: pw, warnings: [] });
    }
    throw new Fail(400, "Aksi tidak dikenal.");
  } catch (e) {
    if (e instanceof Fail) return out(e.status, { error: e.message });
    console.error("lgip-akun", (e as Error)?.name);
    return out(500, { error: "Kesalahan server. Coba lagi." });
  }
});
