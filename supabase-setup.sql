-- 1. Tabel produk (etalase tayang + pengajuan pending)
create table if not exists public.products (
  id uuid primary key default gen_random_uuid(),
  judul text not null,
  harga text not null,
  kategori text not null default 'Anonym',
  link text,
  gambar_url text,
  audio_url text,
  catatan text,
  status text not null default 'pending',
  created_at timestamptz not null default now()
);

-- 2. Tabel postingan komunitas
create table if not exists public.posts (
  id uuid primary key default gen_random_uuid(),
  teks text not null,
  gambar_url text,
  video_url text,
  created_at timestamptz not null default now()
);

-- 3. Aktifkan RLS & izinkan akses publik agar sesuai dengan index.html
alter table public.products enable row level security;
alter table public.posts enable row level security;

drop policy if exists "products_all_access" on public.products;
create policy "products_all_access" on public.products
  for all using (true) with check (true);

drop policy if exists "posts_all_access" on public.posts;
create policy "posts_all_access" on public.posts
  for all using (true) with check (true);

-- 4. Buat bucket storage "media" (publik) untuk foto, audio & video
insert into storage.buckets (id, name, public)
values ('media', 'media', true)
on conflict (id) do update set public = true;

drop policy if exists "media_public_read" on storage.objects;
create policy "media_public_read" on storage.objects
  for select using (bucket_id = 'media');

drop policy if exists "media_public_insert" on storage.objects;
create policy "media_public_insert" on storage.objects
  for insert with check (bucket_id = 'media');

drop policy if exists "media_public_delete" on storage.objects;
create policy "media_public_delete" on storage.objects
  for delete using (bucket_id = 'media');

-- 5. (Opsional) Masukkan produk awal ke database
insert into public.products (judul, harga, kategori, gambar_url, audio_url, status) values
  ('Melodi Onty', 'IDR. 280k', 'Anonym', 'etalase1.jpg', 'etalase1.mp3', 'approved'),
  ('Epam Old', 'IDR. 80k', 'Jastip', 'etalase1.jpg', 'etalase2.mp3', 'approved'),
  ('Alive tante V2', 'IDR. 110k', 'Anonym', 'etalase1.jpg', 'etalase3.mp3', 'approved'),
  ('Thailand edit', 'IDR. Start 85k', 'Jasa RMX', 'etalase1.jpg', 'etalase4.mp3', 'approved'),
  ('Acc old pack', 'IDR. 100k', 'Jastip', 'etalase1.jpg', 'etalase5.mp3', 'approved'),
  ('style jdm', 'IDR. 50k', 'Jastip', 'etalase1.jpg', 'etalase6.mp3', 'approved'),
  ('remake arxie', 'IDR. 50k', 'Jastip', 'etalase1.jpg', 'etalase7.mp3', 'approved'),
  ('bootleg niru farijj', 'IDR. 50k', 'Jastip', 'etalase1.jpg', 'etalase8.mp3', 'approved'),
  ('bosil kompeng', 'IDR. 80k', 'Jastip', 'etalase1.jpg', 'etalase9.mp3', 'approved');
