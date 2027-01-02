-- Correctly qualify outer order_items columns in the RLS policy.
ALTER POLICY order_items_customer_insert ON public.order_items
WITH CHECK (
  private.is_pending_order(order_items.order_id, order_items.restaurant_id)
  AND order_items.menu_item_id IS NOT NULL
  AND EXISTS (
    SELECT 1
    FROM public.menu_items m
    WHERE m.id = order_items.menu_item_id
      AND m.restaurant_id = order_items.restaurant_id
      AND m.is_available = true
  )
);

-- Support the per-table throttling queries efficiently.
CREATE INDEX IF NOT EXISTS orders_table_created_idx
ON public.orders (table_id, created_at DESC);

CREATE INDEX IF NOT EXISTS waiter_calls_table_created_idx
ON public.waiter_calls (table_id, created_at DESC);
