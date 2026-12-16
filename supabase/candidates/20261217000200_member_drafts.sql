-- Isolated member draft candidate. Deploy only after separate founder approval.
BEGIN;

CREATE FUNCTION public.sm_member_drafts()
RETURNS TABLE (
    profile_id uuid,
    display_name text,
    birth_date date,
    about_me text,
    profile_version integer,
    profile_status text
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
    SELECT p.id, p.display_name, p.date_of_birth, p.about_me, p.version, p.status
    FROM public.sm_member_entry() AS member
    JOIN matrimony.matrimonial_profiles AS p ON p.subject_account_id = member.account_id
    WHERE p.status IN ('draft', 'correction_required')
    ORDER BY p.created_at, p.id
$function$;

CREATE FUNCTION public.sm_save_member_draft(
    p_profile uuid,
    p_version integer,
    p_display_name text,
    p_birth_date date,
    p_about text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
    member_id uuid;
    draft_id uuid;
    stored_birth_date date;
    stored_status text;
    stored_version integer;
BEGIN
    SELECT account_id INTO member_id FROM public.sm_member_entry();
    IF member_id IS NULL THEN
        RAISE EXCEPTION 'Verified active member required' USING ERRCODE = '42501';
    END IF;

    -- Serialize with account restriction and with the existing self-profile creation RPC.
    PERFORM 1 FROM identity.accounts WHERE id = member_id AND status = 'active' FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Active account required' USING ERRCODE = '42501';
    END IF;

    IF p_profile IS NULL THEN
        IF p_version IS NOT NULL OR length(coalesce(p_about, '')) > 2000 THEN
            RAISE EXCEPTION 'Invalid profile details' USING ERRCODE = '22023';
        END IF;
        draft_id := public.sm_create_self_profile(p_display_name, p_birth_date);
        IF p_about IS NOT NULL THEN
            UPDATE matrimony.matrimonial_profiles
            SET about_me = p_about
            WHERE id = draft_id AND subject_account_id = member_id;
        END IF;
        RETURN draft_id;
    END IF;

    SELECT date_of_birth, status, version INTO stored_birth_date, stored_status, stored_version
    FROM matrimony.matrimonial_profiles
    WHERE id = p_profile AND subject_account_id = member_id
    FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Access denied' USING ERRCODE = '42501';
    END IF;
    IF stored_status NOT IN ('draft', 'correction_required') OR stored_version IS DISTINCT FROM p_version THEN
        RAISE EXCEPTION 'Profile not editable or version conflict' USING ERRCODE = '40001';
    END IF;
    IF p_birth_date IS DISTINCT FROM stored_birth_date THEN
        RAISE EXCEPTION 'Date of birth cannot be changed here' USING ERRCODE = '22023';
    END IF;

    PERFORM public.sm_update_draft_intro(p_profile, p_version, p_display_name, p_about);
    RETURN p_profile;
END
$function$;

REVOKE ALL ON FUNCTION public.sm_member_drafts() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.sm_member_drafts() TO authenticated;
REVOKE ALL ON FUNCTION public.sm_save_member_draft(uuid, integer, text, date, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.sm_save_member_draft(uuid, integer, text, date, text) TO authenticated;

COMMIT;
