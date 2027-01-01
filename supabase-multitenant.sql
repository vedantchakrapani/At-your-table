-- TableFlow multi-restaurant schema (Phase 1)
-- Additive migration: keeps the old demo data, but disables its insecure anonymous access.
-- Run this file in Supabase Dashboard -> SQL Editor.

create extension if not exists pgcrypto;

create table if not exists public.restaurants (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 1 and 80),
  slug text not null unique check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  description text not null default '',
  created_by uuid not null references auth.users(id) on delete restrict,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.restaurant_members (
  id uuid primary key default gen_random_uuid(),
  restaurant_id uuid not null references public.restaurants(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null default 'owner' check (role in ('owner','manager','staff')),
  created_at timestamptz not null default now(),
  unique (restaurant_id,user_id)
);

create table if not exists public.menu_items (
  id uuid primary key default gen_random_uuid(),
  restaurant_id uuid not null references public.restaurants(id) on delete cascade,
  name text not null check (char_length(name) between 1 and 90),
  description text not null default '',
  category text not null default 'Menu',
  price numeric(10,2) not null check (price > 0),
  image_url text,
  is_available boolean not null default true,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id,restaurant_id)
);

create table if not exists public.dining_tables (
  id uuid primary key default gen_random_uuid(),
  restaurant_id uuid not null references public.restaurants(id) on delete cascade,
  table_number integer not null check (table_number between 1 and 500),
  public_code uuid not null unique default gen_random_uuid(),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  unique (restaurant_id,table_number),
  unique (id,restaurant_id)
);

create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(),
  restaurant_id uuid not null references public.restaurants(id) on delete cascade,
  table_id uuid not null references public.dining_tables(id) on delete restrict,
  table_number integer not null,
  customer_name text not null default 'Guest' check (char_length(customer_name) <= 60),
  status text not null default 'pending' check (status in ('pending','accepted','preparing','ready','completed','rejected')),
  total numeric(10,2) not null check (total >= 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint order_table_restaurant_fk foreign key (table_id,restaurant_id)
    references public.dining_tables(id,restaurant_id) deferrable initially immediate
);

create table if not exists public.order_items (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  restaurant_id uuid not null references public.restaurants(id) on delete cascade,
  menu_item_id uuid,
  name text not null,
  quantity integer not null check (quantity between 1 and 50),
  unit_price numeric(10,2) not null check (unit_price > 0),
  created_at timestamptz not null default now(),
  constraint order_item_restaurant_fk foreign key (menu_item_id,restaurant_id)
    references public.menu_items(id,restaurant_id) on delete set null (menu_item_id) deferrable initially immediate
);

-- Composite unique keys required by the cross-tenant foreign keys above.
create index if not exists menu_items_restaurant_sort_idx on public.menu_items(restaurant_id,sort_order);
create index if not exists orders_restaurant_created_idx on public.orders(restaurant_id,created_at desc);
create index if not exists order_items_order_idx on public.order_items(order_id);
create index if not exists restaurant_members_user_idx on public.restaurant_members(user_id);

-- Never trust a price or dish name submitted by a customer's browser.
create or replace function public.snapshot_menu_item_for_order()
returns trigger
language plpgsql security definer
set search_path = public
as $$
declare actual_name text; actual_price numeric(10,2); actual_restaurant uuid; actual_available boolean;
begin
  if new.menu_item_id is null then
    return new; -- historical order line after its menu item is deleted
  end if;
  select m.name, m.price, m.restaurant_id, m.is_available
    into actual_name, actual_price, actual_restaurant, actual_available
    from public.menu_items m where m.id = new.menu_item_id;
  if not found or actual_restaurant <> new.restaurant_id or not actual_available then
    raise exception 'Menu item is unavailable for this restaurant';
  end if;
  new.name := actual_name;
  new.unit_price := actual_price;
  return new;
end;
$$;
drop trigger if exists order_item_snapshot_before_insert on public.order_items;
create trigger order_item_snapshot_before_insert
before insert or update of menu_item_id, restaurant_id, name, unit_price on public.order_items
for each row execute function public.snapshot_menu_item_for_order();

-- Recalculate the order total from trusted menu-price snapshots.
create or replace function public.refresh_order_total()
returns trigger
language plpgsql security definer
set search_path = public
as $$
declare target_id uuid;
begin
  if tg_op = 'DELETE' then
    target_id := old.order_id;
  else
    target_id := new.order_id;
  end if;
  update public.orders o set total = coalesce((
    select sum(oi.quantity * oi.unit_price) from public.order_items oi where oi.order_id = target_id
  ),0), updated_at = now()
  where o.id = target_id;
  return null;
end;
$$;
drop trigger if exists order_items_refresh_total on public.order_items;
create trigger order_items_refresh_total
after insert or update or delete on public.order_items
for each row execute function public.refresh_order_total();

-- Security-definer helper avoids recursive RLS checks on restaurant_members.
create or replace function public.is_restaurant_member(target_restaurant uuid)
returns boolean
language sql stable security definer
set search_path = public
as $$
  select exists (
    select 1 from public.restaurant_members rm
    where rm.restaurant_id = target_restaurant and rm.user_id = auth.uid()
  );
$$;
revoke all on function public.is_restaurant_member(uuid) from public;
grant execute on function public.is_restaurant_member(uuid) to anon, authenticated;

-- Customer order-line policy helper: checks pending order without exposing order rows publicly.
create or replace function public.is_pending_order(target_order uuid, target_restaurant uuid)
returns boolean
language sql stable security definer
set search_path = public
as $$
  select exists (select 1 from public.orders o
    where o.id = target_order and o.restaurant_id = target_restaurant and o.status = 'pending');
$$;
revoke all on function public.is_pending_order(uuid,uuid) from public;
grant execute on function public.is_pending_order(uuid,uuid) to anon, authenticated;

alter table public.restaurants enable row level security;
alter table public.restaurant_members enable row level security;
alter table public.menu_items enable row level security;
alter table public.dining_tables enable row level security;
alter table public.orders enable row level security;
alter table public.order_items enable row level security;

-- Restaurants: public can see active restaurant profile; creator can create and members can manage.
drop policy if exists restaurants_public_read on public.restaurants;
create policy restaurants_public_read on public.restaurants for select to anon, authenticated
using (is_active = true or public.is_restaurant_member(id));
drop policy if exists restaurants_owner_insert on public.restaurants;
create policy restaurants_owner_insert on public.restaurants for insert to authenticated
with check (created_by = auth.uid());
drop policy if exists restaurants_member_update on public.restaurants;
create policy restaurants_member_update on public.restaurants for update to authenticated
using (public.is_restaurant_member(id)) with check (public.is_restaurant_member(id));

-- Membership: users can read their own membership; a restaurant creator can add their own owner membership.
drop policy if exists members_read on public.restaurant_members;
create policy members_read on public.restaurant_members for select to authenticated
using (user_id = auth.uid() or public.is_restaurant_member(restaurant_id));
drop policy if exists members_owner_create on public.restaurant_members;
create policy members_owner_create on public.restaurant_members for insert to authenticated
with check (
  user_id = auth.uid() and role = 'owner' and exists (
    select 1 from public.restaurants r where r.id = restaurant_id and r.created_by = auth.uid()
  )
);

-- Menu and table details are public to support QR ordering; only members can modify them.
drop policy if exists menu_public_read on public.menu_items;
create policy menu_public_read on public.menu_items for select to anon, authenticated
using (is_available = true or public.is_restaurant_member(restaurant_id));
drop policy if exists menu_member_insert on public.menu_items;
create policy menu_member_insert on public.menu_items for insert to authenticated
with check (public.is_restaurant_member(restaurant_id));
drop policy if exists menu_member_update on public.menu_items;
create policy menu_member_update on public.menu_items for update to authenticated
using (public.is_restaurant_member(restaurant_id)) with check (public.is_restaurant_member(restaurant_id));
drop policy if exists menu_member_delete on public.menu_items;
create policy menu_member_delete on public.menu_items for delete to authenticated
using (public.is_restaurant_member(restaurant_id));

drop policy if exists tables_public_read on public.dining_tables;
create policy tables_public_read on public.dining_tables for select to anon, authenticated
using (is_active = true or public.is_restaurant_member(restaurant_id));
drop policy if exists tables_member_insert on public.dining_tables;
create policy tables_member_insert on public.dining_tables for insert to authenticated
with check (public.is_restaurant_member(restaurant_id));
drop policy if exists tables_member_update on public.dining_tables;
create policy tables_member_update on public.dining_tables for update to authenticated
using (public.is_restaurant_member(restaurant_id)) with check (public.is_restaurant_member(restaurant_id));
drop policy if exists tables_member_delete on public.dining_tables;
create policy tables_member_delete on public.dining_tables for delete to authenticated
using (public.is_restaurant_member(restaurant_id));

-- Customers can create orders only for an active restaurant and one of its active tables.
-- Staff can read and update only orders belonging to their restaurant.
drop policy if exists orders_customer_insert on public.orders;
create policy orders_customer_insert on public.orders for insert to anon, authenticated
with check (
  status = 'pending' and exists (
    select 1 from public.restaurants r
    join public.dining_tables t on t.restaurant_id = r.id
    where r.id = restaurant_id and r.is_active = true and t.id = table_id
      and t.is_active = true and t.table_number = table_number
  )
);
drop policy if exists orders_staff_read on public.orders;
create policy orders_staff_read on public.orders for select to authenticated
using (public.is_restaurant_member(restaurant_id));
drop policy if exists orders_staff_update on public.orders;
create policy orders_staff_update on public.orders for update to authenticated
using (public.is_restaurant_member(restaurant_id))
with check (public.is_restaurant_member(restaurant_id));
drop policy if exists orders_staff_delete on public.orders;
create policy orders_staff_delete on public.orders for delete to authenticated
using (public.is_restaurant_member(restaurant_id));

-- Order line items: customers may add lines to a pending order; staff can read them.
drop policy if exists order_items_customer_insert on public.order_items;
create policy order_items_customer_insert on public.order_items for insert to anon, authenticated
with check (
  public.is_pending_order(order_id,restaurant_id)
  and menu_item_id is not null and exists (
    select 1 from public.menu_items m where m.id = menu_item_id and m.restaurant_id = restaurant_id and m.is_available = true
  )
);
drop policy if exists order_items_staff_read on public.order_items;
create policy order_items_staff_read on public.order_items for select to authenticated
using (public.is_restaurant_member(restaurant_id));
drop policy if exists order_items_staff_delete on public.order_items;
create policy order_items_staff_delete on public.order_items for delete to authenticated
using (public.is_restaurant_member(restaurant_id));

-- Allow browser clients to use the tables through PostgREST.
grant select, insert, update, delete on public.restaurants to authenticated;
grant select, insert, update, delete on public.restaurant_members to authenticated;
grant select, insert, update, delete on public.menu_items to authenticated;
grant select, insert, update, delete on public.dining_tables to authenticated;
grant select, insert, update, delete on public.orders to authenticated;
grant select, insert, update, delete on public.order_items to authenticated;
grant select on public.restaurants, public.menu_items, public.dining_tables to anon;
grant insert on public.orders, public.order_items to anon;

-- Lock down the previous single-restaurant demo table without deleting its data.
-- The new frontend no longer reads from public.docs.
do $$ begin
  if to_regclass('public.docs') is not null then
    execute 'drop policy if exists d_read on public.docs';
    execute 'drop policy if exists d_add on public.docs';
    execute 'drop policy if exists d_change on public.docs';
    execute 'drop policy if exists d_remove on public.docs';
    execute 'drop policy if exists demo_all on public.docs';
    execute 'revoke all on public.docs from anon';
  end if;
end $$;

-- End of Phase 1 schema.
