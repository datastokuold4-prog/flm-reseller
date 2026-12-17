-- =====================================================
-- SETUP SUPABASE untuk web FLM Resale  (versi 2)
-- Jalankan di: Supabase Dashboard > SQL Editor > New query > Run
-- Aman dijalankan ulang, juga kalau sebelumnya sudah menjalankan versi 1.
-- =====================================================

-- ---------- TABEL ----------
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  role text not null default 'seller' check (role in ('seller','admin')),
  nama text not null default '' check (char_length(nama) <= 40),
  wa text not null default '' check (char_length(wa) <= 20),
  aktif boolean not null default false,
  created_at timestamptz not null default now()
);

-- username login penjual (hanya admin & pemilik akun yang bisa membaca)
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
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  created_at timestamptz not null default now()
);
alter table public.products add column if not exists link text;

-- postingan komunitas (dibuat admin)
create table if not exists public.posts (
  id uuid primary key default gen_random_uuid(),
  teks text not null check (char_length(teks) <= 2000),
  gambar_url text,
  video_url text,
  created_at timestamptz not null default now()
);

-- ---------- FUNGSI ----------
create or replace function public.is_admin()
returns boolean language sql security definer set search_path = public stable as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role = 'admin' and aktif)
$$;

create or replace function public.is_active_seller()
returns boolean language sql security definer set search_path = public stable as $$
  select exists (select 1 from public.profiles where id = auth.uid() and aktif)
$$;

-- Akun baru otomatis dapat profil (role seller, NONAKTIF sampai admin mengaktifkan)
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, role, nama, wa, aktif)
  values (
    new.id, 'seller',
    left(coalesce(new.raw_user_meta_data->>'nama', ''), 40),
    left(coalesce(new.raw_user_meta_data->>'wa', ''), 20),
    false
  );
  if coalesce(new.raw_user_meta_data->>'username', '') <> '' then
    insert into public.kredensial (id, username)
    values (new.id, left(lower(new.raw_user_meta_data->>'username'), 20));
  end if;
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------- KEAMANAN (RLS) ----------
alter table public.profiles enable row level security;
alter table public.kredensial enable row level security;
alter table public.products enable row level security;
alter table public.posts enable row level security;

-- profiles: publik boleh baca (nama + WA penjual tampil di web), hanya admin yang boleh ubah
drop policy if exists "profiles_read" on public.profiles;
create policy "profiles_read" on public.profiles for select using (true);
drop policy if exists "profiles_admin_update" on public.profiles;
create policy "profiles_admin_update" on public.profiles for update
  using (public.is_admin()) with check (public.is_admin());

-- kredensial
drop policy if exists "kredensial_read" on public.kredensial;
create policy "kredensial_read" on public.kredensial for select
  using (id = auth.uid() or public.is_admin());

-- products
drop policy if exists "products_read" on public.products;
create policy "products_read" on public.products for select
  using (status = 'approved' or seller_id = auth.uid() or public.is_admin());

drop policy if exists "products_insert" on public.products;
create policy "products_insert" on public.products for insert to authenticated
  with check (
    public.is_admin()
    or (seller_id = auth.uid() and status = 'pending'
        and kategori = 'Penjual Asli' and public.is_active_seller())
  );

drop policy if exists "products_admin_update" on public.products;
create policy "products_admin_update" on public.products for update
  using (public.is_admin()) with check (public.is_admin());

drop policy if exists "products_delete" on public.products;
create policy "products_delete" on public.products for delete
  using (seller_id = auth.uid() or public.is_admin());

-- posts (komunitas): publik baca, admin kelola
drop policy if exists "posts_read" on public.posts;
create policy "posts_read" on public.posts for select using (true);
drop policy if exists "posts_admin_insert" on public.posts;
create policy "posts_admin_insert" on public.posts for insert to authenticated with check (public.is_admin());
drop policy if exists "posts_admin_update" on public.posts;
create policy "posts_admin_update" on public.posts for update using (public.is_admin()) with check (public.is_admin());
drop policy if exists "posts_admin_delete" on public.posts;
create policy "posts_admin_delete" on public.posts for delete using (public.is_admin());

-- ---------- STORAGE (foto, audio, video) ----------
insert into storage.buckets (id, name, public, file_size_limit)
values ('media', 'media', true, 52428800)
on conflict (id) do update set public = true, file_size_limit = 52428800;

drop policy if exists "media_read" on storage.objects;
create policy "media_read" on storage.objects for select using (bucket_id = 'media');

drop policy if exists "media_insert" on storage.objects;
create policy "media_insert" on storage.objects for insert to authenticated
  with check (
    bucket_id = 'media'
    and (storage.foldername(name))[1] = auth.uid()::text
    and public.is_active_seller()
  );

drop policy if exists "media_delete" on storage.objects;
create policy "media_delete" on storage.objects for delete to authenticated
  using (
    bucket_id = 'media'
    and ((storage.foldername(name))[1] = auth.uid()::text or public.is_admin())
  );

-- =====================================================
-- LANGKAH TERAKHIR: jadikan akunmu admin
-- 1. Supabase > Authentication > Users > Add user
--      Email    : admin@flm-resale.example.com   (harus sama dengan ADMIN_EMAIL di index.html)
--      Password : KEY PRIVAT kamu (pakai yang panjang, minimal 16 karakter)
--      Centang "Auto Confirm User"
-- 2. Jalankan perintah di bawah ini (hapus tanda -- di depannya):
-- =====================================================
-- update public.profiles
--    set role = 'admin', aktif = true, nama = 'Admin'
--  where id = (select id from auth.users where email = 'admin@flm-resale.example.com');
