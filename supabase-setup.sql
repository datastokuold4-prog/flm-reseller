-- =====================================================
-- FLM RESALE - SUPABASE SETUP (gabungan & aman dijalankan ulang)
-- Jalankan di Supabase Dashboard > SQL Editor > New query > Run.
-- Jangan jalankan file setup versi lama dan versi baru bergantian.
-- =====================================================

begin;

-- ---------- TABEL UTAMA ----------
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  role text not null default 'seller' check (role in ('seller','admin')),
  nama text not null default '' check (char_length(nama) <= 40),
  wa text not null default '' check (char_length(wa) <= 20),
  aktif boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.kredensial (
  id uuid primary key references public.profiles(id) on delete cascade,
  username text not null unique check (char_length(username) between 3 and 20)
);

create table if not exists public.products (
  id uuid primary key default gen_random_uuid(),
  seller_id uuid not null references public.profiles(id) on delete cascade,
  judul text not null check (char_length(judul) <= 50),
  harga text not null check (char_length(harga) <= 30),
  kategori text not null check (kategori in ('Anonym','Jastip','Jasa RMX','Penjual Asli')),
  gambar_url text,
  audio_url text,
  link text,
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  created_at timestamptz not null default now()
);

-- Kolom tambahan untuk instalasi lama yang tabel products-nya sudah ada.
alter table public.products add column if not exists link text;
alter table public.products add column if not exists gambar_url text;
alter table public.products add column if not exists audio_url text;

create table if not exists public.posts (
  id uuid primary key default gen_random_uuid(),
  teks text not null check (char_length(teks) <= 2000),
  gambar_url text,
  video_url text,
  created_at timestamptz not null default now()
);

create table if not exists public.testimoni (
  id uuid primary key default gen_random_uuid(),
  nama text not null check (char_length(nama) <= 40),
  teks text not null check (char_length(teks) <= 300),
  foto_url text not null,
  created_at timestamptz not null default now()
);

-- ---------- FUNGSI ----------
create or replace function public.is_admin()
returns boolean
language sql
security definer
set search_path = public
stable
as $$
  select exists (
    select 1 from public.profiles
    where id = auth.uid() and role = 'admin' and aktif = true
  );
$$;

create or replace function public.is_active_seller()
returns boolean
language sql
security definer
set search_path = public
stable
as $$
  select exists (
    select 1 from public.profiles
    where id = auth.uid() and aktif = true
  );
$$;

-- Profil dibuat otomatis saat user mendaftar.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_username text;
begin
  insert into public.profiles (id, role, nama, wa, aktif)
  values (
    new.id,
    'seller',
    left(coalesce(new.raw_user_meta_data->>'nama', ''), 40),
    left(coalesce(new.raw_user_meta_data->>'wa', ''), 20),
    false
  )
  on conflict (id) do nothing;

  v_username := left(lower(trim(coalesce(new.raw_user_meta_data->>'username', ''))), 20);

  -- Simpan username hanya jika panjangnya valid dan belum dipakai.
  -- Konflik username tidak boleh menggagalkan pendaftaran akun.
  if char_length(v_username) between 3 and 20 then
    insert into public.kredensial (id, username)
    values (new.id, v_username)
    on conflict do nothing;
  end if;

  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert on auth.users
for each row execute function public.handle_new_user();

-- ---------- RLS ----------
alter table public.profiles enable row level security;
alter table public.kredensial enable row level security;
alter table public.products enable row level security;
alter table public.posts enable row level security;
alter table public.testimoni enable row level security;

-- Profiles: sesuai desain awal, data profil dapat dibaca publik.
-- Catatan: karena ini SELECT publik, nama dan WA juga dapat dibaca publik.
drop policy if exists "profiles_read" on public.profiles;
create policy "profiles_read" on public.profiles
for select using (true);

drop policy if exists "profiles_admin_update" on public.profiles;
create policy "profiles_admin_update" on public.profiles
for update using (public.is_admin())
with check (public.is_admin());

-- Kredensial: hanya pemilik akun dan admin yang boleh membaca.
drop policy if exists "kredensial_read" on public.kredensial;
create policy "kredensial_read" on public.kredensial
for select using (id = auth.uid() or public.is_admin());

-- Products.
drop policy if exists "products_read" on public.products;
create policy "products_read" on public.products
for select using (
  status = 'approved'
  or seller_id = auth.uid()
  or public.is_admin()
);

drop policy if exists "products_insert" on public.products;
create policy "products_insert" on public.products
for insert to authenticated
with check (
  public.is_admin()
  or (
    seller_id = auth.uid()
    and status = 'pending'
    and kategori = 'Penjual Asli'
    and public.is_active_seller()
  )
);

drop policy if exists "products_admin_update" on public.products;
create policy "products_admin_update" on public.products
for update using (public.is_admin())
with check (public.is_admin());

drop policy if exists "products_delete" on public.products;
create policy "products_delete" on public.products
for delete using (seller_id = auth.uid() or public.is_admin());

-- Posts komunitas: publik baca, admin yang mengelola.
drop policy if exists "posts_read" on public.posts;
create policy "posts_read" on public.posts
for select using (true);

drop policy if exists "posts_admin_insert" on public.posts;
create policy "posts_admin_insert" on public.posts
for insert to authenticated with check (public.is_admin());

drop policy if exists "posts_admin_update" on public.posts;
create policy "posts_admin_update" on public.posts
for update using (public.is_admin()) with check (public.is_admin());

drop policy if exists "posts_admin_delete" on public.posts;
create policy "posts_admin_delete" on public.posts
for delete using (public.is_admin());

-- Testimoni: publik baca, admin yang mengelola.
drop policy if exists "testimoni_read" on public.testimoni;
create policy "testimoni_read" on public.testimoni
for select using (true);

drop policy if exists "testimoni_admin_insert" on public.testimoni;
create policy "testimoni_admin_insert" on public.testimoni
for insert to authenticated with check (public.is_admin());

drop policy if exists "testimoni_admin_update" on public.testimoni;
create policy "testimoni_admin_update" on public.testimoni
for update using (public.is_admin()) with check (public.is_admin());

drop policy if exists "testimoni_admin_delete" on public.testimoni;
create policy "testimoni_admin_delete" on public.testimoni
for delete using (public.is_admin());

-- ---------- STORAGE ----------
insert into storage.buckets (id, name, public, file_size_limit)
values ('media', 'media', true, 52428800)
on conflict (id) do update
set public = true, file_size_limit = 52428800;

drop policy if exists "media_read" on storage.objects;
create policy "media_read" on storage.objects
for select using (bucket_id = 'media');

drop policy if exists "media_insert" on storage.objects;
create policy "media_insert" on storage.objects
for insert to authenticated
with check (
  bucket_id = 'media'
  and (storage.foldername(name))[1] = auth.uid()::text
  and public.is_active_seller()
);

drop policy if exists "media_delete" on storage.objects;
create policy "media_delete" on storage.objects
for delete to authenticated
using (
  bucket_id = 'media'
  and (
    (storage.foldername(name))[1] = auth.uid()::text
    or public.is_admin()
  )
);

commit;

-- =====================================================
-- LANGKAH ADMIN (jalankan TERPISAH setelah akun admin dibuat)
-- 1. Supabase > Authentication > Users > Add user.
-- 2. Buat user dengan email yang sama persis dengan ADMIN_EMAIL di index.html.
-- 3. Centang Auto Confirm User.
-- 4. Jalankan SQL di bawah ini setelah user berhasil dibuat.
--    Ganti alamat email contoh dengan email akun admin milikmu.
-- =====================================================
 update public.profiles
-- set role = 'admin', aktif = true, nama = 'Admin'
-- where id = (
--   select id from auth.users
--   where email = 'admin0978@flm-resale.example.com'
-- );
