-- The old single-restaurant JSON store is unused and empty; close it without deleting it.
DROP POLICY IF EXISTS owner_all ON public.shop_docs;
DROP POLICY IF EXISTS public_menu ON public.shop_docs;
REVOKE ALL ON TABLE public.shop_docs FROM PUBLIC, anon, authenticated;

-- Permanently remove the obsolete public RPCs now that the current app no longer uses them.
DROP FUNCTION IF EXISTS public.place(uuid, text, text, jsonb);
DROP FUNCTION IF EXISTS public.edit_order(uuid, text, integer, text);
DROP FUNCTION IF EXISTS public.my_orders(uuid, text[]);
DROP FUNCTION IF EXISTS public.get_public_menu_bestsellers(text);
