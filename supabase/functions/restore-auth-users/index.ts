import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
};

function tempPassword(len = 12): string {
  const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789!@#';
  let out = '';
  const bytes = crypto.getRandomValues(new Uint8Array(len));
  for (let i = 0; i < len; i++) out += chars[bytes[i] % chars.length];
  return out;
}

function json(body, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json', ...corsHeaders }
  });
}

Deno.serve(async (req: Request) => {
  try {
    if (req.method === 'OPTIONS') {
      return new Response('ok', { headers: corsHeaders });
    }
    if (req.method !== 'POST') {
      return json({ error: 'Method not allowed' }, 405);
    }
    const authHeader = req.headers.get('Authorization');
    if (!authHeader) {
      return json({ error: 'Unauthorized' }, 401);
    }
    const SUPABASE_URL = Deno.env.get('SUPABASE_URL')!;
    const SERVICE_ROLE_KEY = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
    const token = authHeader.replace('Bearer ', '');

    const asUser = createClient(SUPABASE_URL, SERVICE_ROLE_KEY, { global: { headers: { Authorization: 'Bearer ' + token } } });
    const { data: { user }, error: userErr } = await asUser.auth.getUser();
    if (userErr || !user) {
      return json({ error: 'User tidak valid' }, 401);
    }
    const asAdmin = createClient(SUPABASE_URL, SERVICE_ROLE_KEY);
    const { data: prof, error: profErr } = await asAdmin.from('guru').select('role,aktif').eq('id', user.id).single();
    if (profErr || !prof || prof.role !== 'admin' || prof.aktif !== true) {
      return json({ error: 'Hanya admin yang boleh memanggil fungsi ini' }, 403);
    }

    const body = await req.json().catch(() => null);
    const users = body && Array.isArray(body.users) ? body.users : [];
    const results = [];

    for (const u of users) {
      if (!u || !u.id || !u.username) {
        results.push({ username: (u && u.username) || '?', status: 'skipped', reason: 'missing id/username' });
        continue;
      }
      const email = String(u.email || (String(u.username).toLowerCase() + '@classcraft.local'));
      const password = tempPassword(12);

      const { data: created, error: createErr } = await asAdmin.auth.admin.createUser({
        id: u.id,
        email,
        password,
        email_confirm: true,
        user_metadata: { username: u.username, nama: u.nama || u.username, mapel: u.mapel || '' }
      });

      if (!createErr && created && created.user) {
        results.push({ username: u.username, status: 'created', user_id: created.user.id, password });
        continue;
      }

      const msg = String(createErr && (createErr.message || createErr));
      let targetId = '';
      let page = 1;
      while (!targetId && page <= 20) {
        const { data: listData, error: listErr } = await asAdmin.auth.admin.listUsers({ page, perPage: 100 });
        if (listErr || !listData || !Array.isArray(listData.users)) break;
        const found = listData.users.find(x => (x.email || '').toLowerCase() === email.toLowerCase());
        if (found) targetId = found.id;
        if (listData.users.length < 100) break;
        page++;
      }
      if (targetId) {
        results.push({ username: u.username, status: 'exists', user_id: targetId });
      } else {
        results.push({ username: u.username, status: 'failed', reason: msg });
      }
    }

    return json({ ok: true, results });
  } catch (e) {
    return json({ error: String(e && e.message ? e.message : e) }, 500);
  }
});
