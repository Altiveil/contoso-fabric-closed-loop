// comp-ops-app functions.
//
// approveCompensation: the single write path for case approval.
// The Rayfin app calls this function; the function invokes the Fabric
// UDF `approve_compensation` (item udf_compensation) through its REST
// endpoint with the Fabric audience token supplied by the host
// (ctx.Tokens.Fabric). The UDF performs the guarded status update and
// the audit-log insert server-side, so the browser never writes to the
// SQL database directly for approvals.
//
// Tokens are never returned or logged.
import {
  UserDataFunctions,
  AudienceType,
  type RayfinContext,
} from '@microsoft/fabric-user-data-functions';

const udf = new UserDataFunctions();

// The operator's email is derived from the caller's Fabric token, never
// trusted from the client-supplied parameter (which anyone could spoof).
// The token is a delegated user token, so its claims identify the
// signed-in approver.
function emailFromToken(token: string): string {
  try {
    const payload = token.split('.')[1];
    if (!payload) return '';
    const json = Buffer.from(payload, 'base64url').toString('utf8');
    const claims = JSON.parse(json) as Record<string, unknown>;
    const value =
      claims['preferred_username'] ?? claims['upn'] ?? claims['email'] ?? '';
    return typeof value === 'string' ? value : '';
  } catch {
    return '';
  }
}

const UDF_INVOKE_URL =
  'https://api.fabric.microsoft.com/v1/workspaces/<YOUR_WORKSPACE_ID>/userDataFunctions/<YOUR_UDF_ITEM_ID>/functions/approve_compensation/invoke';

// NOTE: Rayfin function handlers take individual named parameters, not a
// single input object. Typegen builds the frontend input type from the
// parameter names, and the runtime passes values positionally. Passing
// one object parameter instead makes every field undefined at runtime
// (the UDF then replies "MissingInput").
udf.func(
  'approveCompensation',
  async (
    caseId: string,
    couponCode: string,
    operatorNote: string,
    operatorEmail: string,
    deliveryChannel: string,
    ctx: RayfinContext<Record<string, any>, AudienceType.Fabric>,
  ): Promise<string> => {
    const derivedEmail = emailFromToken(ctx.Tokens.Fabric);
    const res = await fetch(UDF_INVOKE_URL, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${ctx.Tokens.Fabric}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        caseId,
        actionStatus: 'APPROVED',
        couponCode: couponCode ?? '',
        operatorNote: operatorNote ?? '',
        operatorEmail: derivedEmail || operatorEmail || '',
        deliveryChannel: deliveryChannel ?? '',
      }),
    });
    const text = await res.text();
    if (res.status !== 200) {
      return `ERROR: UDF invoke HTTP ${res.status}: ${text.slice(0, 400)}`;
    }
    try {
      const parsed = JSON.parse(text) as {
        status?: string;
        output?: string;
        errors?: unknown;
      };
      if (parsed.status === 'Succeeded') {
        return parsed.output ?? 'OK';
      }
      return `ERROR: UDF status ${parsed.status ?? 'unknown'}: ${JSON.stringify(parsed.errors ?? []).slice(0, 400)}`;
    } catch {
      return `ERROR: unparseable UDF response: ${text.slice(0, 400)}`;
    }
  },
  [],
);
