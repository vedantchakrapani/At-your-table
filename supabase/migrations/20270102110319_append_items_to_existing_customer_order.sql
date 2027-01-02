create or replace function private.append_items_to_public_order(
  p_tracking_token uuid,
  p_table_code text,
  p_items jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  target_order public.orders%rowtype;
  item jsonb;
  item_id uuid;
  item_qty integer;
  inserted_count integer := 0;
begin
  if p_tracking_token is null or p_table_code is null
     or p_items is null
     or jsonb_typeof(p_items) is distinct from 'array'
     or jsonb_array_length(p_items) < 1
     or jsonb_array_length(p_items) > 30 then
    raise exception 'Invalid order items.' using errcode = '22023';
  end if;

  select o.* into target_order
  from public.orders o
  join public.dining_tables t on t.id = o.table_id
  where o.tracking_token = p_tracking_token
    and t.public_code = p_table_code
    and t.restaurant_id = o.restaurant_id
  for update of o;

  if not found then
    raise exception 'Order or table link is invalid.' using errcode = 'P0002';
  end if;

  if target_order.status in ('completed','rejected') then
    raise exception 'This order is closed. Please ask the restaurant for help.' using errcode = 'P0001';
  end if;

  for item in select value from pg_catalog.jsonb_array_elements(p_items)
  loop
    begin
      item_id := (item->>'menu_item_id')::uuid;
      item_qty := (item->>'quantity')::integer;
    exception when others then
      raise exception 'Invalid menu item or quantity.' using errcode = '22023';
    end;

    if item_id is null or item_qty < 1 or item_qty > 20 then
      raise exception 'Quantity must be between 1 and 20.' using errcode = '22023';
    end if;

    if not exists (
      select 1 from public.menu_items m
      where m.id = item_id
        and m.restaurant_id = target_order.restaurant_id
        and m.is_available = true
    ) then
      raise exception 'One or more menu items are unavailable.' using errcode = 'P0001';
    end if;

    insert into public.order_items(order_id, restaurant_id, menu_item_id, quantity)
    values (target_order.id, target_order.restaurant_id, item_id, item_qty);

    inserted_count := inserted_count + 1;
  end loop;

  return jsonb_build_object(
    'order_id', target_order.id,
    'tracking_token', target_order.tracking_token,
    'items_added', inserted_count
  );
end;
$function$;

revoke all on function private.append_items_to_public_order(uuid,text,jsonb) from public;
grant usage on schema private to anon, authenticated;
grant execute on function private.append_items_to_public_order(uuid,text,jsonb) to anon, authenticated;

create or replace function public.append_items_to_public_order(
  p_tracking_token uuid,
  p_table_code text,
  p_items jsonb
)
returns jsonb
language sql
security invoker
set search_path = ''
as $function$
  select private.append_items_to_public_order(p_tracking_token, p_table_code, p_items);
$function$;

revoke all on function public.append_items_to_public_order(uuid,text,jsonb) from public;
grant execute on function public.append_items_to_public_order(uuid,text,jsonb) to anon, authenticated;
