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

export type Enquiry = {
  lead_id: string;
  topic: string;
  status: string;
  received_at: string;
};
export type EnquiryDetail = Enquiry & {
  contact_name: string | null;
  reply_email: string;
  message: string;
  consent_version: string;
  triage_version: number;
};
export type EnquiryDecision = "closed" | "do_not_contact";

type FounderOperation = "founder_review_staff" | "set_founder_review_staff" |
  "founder_enquiry_queue" | "read_founder_enquiry" | "set_founder_enquiry_status";

export function founderApi(send: typeof fetch = fetch) {
  const { signIn, factors, stepUp, signOut } = staffApi(send);

  async function request<T>(operation: FounderOperation, session: Session, body: object): Promise<T[]> {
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
    return result as T[];
  }

  async function single<T>(operation: FounderOperation, session: Session, body: object): Promise<T> {
    const rows = await request<T>(operation, session, body);
    if (rows.length !== 1 || !rows[0]) throw new RequestError(502);
    return rows[0];
  }

  return {
    signIn, factors, stepUp, signOut,
    roster: (session: Session) => request<StaffAccess>("founder_review_staff", session, {}),
    updateAccess: (session: Session, staff: StaffAccess) => request<StaffAccess>("set_founder_review_staff", session, {
      p_account: staff.account_id,
      p_state_token: staff.state_token,
      p_assignment: staff.assignment_id,
      p_grant: !staff.assigned,
    }),
    enquiryQueue: (session: Session, cursor?: Enquiry) => request<Enquiry>("founder_enquiry_queue", session, {
      p_before_time: cursor?.received_at ?? null, p_before_id: cursor?.lead_id ?? null,
    }),
    enquiry: (session: Session, lead: string) => single<EnquiryDetail>("read_founder_enquiry", session, { p_lead: lead }),
    setEnquiryStatus: (session: Session, enquiry: EnquiryDetail, status: EnquiryDecision) =>
      single<Enquiry & { triage_version: number }>("set_founder_enquiry_status", session, {
        p_lead: enquiry.lead_id, p_version: enquiry.triage_version, p_expected_status: enquiry.status, p_status: status,
      }),
  };
}
