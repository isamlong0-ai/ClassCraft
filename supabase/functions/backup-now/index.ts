import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
};

function json(body, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json', 'Cache-Control': 'no-store', ...corsHeaders }
  });
}

function bytesToBase64(bytes) {
  let binary = '';
  for (let i = 0; i < bytes.length; i += 0x8000) {
    binary += String.fromCharCode.apply(null, bytes.subarray(i, i + 0x8000));
  }
  return btoa(binary);
}

Deno.serve(async (req: Request) => {
  try {
    if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
    if (req.method !== 'POST') return json({ error: 'Method not allowed' }, 405);

    const SUPABASE_URL = Deno.env.get('SUPABASE_URL')!;
    const SERVICE_ROLE_KEY = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
    const admin = createClient(SUPABASE_URL, SERVICE_ROLE_KEY);

    // Validasi secret cron
    const body = await req.json().catch(() => null);
    const provided = body && typeof body.secret === 'string' ? body.secret : '';
    const { data: secretRow, error: secretErr } = await admin.from('app_secrets').select('value').eq('key', 'cron_backup').maybeSingle();
    if (secretErr || !secretRow || secretRow.value !== provided) {
      return json({ error: 'Forbidden: secret tidak valid' }, 403);
    }

    // Dump semua tabel
    const tables = ['sekolah', 'guru', 'rombel', 'siswa', 'anggota_rombel', 'modul_ajar', 'jurnal_mengajar', 'presensi', 'paket_soal_butir', 'bank_soal', 'paket_soal'];
    const backup = { exportedAt: new Date().toISOString(), app: 'ClassCraft SMP', tables: {} };
    for (const t of tables) {
      const { data, error } = await admin.from(t).select('*');
      if (error) throw new Error(t + ': ' + error.message);
      backup.tables[t] = data ?? [];
    }

    // Auth users (informasi; password tidak disertakan)
    backup.authUsers = (backup.tables.guru ?? []).map(g => ({
      id: g.id, username: g.username, role: g.role, nama: g.nama,
      mapel: g.mapel, pangkat: g.pangkat, gol: g.gol, aktif: g.aktif,
      email: String(g.username || '').toLowerCase() + '@classcraft.local'
    }));

    // Sertakan file storage sekolah-assets (base64)
    backup.files = [];
    const { data: assetList } = await admin.storage.from('sekolah-assets').list('', { limit: 100 });
    for (const f of (assetList ?? [])) {
      if (!f || !f.name) continue;
      const dl = await admin.storage.from('sekolah-assets').download(f.name);
      if (dl.error) { console.error('download', f.name, dl.error); continue; }
      const buf = await dl.data.arrayBuffer();
      backup.files.push({ name: f.name, contentType: dl.data.type || 'application/octet-stream', base64: bytesToBase64(new Uint8Array(buf)) });
    }

    // Upload ke bucket classcraft-backups
    const filename = 'Backup_ClassCraft_' + new Date().toISOString().replace(/[:.]/g, '-') + '.json';
    const bytes = new TextEncoder().encode(JSON.stringify(backup));
    const { error: upErr } = await admin.storage.from('classcraft-backups').upload(filename, bytes, {
      contentType: 'application/json',
      upsert: false
    });
    if (upErr) throw new Error('Upload gagal: ' + upErr.message);

    // Simpan hanya 10 backup terakhir
    const { data: allFiles } = await admin.storage.from('classcraft-backups').list('', {
      limit: 100,
      sortBy: { column: 'created_at', order: 'asc' }
    });
    const backups = (allFiles ?? []).filter(f => f && f.name && f.name.startsWith('Backup_ClassCraft_'));
    const toRemove = backups.slice(0, Math.max(0, backups.length - 10)).map(f => f.name);
    if (toRemove.length) {
      const { error: delErr } = await admin.storage.from('classcraft-backups').remove(toRemove);
      if (delErr) console.error('Prune backup', delErr);
    }

    await admin.from('system_monitor').insert({ status: 'ok', detail: 'auto backup ' + filename });

    return json({ ok: true, file: filename, size: bytes.length });
  } catch (e) {
    return json({ error: String(e && e.message ? e.message : e) }, 500);
  }
});
