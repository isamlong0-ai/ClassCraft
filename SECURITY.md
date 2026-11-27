# Catatan Keamanan ClassCraft SMP

## Leaked Password Protection (wajib diaktifkan manual)

Security Advisor Supabase masih melaporkan 1 temuan: **Leaked Password Protection Disabled**. Pengaturan ini milik Supabase Auth (GoTrue), bukan tabel database, sehingga **tidak bisa diubah lewat SQL/MCP** tanpa Management API token.

### Cara mengaktifkan (5 menit)
1. Buka Supabase Dashboard: https://supabase.com/dashboard/project/dfmzgyxrdifzlogjxuwi/auth/providers
2. Pilih provider **Email**.
3. Aktifkan toggle **Leaked Password Protection** (menggunakan HaveIBeenPwned.org).
4. Simpan, lalu cek ulang di **Security Advisor** — temuan akan hilang.

Alternatif: Dashboard → **Authentication → Settings → Password Protection**, tergantung versi UI.

## Fungsi admin di schema privat

Sejak 27 Nov 2026, 5 fungsi `SECURITY DEFINER` (`is_admin`, `admin_create_guru`, `admin_delete_guru`, `admin_naik_kelas`, `admin_reset_guru_password`) dipindahkan ke schema `admin_ops` yang tidak terekspos via REST. Schema `public` hanya berisi wrapper `SECURITY INVOKER` dengan nama/argumen sama, sehingga RPC dari aplikasi tetap berfungsi. Lihat `supabase/schema.sql` dan migrasi `20261127135424`.

## Proxy/API key
- Aplikasi memakai **publishable key** (`sb_publishable_...`) — aman di browser.
- Edge Function memakai `SUPABASE_SERVICE_ROLE_KEY` dari environment Supabase — jangan pernah ditaruh di repo/browser.
- Secret cron backup tersimpan di tabel `app_secrets` (`cron_backup`), hanya admin yang bisa membaca.
