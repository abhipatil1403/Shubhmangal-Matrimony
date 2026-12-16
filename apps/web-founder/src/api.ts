import { RequestError, staffApi } from "../../web-staff/src/api.ts";
import type { Session } from "../../web-staff/src/api.ts";

export { RequestError };
export type { Factor, Session } from "../../web-staff/src/api.ts";

export type StaffAccess = {
  account_id: string;
  display_name: string | null;
  email: string | null;
  eligible: boolean;
  assigned: boolean;
  state_token: string;
  assignment_id: string | null;
};

type FounderOperation = "founder_review_staff" | "set_founder_review_staff";

export function founderApi(send: typeof fetch = fetch) {
  const { signIn, factors, stepUp, signOut } = staffApi(send);

  async function request(operation: FounderOperation, session: Session, body: object) {
    if (Date.now() >= session.expiresAt) throw new RequestError(401);
    const response = await send(`/api/rest/v1/rpc/sm_${operation}`, {
      method: "POST",
      headers: { Authorization: `Bearer ${session.token}`, Accept: "application/json", "Content-Type": "application/json" },
      body: JSON.stringify(body),
      cache: "no-store",
      credentials: "omit",
      redirect: "error",
      signal: AbortSignal.timeout(15_000),
    });
    const result = await response.json().catch(() => null);
    if (!response.ok) throw new RequestError(response.status, result?.code);
    if (!Array.isArray(result)) throw new RequestError(502);
    return result as StaffAccess[];
  }

  return {
    signIn, factors, stepUp, signOut,
    roster: (session: Session) => request("founder_review_staff", session, {}),
    updateAccess: (session: Session, staff: StaffAccess) => request("set_founder_review_staff", session, {
      p_account: staff.account_id,
      p_state_token: staff.state_token,
      p_assignment: staff.assignment_id,
      p_grant: !staff.assigned,
    }),
  };
}
