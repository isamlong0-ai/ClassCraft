-- 20261127134844 - classcraft master policies split
drop policy if exists admin_anggota_rombel on public.anggota_rombel;
create policy admin_anggota_rombel_insert on public.anggota_rombel for insert to authenticated with check ((select public.is_admin()));
create policy admin_anggota_rombel_update on public.anggota_rombel for update to authenticated using ((select public.is_admin())) with check ((select public.is_admin()));
create policy admin_anggota_rombel_delete on public.anggota_rombel for delete to authenticated using ((select public.is_admin()));

drop policy if exists admin_guru on public.guru;
create policy admin_guru_insert on public.guru for insert to authenticated with check ((select public.is_admin()));
create policy admin_guru_update on public.guru for update to authenticated using ((select public.is_admin())) with check ((select public.is_admin()));
create policy admin_guru_delete on public.guru for delete to authenticated using ((select public.is_admin()));

drop policy if exists admin_rombel on public.rombel;
create policy admin_rombel_insert on public.rombel for insert to authenticated with check ((select public.is_admin()));
create policy admin_rombel_update on public.rombel for update to authenticated using ((select public.is_admin())) with check ((select public.is_admin()));
create policy admin_rombel_delete on public.rombel for delete to authenticated using ((select public.is_admin()));

drop policy if exists admin_sekolah on public.sekolah;
create policy admin_sekolah_insert on public.sekolah for insert to authenticated with check ((select public.is_admin()));
create policy admin_sekolah_update on public.sekolah for update to authenticated using ((select public.is_admin())) with check ((select public.is_admin()));
create policy admin_sekolah_delete on public.sekolah for delete to authenticated using ((select public.is_admin()));

drop policy if exists admin_siswa on public.siswa;
create policy admin_siswa_insert on public.siswa for insert to authenticated with check ((select public.is_admin()));
create policy admin_siswa_update on public.siswa for update to authenticated using ((select public.is_admin())) with check ((select public.is_admin()));
create policy admin_siswa_delete on public.siswa for delete to authenticated using ((select public.is_admin()));
