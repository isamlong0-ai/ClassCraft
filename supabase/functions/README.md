# Supabase Edge Functions (source aktif)

Source ini adalah salinan **versi yang sedang aktif** di project Supabase (`dfmzgyxrdifzlogjxuwi`), diambil via MCP `get_edge_function` pada audit 27 Nov 2026.

| Function | verify_jwt | Fungsi |
|----------|-----------|--------|
| `keepalive` | `false` (publik) | Menulis baris `system_monitor` (keepalive ping). Dipanggil cron eksternal; mengembalikan `{ok:true}` atau HTTP 500 bila DB gagal. |
| `restore-auth-users` | `true` (admin only) | Membuat/menyambungkan Auth user dari `tables.guru` backup dengan password sementara. |
| `backup-now` | `false` + secret cron | Dump semua tabel + file storage ke bucket privat `classcraft-backups`. |

## Deploy ulang

```bash
supabase functions deploy keepalive --no-verify-jwt
supabase functions deploy restore-auth-users           # verify_jwt default true
supabase functions deploy backup-now --no-verify-jwt
```

Atau via MCP `deploy_edge_function` dengan parameter `verify_jwt` seperti tabel di atas. Fungsi bergantung pada env bawaan Supabase: `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`. Secret cron backup disimpan di tabel `app_secrets` (key `cron_backup`) dan hanya bisa dibaca admin.

## Catatan keamanan

- `backup-now` dan `restore-auth-users` tidak boleh diubah menjadi publik tanpa auth tambahan.
- `keepalive` sengaja publik agar penjadwal eksternal bisa memanggilnya; hanya menulis ke `system_monitor`, tanpa data sensitif.
- Jangan simpan service_role key di file/client. Deploy memakai environment Supabase.
