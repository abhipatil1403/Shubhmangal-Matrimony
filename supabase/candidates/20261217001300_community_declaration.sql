-- Optional isolated candidate. Hosted execution requires separate founder approval.
BEGIN;

CREATE TABLE compliance.community_declarations (
    profile_id uuid NOT NULL REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE,
    account_id uuid NOT NULL REFERENCES identity.accounts(id) ON DELETE CASCADE,
    community_id uuid NOT NULL REFERENCES catalog.communities(id),
    declaration_version integer NOT NULL CHECK (declaration_version > 0),
    declared_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (profile_id, account_id, community_id, declaration_version)
);
ALTER TABLE compliance.community_declarations ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE compliance.community_declarations FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION internal.sm_current_community_declaration_version()
RETURNS integer
LANGUAGE sql
IMMUTABLE
SET search_path TO ''
AS $function$ SELECT 1 $function$;

CREATE FUNCTION internal.sm_has_current_community_declaration(p_profile uuid, p_account uuid, p_community uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SET search_path TO ''
AS $function$
    SELECT EXISTS (
        SELECT 1 FROM compliance.community_declarations AS declaration
        JOIN catalog.communities AS community ON community.id = declaration.community_id
        WHERE declaration.profile_id = p_profile AND declaration.account_id = p_account
          AND declaration.community_id = p_community
          AND declaration.declaration_version = internal.sm_current_community_declaration_version()
          AND community.code = 'lingayat' AND community.is_active
    )
$function$;

CREATE FUNCTION public.sm_member_community_declaration(p_profile uuid)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
    profile record;
BEGIN
    SELECT p.id, p.subject_account_id, p.community_id, p.status INTO profile
    FROM public.sm_member_entry() AS member
    JOIN matrimony.matrimonial_profiles AS p ON p.subject_account_id = member.account_id
    WHERE p.id = p_profile;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Access denied' USING ERRCODE = '42501';
    END IF;
    IF profile.status NOT IN ('draft', 'correction_required') THEN
        RAISE EXCEPTION 'Profile not editable' USING ERRCODE = '40001';
    END IF;
    RETURN jsonb_build_object(
        'declaration_version', internal.sm_current_community_declaration_version(),
        'declared', internal.sm_has_current_community_declaration(profile.id, profile.subject_account_id, profile.community_id)
    );
END
$function$;

CREATE FUNCTION public.sm_record_member_community_declaration(
    p_profile uuid, p_declaration_version integer, p_declared boolean
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
    profile record;
    community_id uuid;
    current_version integer := internal.sm_current_community_declaration_version();
BEGIN
    SELECT * INTO STRICT profile FROM internal.sm_lock_member_submission_profile(p_profile);
    IF profile.profile_status NOT IN ('draft', 'correction_required') THEN
        RAISE EXCEPTION 'Profile not editable' USING ERRCODE = '40001';
    END IF;
    IF p_declared IS DISTINCT FROM true OR p_declaration_version IS NULL THEN
        RAISE EXCEPTION 'Explicit community declaration required' USING ERRCODE = '22023';
    END IF;
    IF p_declaration_version <> current_version THEN
        RAISE EXCEPTION 'Community declaration version changed' USING ERRCODE = '40001';
    END IF;
    SELECT c.id INTO community_id
    FROM matrimony.matrimonial_profiles AS p
    JOIN catalog.communities AS c ON c.id = p.community_id AND c.code = 'lingayat' AND c.is_active
    WHERE p.id = p_profile;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Community declaration unavailable for this profile' USING ERRCODE = '22023';
    END IF;

    INSERT INTO compliance.community_declarations (profile_id, account_id, community_id, declaration_version)
    VALUES (p_profile, profile.member_id, community_id, current_version) ON CONFLICT DO NOTHING;
    IF FOUND THEN
        INSERT INTO compliance.audit_events (actor_account_id, action_code, resource_type, resource_id)
        VALUES (profile.member_id, 'profile_community_declared', 'profile', p_profile);
    END IF;
    RETURN jsonb_build_object('declaration_version', current_version, 'declared', true);
END
$function$;

CREATE FUNCTION internal.sm_require_profile_community_declaration()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
    -- Revoking verifier access may return a legacy case to its existing review queue.
    IF TG_OP = 'UPDATE' THEN
        IF OLD.status = 'under_review' AND NEW.status = 'submitted' AND NEW.version = OLD.version + 1
            AND NEW.subject_account_id IS NOT DISTINCT FROM OLD.subject_account_id
            AND NEW.community_id IS NOT DISTINCT FROM OLD.community_id
            AND EXISTS (
                SELECT 1 FROM security.profile_reviews AS review
                WHERE review.profile_id = OLD.id AND review.claimed_version = OLD.version
                  AND review.decision = 'requeued' AND review.decided_at IS NOT NULL
            ) THEN
            RETURN NEW;
        END IF;
    END IF;
    IF NOT internal.sm_has_current_community_declaration(NEW.id, NEW.subject_account_id, NEW.community_id) THEN
        RAISE EXCEPTION 'Current community declaration required' USING ERRCODE = '22023';
    END IF;
    RETURN NEW;
END
$function$;

-- The database transition guard also covers legacy helpers and operator-initiated publication.
CREATE TRIGGER sm_require_profile_community_declaration
BEFORE INSERT OR UPDATE OF status, subject_account_id, community_id ON matrimony.matrimonial_profiles
FOR EACH ROW WHEN (NEW.status IN ('submitted', 'active'))
EXECUTE FUNCTION internal.sm_require_profile_community_declaration();

-- Enforce the declaration on submission retries that return without issuing an UPDATE.
ALTER FUNCTION public.sm_submit_member_profile(uuid, integer) SET SCHEMA internal;
ALTER FUNCTION internal.sm_submit_member_profile(uuid, integer) RENAME TO sm_submit_member_profile_after_declaration;
CREATE FUNCTION public.sm_submit_member_profile(p_profile uuid, p_version integer)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
    profile record;
BEGIN
    SELECT * INTO STRICT profile FROM internal.sm_lock_member_submission_profile(p_profile);
    IF NOT EXISTS (
        SELECT 1 FROM matrimony.matrimonial_profiles AS p WHERE p.id = p_profile
        AND internal.sm_has_current_community_declaration(p.id, profile.member_id, p.community_id)
    ) THEN
        RAISE EXCEPTION 'Current community declaration required' USING ERRCODE = '22023';
    END IF;
    RETURN internal.sm_submit_member_profile_after_declaration(p_profile, p_version);
END
$function$;

REVOKE ALL ON FUNCTION internal.sm_current_community_declaration_version(),
    internal.sm_has_current_community_declaration(uuid, uuid, uuid), internal.sm_require_profile_community_declaration(),
    internal.sm_submit_member_profile_after_declaration(uuid, integer) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.sm_member_community_declaration(uuid),
    public.sm_record_member_community_declaration(uuid, integer, boolean), public.sm_submit_member_profile(uuid, integer)
    FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.sm_member_community_declaration(uuid),
    public.sm_record_member_community_declaration(uuid, integer, boolean), public.sm_submit_member_profile(uuid, integer) TO authenticated;

COMMIT;
