-- Enforce role-specific permissions instead of treating every membership as an owner.
CREATE OR REPLACE FUNCTION private.has_restaurant_role(target_restaurant uuid, allowed_roles text[])
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT EXISTS (
    SELECT 1 FROM public.restaurant_members rm
    WHERE rm.restaurant_id = target_restaurant
      AND rm.user_id = auth.uid()
      AND rm.role = ANY (allowed_roles)
  );
$function$;

REVOKE ALL ON FUNCTION private.has_restaurant_role(uuid, text[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.has_restaurant_role(uuid, text[]) TO authenticated;

ALTER POLICY restaurants_member_update ON public.restaurants
USING (private.has_restaurant_role(id, ARRAY['owner','manager']))
WITH CHECK (private.has_restaurant_role(id, ARRAY['owner','manager']));
ALTER POLICY menu_member_insert ON public.menu_items
WITH CHECK (private.has_restaurant_role(restaurant_id, ARRAY['owner','manager']));
ALTER POLICY menu_member_update ON public.menu_items
USING (private.has_restaurant_role(restaurant_id, ARRAY['owner','manager']))
WITH CHECK (private.has_restaurant_role(restaurant_id, ARRAY['owner','manager']));
ALTER POLICY menu_member_delete ON public.menu_items
USING (private.has_restaurant_role(restaurant_id, ARRAY['owner','manager']));
ALTER POLICY tables_member_insert ON public.dining_tables
WITH CHECK (private.has_restaurant_role(restaurant_id, ARRAY['owner','manager']));
ALTER POLICY tables_member_update ON public.dining_tables
USING (private.has_restaurant_role(restaurant_id, ARRAY['owner','manager']))
WITH CHECK (private.has_restaurant_role(restaurant_id, ARRAY['owner','manager']));
ALTER POLICY tables_member_delete ON public.dining_tables
USING (private.has_restaurant_role(restaurant_id, ARRAY['owner','manager']));
ALTER POLICY orders_staff_update ON public.orders
USING (private.has_restaurant_role(restaurant_id, ARRAY['owner','manager','staff']))
WITH CHECK (private.has_restaurant_role(restaurant_id, ARRAY['owner','manager','staff']));
ALTER POLICY orders_staff_delete ON public.orders
USING (private.has_restaurant_role(restaurant_id, ARRAY['owner','manager']));
ALTER POLICY waiter_calls_member_update ON public.waiter_calls
USING (private.has_restaurant_role(restaurant_id, ARRAY['owner','manager','staff']))
WITH CHECK (private.has_restaurant_role(restaurant_id, ARRAY['owner','manager','staff']));
