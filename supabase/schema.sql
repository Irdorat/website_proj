-- Перекрой: схема данных для Supabase
create extension if not exists "uuid-ossp";

create type public.listing_category as enum ('Ткань', 'Одежда', 'Фурнитура', 'Инструменты');
create type public.listing_status as enum ('available', 'reserved', 'transferred', 'hidden');

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  name text not null,
  faculty text,
  avatar_url text,
  role text not null default 'user' check (role in ('user','moderator','admin')),
  created_at timestamptz not null default now()
);

create table public.listings (
  id uuid primary key default uuid_generate_v4(),
  owner_id uuid not null references public.profiles(id) on delete cascade,
  title text not null,
  category public.listing_category not null,
  description text not null,
  location text not null,
  quantity text,
  status public.listing_status not null default 'available',
  moderation_note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.listing_photos (
  id uuid primary key default uuid_generate_v4(),
  listing_id uuid not null references public.listings(id) on delete cascade,
  storage_path text not null,
  sort_order int not null default 0,
  created_at timestamptz not null default now()
);

create table public.conversations (
  id uuid primary key default uuid_generate_v4(),
  listing_id uuid not null references public.listings(id) on delete cascade,
  buyer_id uuid not null references public.profiles(id) on delete cascade,
  owner_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique(listing_id, buyer_id)
);

create table public.messages (
  id uuid primary key default uuid_generate_v4(),
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  sender_id uuid not null references public.profiles(id) on delete cascade,
  body text not null check (char_length(body) between 1 and 4000),
  created_at timestamptz not null default now(),
  read_at timestamptz
);

create table public.reservations (
  id uuid primary key default uuid_generate_v4(),
  listing_id uuid not null references public.listings(id) on delete cascade,
  requester_id uuid not null references public.profiles(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending','accepted','declined','completed','cancelled')),
  created_at timestamptz not null default now()
);

alter table public.profiles enable row level security;
alter table public.listings enable row level security;
alter table public.listing_photos enable row level security;
alter table public.conversations enable row level security;
alter table public.messages enable row level security;
alter table public.reservations enable row level security;

create policy "profiles are visible" on public.profiles for select using (true);
create policy "users edit own profile" on public.profiles for all using (auth.uid() = id) with check (auth.uid() = id);
create policy "available listings are visible" on public.listings for select using (status <> 'hidden' or owner_id = auth.uid());
create policy "users create listings" on public.listings for insert with check (owner_id = auth.uid());
create policy "owners edit listings" on public.listings for update using (owner_id = auth.uid());
create policy "owners delete listings" on public.listings for delete using (owner_id = auth.uid());
create policy "moderators review listings" on public.listings for update using (exists (select 1 from profiles where profiles.id = auth.uid() and profiles.role in ('moderator','admin')));
create policy "photos are visible" on public.listing_photos for select using (true);
create policy "owners manage photos" on public.listing_photos for all using (exists (select 1 from listings where listings.id = listing_id and listings.owner_id = auth.uid()));
create policy "participants see conversations" on public.conversations for select using (buyer_id = auth.uid() or owner_id = auth.uid());
create policy "buyers create conversations" on public.conversations for insert with check (buyer_id = auth.uid());
create policy "participants see messages" on public.messages for select using (exists (select 1 from conversations where conversations.id = conversation_id and (buyer_id = auth.uid() or owner_id = auth.uid())));
create policy "participants send messages" on public.messages for insert with check (sender_id = auth.uid() and exists (select 1 from conversations where conversations.id = conversation_id and (buyer_id = auth.uid() or owner_id = auth.uid())));
create policy "participants see reservations" on public.reservations for select using (requester_id = auth.uid() or exists (select 1 from listings where listings.id = listing_id and listings.owner_id = auth.uid()));
create policy "users create reservations" on public.reservations for insert with check (requester_id = auth.uid());

-- В Storage создайте публичный bucket с именем listing-photos.
-- Путь файла рекомендуется хранить как: <user_id>/<listing_id>/<uuid>-<filename>
