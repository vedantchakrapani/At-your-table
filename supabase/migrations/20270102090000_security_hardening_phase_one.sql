-- Security hardening phase 1: preserve existing data and current customer/staff flows.

REVOKE ALL ON FUNCTION public.place(uuid, text, text, jsonb) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.edit_order(uuid, text, integer, text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.my_orders(uuid, text[]) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.get_public_menu_bestsellers(text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.refresh_order_total() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.snapshot_menu_item_for_order() FROM PUBLIC, anon, authenticated;

REVOKE TRUNCATE, REFERENCES, TRIGGER ON ALL TABLES IN SCHEMA public FROM PUBLIC, anon, authenticated;

ALTER TABLE public.orders ALTER COLUMN total SET DEFAULT 0;
REVOKE INSERT ON TABLE public.orders FROM PUBLIC, anon, authenticated;
GRANT INSERT (id, tracking_token, restaurant_id, table_id, table_number, customer_name)
ON TABLE public.orders TO anon, authenticated;

REVOKE INSERT ON TABLE public.order_items FROM PUBLIC, anon, authenticated;
GRANT INSERT (order_id, restaurant_id, menu_item_id, quantity)
ON TABLE public.order_items TO anon, authenticated;

REVOKE INSERT ON TABLE public.waiter_calls FROM PUBLIC, anon, authenticated;
GRANT INSERT (tracking_token, restaurant_id, table_id, table_number)
ON TABLE public.waiter_calls TO anon, authenticated;

CREATE UNIQUE INDEX IF NOT EXISTS order_items_one_menu_item_per_order_uidx
ON public.order_items (order_id, menu_item_id)
WHERE menu_item_id IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS waiter_calls_tracking_token_uidx
ON public.waiter_calls (tracking_token);

CREATE OR REPLACE FUNCTION private.enforce_order_rate_limit()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE recent_count integer;
BEGIN
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('order:' || NEW.table_id::text, 0)
  );
  SELECT count(*) INTO recent_count
  FROM public.orders o
  WHERE o.table_id = NEW.table_id
    AND o.created_at > pg_catalog.now() - interval '1 minute';
  IF recent_count >= 20 THEN
    RAISE EXCEPTION 'Too many orders from this table. Please wait a moment.'
      USING ERRCODE = 'P0001';
  END IF;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION private.enforce_waiter_call_rate_limit()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE recent_count integer;
BEGIN
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('waiter:' || NEW.table_id::text, 0)
  );
  SELECT count(*) INTO recent_count
  FROM public.waiter_calls wc
  WHERE wc.table_id = NEW.table_id
    AND wc.created_at > pg_catalog.now() - interval '30 seconds';
  IF recent_count >= 1 THEN
    RAISE EXCEPTION 'A waiter request was sent recently. Please wait a moment.'
      USING ERRCODE = 'P0001';
  END IF;
  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION private.enforce_order_rate_limit() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.enforce_waiter_call_rate_limit() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS orders_rate_limit_before_insert ON public.orders;
CREATE TRIGGER orders_rate_limit_before_insert
BEFORE INSERT ON public.orders
FOR EACH ROW EXECUTE FUNCTION private.enforce_order_rate_limit();

DROP TRIGGER IF EXISTS waiter_calls_rate_limit_before_insert ON public.waiter_calls;
CREATE TRIGGER waiter_calls_rate_limit_before_insert
BEFORE INSERT ON public.waiter_calls
FOR EACH ROW EXECUTE FUNCTION private.enforce_waiter_call_rate_limit();
