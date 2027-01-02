CREATE OR REPLACE FUNCTION private.get_public_waiter_call_status(p_tracking_token uuid)
RETURNS text
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT wc.status
  FROM public.waiter_calls wc
  WHERE wc.tracking_token = p_tracking_token
  LIMIT 1;
$function$;

REVOKE ALL ON FUNCTION private.get_public_waiter_call_status(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.get_public_waiter_call_status(uuid) TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.get_public_waiter_call_status(p_tracking_token uuid)
RETURNS text
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = ''
AS $function$
  SELECT private.get_public_waiter_call_status(p_tracking_token);
$function$;

REVOKE ALL ON FUNCTION public.get_public_waiter_call_status(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_public_waiter_call_status(uuid) TO anon, authenticated;
