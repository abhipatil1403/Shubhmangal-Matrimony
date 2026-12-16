-- M04 isolated candidate. Review after M02 and keep separate from its rollout.
BEGIN;

CREATE FUNCTION public.sm_member_entry()
RETURNS TABLE (account_id uuid, display_name text, preferred_locale text)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
    SELECT a.id, a.display_name, a.preferred_locale
    FROM identity.accounts AS a
    JOIN auth.users AS u ON u.id = a.id
    WHERE a.id = auth.uid()
      AND u.email_confirmed_at IS NOT NULL
      AND a.status = 'active'
      AND COALESCE(
          NULLIF(pg_catalog.current_setting('request.jwt.claims', true), '')::jsonb -> 'amr',
          '[]'::jsonb
      ) @> '[{"method":"password"}]'::jsonb
$function$;

REVOKE ALL ON FUNCTION public.sm_member_entry() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.sm_member_entry() TO authenticated;

COMMIT;
