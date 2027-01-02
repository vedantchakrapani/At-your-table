-- These legacy/demo tables are not used by the current application.
-- Keep them and their data, but explicitly deny all API-role access.
REVOKE ALL ON TABLE public.docs FROM PUBLIC, anon, authenticated;
REVOKE ALL ON TABLE public.shop_docs FROM PUBLIC, anon, authenticated;

CREATE POLICY docs_deny_all
ON public.docs
AS RESTRICTIVE
FOR ALL
TO anon, authenticated
USING (false)
WITH CHECK (false);

CREATE POLICY shop_docs_deny_all
ON public.shop_docs
AS RESTRICTIVE
FOR ALL
TO anon, authenticated
USING (false)
WITH CHECK (false);
