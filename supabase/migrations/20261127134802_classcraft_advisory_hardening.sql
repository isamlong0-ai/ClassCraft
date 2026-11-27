-- 20261127134802 - classcraft advisory hardening
create or replace function public.cc_set_updated_at()
returns trigger language plpgsql set search_path = public
as \$\$ begin new.updated_at = now(); return new; end \$\$;

create or replace function public.keepalive()
returns integer language sql stable security invoker set search_path = public
as \$\$ select 1 \$\$;
revoke all on function public.keepalive() from public;
grant execute on function public.keepalive() to anon;
grant execute on function public.keepalive() to authenticated;

drop policy if exists read_bank_soal on public.bank_soal;
drop policy if exists write_bank_soal on public.bank_soal;
create policy write_bank_soal on public.bank_soal for all to authenticated
  using (guru_id = (select auth.uid()) or (select public.is_admin()))
  with check (guru_id = (select auth.uid()) or (select public.is_admin()));

drop policy if exists read_jurnal_mengajar on public.jurnal_mengajar;
drop policy if exists write_jurnal_mengajar on public.jurnal_mengajar;
create policy write_jurnal_mengajar on public.jurnal_mengajar for all to authenticated
  using (guru_id = (select auth.uid()) or (select public.is_admin()))
  with check (guru_id = (select auth.uid()) or (select public.is_admin()));

drop policy if exists read_modul on public.modul_ajar;
drop policy if exists write_modul on public.modul_ajar;
create policy write_modul on public.modul_ajar for all to authenticated
  using (guru_id = (select auth.uid()) or (select public.is_admin()))
  with check (guru_id = (select auth.uid()) or (select public.is_admin()));

drop policy if exists read_paket_soal on public.paket_soal;
drop policy if exists write_paket_soal on public.paket_soal;
create policy write_paket_soal on public.paket_soal for all to authenticated
  using (guru_id = (select auth.uid()) or (select public.is_admin()))
  with check (guru_id = (select auth.uid()) or (select public.is_admin()));

drop policy if exists read_presensi on public.presensi;
drop policy if exists write_presensi on public.presensi;
create policy write_presensi on public.presensi for all to authenticated
  using (guru_id = (select auth.uid()) or (select public.is_admin()))
  with check (guru_id = (select auth.uid()) or (select public.is_admin()));

drop policy if exists read_paket_soal_butir on public.paket_soal_butir;
drop policy if exists write_paket_soal_butir on public.paket_soal_butir;
create policy write_paket_soal_butir on public.paket_soal_butir for all to authenticated
  using (exists (select 1 from public.paket_soal p where p.id = paket_soal_butir.paket_id and (p.guru_id = (select auth.uid()) or (select public.is_admin()))))
  with check (exists (select 1 from public.paket_soal p where p.id = paket_soal_butir.paket_id and (p.guru_id = (select auth.uid()) or (select public.is_admin()))));

create index if not exists idx_anggota_rombel_rombel_ta on public.anggota_rombel(rombel_id, tahun_ajaran);
drop index if exists public.idx_jurnal_ta_sem;
