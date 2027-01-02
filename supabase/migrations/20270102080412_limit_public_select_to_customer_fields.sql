-- Do not expose account-owner identifiers or internal timestamps through public table reads.
REVOKE SELECT ON TABLE public.restaurants FROM PUBLIC, anon;
GRANT SELECT (id, name, slug, description, is_active, theme)
ON TABLE public.restaurants TO anon;

-- Public menu reads are limited to fields needed to render the customer menu.
REVOKE SELECT ON TABLE public.menu_items FROM PUBLIC, anon;
GRANT SELECT (id, restaurant_id, name, description, category, price, image_url, is_available, sort_order)
ON TABLE public.menu_items TO anon;

-- QR customers need only the active table's public identifier and display number.
REVOKE SELECT ON TABLE public.dining_tables FROM PUBLIC, anon;
GRANT SELECT (id, restaurant_id, table_number, public_code, is_active)
ON TABLE public.dining_tables TO anon;
