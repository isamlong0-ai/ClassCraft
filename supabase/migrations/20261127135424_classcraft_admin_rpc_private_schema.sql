-- 20261127135424 - classcraft admin RPC private schema
-- Fungsi admin disimpan di schema privat `admin_ops` (SECURITY DEFINER,
-- tidak terekspos via REST); public berisi wrapper SECURITY INVOKER.
-- -------------------------------------------------------------
create schema if not exists admin_ops;
grant usage on schema admin_ops to authenticated;

-- Fungsi admin (SECURITY DEFINER) di schema privat
CREATE OR REPLACE FUNCTION admin_ops.is_admin()
returns boolean
language sql stable security definer
set search_path = public, auth
as $$
    select exists (
        select 1 from public.guru g
        where g.id = auth.uid() and g.role = 'admin' and g.aktif = true
    );
$$;

-- -------------------------------------------------------------
-- RPC admin: buat guru (sekaligus user Auth)
-- -------------------------------------------------------------
CREATE OR REPLACE FUNCTION admin_ops.admin_create_guru(
    p_username text, p_password text, p_role text default 'guru',
    p_nama text default '', p_mapel text default '', p_pangkat text default '-', p_gol text default '-'
)
returns table (id uuid, username text, role text, nama text, mapel text, pangkat text, gol text)
language plpgsql security definer
set search_path = public, auth, extensions
as $$
declare v_id uuid; v_email text;
begin
    if not admin_ops.is_admin() then raise exception 'Akses ditolak: khusus admin'; end if;
    v_id := gen_random_uuid();
    v_email := lower(p_username) || '@classcraft.local';
    insert into auth.users (
        instance_id, id, aud, role, email, encrypted_password,
        email_confirmed_at, created_at, updated_at,
        raw_app_meta_data, raw_user_meta_data, is_sso_user, is_anonymous,
        confirmation_token, recovery_token, email_change, email_change_token_new
    ) values (
        '00000000-0000-0000-0000-000000000000', v_id, 'authenticated', 'authenticated',
        v_email, crypt(p_password, gen_salt('bf')), now(), now(), now(),
        '{"provider":"email","providers":["email"]}'::jsonb,
        jsonb_build_object('username', p_username, 'nama', p_nama), false, false,
        '', '', '', ''
    );
    insert into auth.identities (
        provider_id, user_id, identity_data, provider,
        last_sign_in_at, created_at, updated_at, id
    ) values (
        v_id::text, v_id,
        jsonb_build_object('sub', v_id::text, 'email', v_email, 'email_verified', true),
        'email', now(), now(), now(), gen_random_uuid()
    );
    return query
    insert into public.guru (id, username, role, nama, mapel, pangkat, gol)
    values (v_id, p_username, coalesce(p_role, 'guru'), p_nama,
            coalesce(p_mapel, ''), coalesce(p_pangkat, '-'), coalesce(p_gol, '-'))
    returning guru.id, guru.username, guru.role, guru.nama, guru.mapel, guru.pangkat, guru.gol;
end $$;

-- -------------------------------------------------------------
-- RPC admin: reset password guru (update auth.users)
-- -------------------------------------------------------------
CREATE OR REPLACE FUNCTION admin_ops.admin_reset_guru_password(p_username text, p_password text)
returns void
language plpgsql security definer
set search_path = public, auth, extensions
as $$
begin
    if not admin_ops.is_admin() then raise exception 'Akses ditolak: khusus admin'; end if;
    update auth.users u
       set encrypted_password = crypt(p_password, gen_salt('bf')), updated_at = now()
      from public.guru g
     where g.id = u.id and g.username = p_username;
end $$;

-- -------------------------------------------------------------
-- RPC admin: kenaikan kelas massal + pengecualian
-- Default: tingkat+1 (mis. 7-A -> 8-A); Kelas 9 -> lulus.
-- Pengecualian per siswa: naik/tinggal/lulus/pindah/berhenti.
-- -------------------------------------------------------------
CREATE OR REPLACE FUNCTION admin_ops.admin_naik_kelas(
    p_dari_ta      text,
    p_ke_ta        text,
    p_pengecualian jsonb default '{}'::jsonb,
    p_aktifkan     boolean default true
)
returns jsonb
language plpgsql security definer
set search_path = public
as $$
declare
    r record;
    v_aksi text;
    v_default text;
    v_num int;
    v_suffix text;
    v_target_nama text;
    v_target_tingkat text;
    v_target_rombel uuid;
    v_today date := current_date;
    -- Semester otomatis: 6 bulan awal tahun (Jan-Jun) Genap, sisanya (Jul-Des) Ganjil.
    v_semester text := case when extract(month from current_date) <= 6 then 'Genap' else 'Ganjil' end;
    v_naik int := 0; v_tinggal int := 0; v_lulus int := 0; v_pindah int := 0; v_berhenti int := 0;
begin
    if not admin_ops.is_admin() then raise exception 'Akses ditolak: khusus admin'; end if;
    if coalesce(p_dari_ta, '') = '' or coalesce(p_ke_ta, '') = '' then
        raise exception 'Tahun ajaran asal dan tujuan wajib diisi';
    end if;
    if p_dari_ta = p_ke_ta then
        raise exception 'Tahun ajaran asal dan tujuan harus berbeda';
    end if;

    for r in
        select a.id as anggota_id, a.siswa_id, rm.nama as nama, rm.tingkat as tingkat
          from public.anggota_rombel a
          join public.rombel rm on rm.id = a.rombel_id
          join public.siswa s on s.id = a.siswa_id
         where a.tahun_ajaran = p_dari_ta
           and s.status = 'aktif'
    loop
        v_default := case when r.tingkat = 'Kelas 9' then 'lulus' else 'naik' end;
        v_aksi := coalesce(nullif(p_pengecualian ->> r.siswa_id::text, ''), v_default);

        -- tutup penempatan tahun ajaran asal
        update public.anggota_rombel set tanggal_keluar = v_today where id = r.anggota_id;

        if v_aksi = 'lulus' then
            update public.siswa set status = 'lulus',   tanggal_keluar = v_today where id = r.siswa_id;
            v_lulus := v_lulus + 1;
        elsif v_aksi = 'pindah' then
            update public.siswa set status = 'pindah',  tanggal_keluar = v_today where id = r.siswa_id;
            v_pindah := v_pindah + 1;
        elsif v_aksi = 'berhenti' then
            update public.siswa set status = 'berhenti', tanggal_keluar = v_today where id = r.siswa_id;
            v_berhenti := v_berhenti + 1;
        else
            if v_aksi = 'tinggal' then
                v_target_nama := r.nama;
                v_target_tingkat := r.tingkat;
                v_tinggal := v_tinggal + 1;
            else
                v_num := nullif(substring(r.nama from '^[0-9]+'), '')::int;
                v_suffix := substring(r.nama from '^[0-9]+(.*)$');
                if v_num is not null then
                    v_target_nama := (v_num + 1)::text || coalesce(v_suffix, '');
                    v_target_tingkat := 'Kelas ' || (v_num + 1)::text;
                else
                    v_target_nama := r.nama;
                    v_target_tingkat := r.tingkat;
                end if;
                v_naik := v_naik + 1;
            end if;

            select id into v_target_rombel
              from public.rombel
             where nama = v_target_nama and tahun_ajaran = p_ke_ta
             limit 1;
            if v_target_rombel is null then
                insert into public.rombel (tingkat, nama, tahun_ajaran)
                values (v_target_tingkat, v_target_nama, p_ke_ta)
                returning id into v_target_rombel;
            end if;

            insert into public.anggota_rombel (siswa_id, rombel_id, tahun_ajaran, tanggal_masuk)
            values (r.siswa_id, v_target_rombel, p_ke_ta, v_today)
            on conflict (siswa_id, tahun_ajaran)
            do update set rombel_id = excluded.rombel_id, tanggal_keluar = null;
        end if;
    end loop;

    if p_aktifkan then
        update public.sekolah
           set tahun_ajaran = p_ke_ta, semester = v_semester, updated_at = now()
         where id is not null;
    end if;

    return jsonb_build_object(
        'naik', v_naik, 'tinggal', v_tinggal, 'lulus', v_lulus,
        'pindah', v_pindah, 'berhenti', v_berhenti, 'semester', v_semester
    );
end $$;

-- -------------------------------------------------------------
-- RPC admin: hapus guru beserta akun Auth-nya
-- Tolak: admin, akun sendiri, atau guru yang punya catatan presensi.
-- -------------------------------------------------------------
CREATE OR REPLACE FUNCTION admin_ops.admin_delete_guru(p_username text)
returns void
language plpgsql security definer
set search_path = public, auth
as $$
declare
    v_id uuid;
    v_role text;
    v_presensi int;
begin
    if not admin_ops.is_admin() then raise exception 'Akses ditolak: khusus admin'; end if;

    select id, role into v_id, v_role from public.guru where username = p_username;
    if v_id is null then raise exception 'Guru dengan NIP % tidak ditemukan', p_username; end if;
    if v_id = auth.uid() then raise exception 'Tidak dapat menghapus akun yang sedang Anda gunakan.'; end if;
    if v_role = 'admin' then raise exception 'Akun admin tidak dapat dihapus.'; end if;

    select count(*) into v_presensi from public.presensi where guru_id = v_id;
    if v_presensi > 0 then
        raise exception 'Guru memiliki % catatan presensi. Tidak dapat dihapus agar data presensi siswa tetap utuh.', v_presensi;
    end if;

    -- hapus user Auth; FK guru_id_auth_fkey (on delete cascade) menghapus profil guru.
    delete from auth.users where id = v_id;
end $$;

-- Batasi hak eksekusi: hanya user yang login
revoke all on function public.admin_create_guru(text, text, text, text, text, text, text) from anon, public;
revoke all on function public.admin_reset_guru_password(text, text) from anon, public;
revoke all on function public.admin_naik_kelas(text, text, jsonb, boolean) from anon, public;
revoke all on function public.admin_delete_guru(text) from anon, public;
grant execute on function public.admin_create_guru(text, text, text, text, text, text, text) to authenticated;
grant execute on function public.admin_reset_guru_password(text, text) to authenticated;
grant execute on function public.admin_naik_kelas(text, text, jsonb, boolean) to authenticated;
grant execute on function public.admin_delete_guru(text) to authenticated;
grant execute on function admin_ops.is_admin() to authenticated;
-- Public wrappers (SECURITY INVOKER) â€” RPC klien tetap sama
create or replace function public.is_admin()
returns boolean language sql stable security invoker set search_path = public, admin_ops
as $$ select admin_ops.is_admin() $$;

create or replace function public.admin_create_guru(
  p_username text, p_password text, p_role text default 'guru',
  p_nama text default '', p_mapel text default '', p_pangkat text default '-', p_gol text default '-'
)
returns table (id uuid, username text, role text, nama text, mapel text, pangkat text, gol text)
language plpgsql security invoker set search_path = public, admin_ops
as $$
begin
  return query select * from admin_ops.admin_create_guru(p_username, p_password, p_role, p_nama, p_mapel, p_pangkat, p_gol);
end $$;

create or replace function public.admin_reset_guru_password(p_username text, p_password text)
returns void language plpgsql security invoker set search_path = public, admin_ops
as $$ begin perform admin_ops.admin_reset_guru_password(p_username, p_password); end $$;

create or replace function public.admin_naik_kelas(
  p_dari_ta text, p_ke_ta text,
  p_pengecualian jsonb default '{}'::jsonb, p_aktifkan boolean default true
)
returns jsonb language plpgsql security invoker set search_path = public, admin_ops
as $$ begin return admin_ops.admin_naik_kelas(p_dari_ta, p_ke_ta, p_pengecualian, p_aktifkan); end $$;

create or replace function public.admin_delete_guru(p_username text)
returns void language plpgsql security invoker set search_path = public, admin_ops
as $$ begin perform admin_ops.admin_delete_guru(p_username); end $$;

revoke all on all functions in schema admin_ops from public;
grant execute on all functions in schema admin_ops to authenticated;

revoke all on function public.is_admin() from public, anon;
revoke all on function public.admin_create_guru(text, text, text, text, text, text, text) from public, anon;
revoke all on function public.admin_reset_guru_password(text, text) from public, anon;
revoke all on function public.admin_naik_kelas(text, text, jsonb, boolean) from public, anon;
revoke all on function public.admin_delete_guru(text) from public, anon;
grant execute on function public.is_admin() to authenticated;
grant execute on function public.admin_create_guru(text, text, text, text, text, text, text) to authenticated;
grant execute on function public.admin_reset_guru_password(text, text) to authenticated;
grant execute on function public.admin_naik_kelas(text, text, jsonb, boolean) to authenticated;
grant execute on function public.admin_delete_guru(text) to authenticated;
