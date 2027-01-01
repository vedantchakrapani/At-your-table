drop table if exists docs;
create table shop_docs (rid uuid, kind text, id text, data jsonb not null, primary key (rid, kind, id));
alter table shop_docs enable row level security;
create policy owner_all on shop_docs for all to authenticated using (rid = auth.uid()) with check (rid = auth.uid());
create policy public_menu on shop_docs for select to anon, authenticated using (kind in ('menu','info'));
grant select on shop_docs to anon;
grant select, insert, update, delete on shop_docs to authenticated;
create function place(r uuid, k text, i text, d jsonb) returns void language plpgsql security definer set search_path = public as $$
begin
  if k not in ('order','call') then raise exception 'not allowed'; end if;
  if k = 'order' then d := d || '{"s":0,"paid":false}'; end if;
  insert into shop_docs values (r, k, i, d);
end $$;
create function my_orders(r uuid, ids text[]) returns setof jsonb language sql security definer set search_path = public as
$$ select data from shop_docs where rid = r and kind = 'order' and id = any(ids) $$;
create function edit_order(r uuid, i text, t int, p text) returns void language sql security definer set search_path = public as $$
  update shop_docs set data = data
    || case when t between 1 and 6 and (data->>'s')::int < 3 and (data->>'table')::int <> t then jsonb_build_object('table', t, 'moved', data->'table') else '{}'::jsonb end
    || case when p in ('online','cash') then jsonb_build_object('pay', p) else '{}'::jsonb end
  where rid = r and kind = 'order' and id = i
$$;
grant execute on function place, my_orders, edit_order to anon, authenticated;
