-- Move internal RLS helpers out of the exposed public API schema.
CREATE OR REPLACE FUNCTION private.is_restaurant_member(target_restaurant uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT EXISTS (
    SELECT 1 FROM public.restaurant_members rm
    WHERE rm.restaurant_id = target_restaurant AND rm.user_id = auth.uid()
  );
$function$;

CREATE OR REPLACE FUNCTION private.is_pending_order(target_order uuid, target_restaurant uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT EXISTS (
    SELECT 1 FROM public.orders o
    WHERE o.id = target_order AND o.restaurant_id = target_restaurant AND o.status = 'pending'
  );
$function$;

GRANT USAGE ON SCHEMA private TO anon, authenticated;
REVOKE ALL ON FUNCTION private.is_restaurant_member(uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION private.is_pending_order(uuid, uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.is_restaurant_member(uuid) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION private.is_pending_order(uuid, uuid) TO anon, authenticated;

ALTER POLICY restaurants_public_read ON public.restaurants
USING (is_active = true OR private.is_restaurant_member(id));
ALTER POLICY restaurants_member_update ON public.restaurants
USING (private.is_restaurant_member(id)) WITH CHECK (private.is_restaurant_member(id));
ALTER POLICY members_read ON public.restaurant_members
USING (user_id = auth.uid() OR private.is_restaurant_member(restaurant_id));
ALTER POLICY menu_public_read ON public.menu_items
USING (is_available = true OR private.is_restaurant_member(restaurant_id));
ALTER POLICY menu_member_insert ON public.menu_items
WITH CHECK (private.is_restaurant_member(restaurant_id));
ALTER POLICY menu_member_update ON public.menu_items
USING (private.is_restaurant_member(restaurant_id)) WITH CHECK (private.is_restaurant_member(restaurant_id));
ALTER POLICY menu_member_delete ON public.menu_items
USING (private.is_restaurant_member(restaurant_id));
ALTER POLICY tables_public_read ON public.dining_tables
USING (is_active = true OR private.is_restaurant_member(restaurant_id));
ALTER POLICY tables_member_insert ON public.dining_tables
WITH CHECK (private.is_restaurant_member(restaurant_id));
ALTER POLICY tables_member_update ON public.dining_tables
USING (private.is_restaurant_member(restaurant_id)) WITH CHECK (private.is_restaurant_member(restaurant_id));
ALTER POLICY tables_member_delete ON public.dining_tables
USING (private.is_restaurant_member(restaurant_id));
ALTER POLICY orders_staff_read ON public.orders
USING (private.is_restaurant_member(restaurant_id));
ALTER POLICY orders_staff_update ON public.orders
USING (private.is_restaurant_member(restaurant_id)) WITH CHECK (private.is_restaurant_member(restaurant_id));
ALTER POLICY orders_staff_delete ON public.orders
USING (private.is_restaurant_member(restaurant_id));
ALTER POLICY order_items_customer_insert ON public.order_items
WITH CHECK (
  private.is_pending_order(order_id, restaurant_id)
  AND menu_item_id IS NOT NULL
  AND EXISTS (
    SELECT 1 FROM public.menu_items m
    WHERE m.id = menu_item_id AND m.restaurant_id = restaurant_id AND m.is_available = true
  )
);
ALTER POLICY order_items_staff_read ON public.order_items
USING (private.is_restaurant_member(restaurant_id));
ALTER POLICY order_items_staff_delete ON public.order_items
USING (private.is_restaurant_member(restaurant_id));
ALTER POLICY waiter_calls_member_read ON public.waiter_calls
USING (private.is_restaurant_member(restaurant_id));
ALTER POLICY waiter_calls_member_update ON public.waiter_calls
USING (private.is_restaurant_member(restaurant_id)) WITH CHECK (private.is_restaurant_member(restaurant_id));

REVOKE ALL ON FUNCTION public.is_restaurant_member(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.is_pending_order(uuid, uuid) FROM PUBLIC, anon, authenticated;
DROP FUNCTION public.is_restaurant_member(uuid);
DROP FUNCTION public.is_pending_order(uuid, uuid);
