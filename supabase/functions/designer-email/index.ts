import { sendMail } from "./mail.ts";

const url = Deno.env.get("SUPABASE_URL")!;
const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Cache-Control": "no-store",
};

const actions = new Set([
  "inbox",
  "owner_list",
  "invite_send",
  "invite_resend",
  "invite_cancel",
  "invite_preview",
  "invite_accept",
  "invite_decline",
  "verification_first",
  "verification_resend",
  "verification_confirm",
  "change_request",
  "change_confirm",
]);
const mailActions = new Map<string, "invite" | "verify" | "change">([
  ["invite_send", "invite"],
  ["invite_resend", "invite"],
  ["verification_first", "verify"],
  ["verification_resend", "verify"],
  ["change_request", "change"],
]);

function json(value: unknown, status = 200) {
  return Response.json(value, { status, headers: cors });
}

function sessionId(authorization: string): string {
  const payload = authorization.split(".")[1].replace(/-/g, "+").replace(
    /_/g,
    "/",
  );
  return JSON.parse(atob(payload)).session_id;
}

function authRequest(
  path: string,
  authorization: string,
  body?: unknown,
  admin = false,
) {
  return fetch(`${url}/auth/v1/${path}`, {
    method: body === undefined ? "GET" : admin ? "PUT" : "POST",
    headers: {
      apikey: admin ? serviceKey : anonKey,
      Authorization: authorization,
      "Content-Type": "application/json",
    },
    body: body === undefined ? undefined : JSON.stringify(body),
    signal: AbortSignal.timeout(10000),
  });
}

class RequestError extends Error {
  constructor(readonly code: string, readonly status: number) {
    super(code);
  }
}

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") {
    return new Response(null, { headers: cors });
  }
  if (request.method !== "POST") return json({ error: "invalid_request" }, 405);
  const authorization = request.headers.get("Authorization");
  if (!authorization?.startsWith("Bearer ")) {
    return json({ error: "sign_in" }, 401);
  }

  try {
    const userResponse = await authRequest("user", authorization);
    if (!userResponse.ok) return json({ error: "sign_in" }, 401);
    const user = await userResponse.json();
    const session = sessionId(authorization);
    if (!session) return json({ error: "sign_in" }, 401);

    const body = await request.json().catch(() => null);
    if (!body || !actions.has(body.action)) {
      return json({ error: "invalid_request" }, 400);
    }
    const action: string = body.action;
    const args: Record<string, unknown> = {
      study_id: body.study_id,
      id: body.id,
      email: body.email,
      role: body.role,
      manage_invites: body.manage_invites,
      monitor_progress: body.monitor_progress,
    };
    const rpc = async (operation: string, args: Record<string, unknown>) => {
      const response = await fetch(`${url}/rest/v1/rpc/designer_email_action`, {
        method: "POST",
        headers: {
          apikey: serviceKey,
          Authorization: `Bearer ${serviceKey}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          account: user.id,
          session_uuid: session,
          operation,
          args,
        }),
        signal: AbortSignal.timeout(10000),
      });
      const data = await response.json();
      if (!response.ok) {
        if (data.code === "42501") throw new RequestError("forbidden", 403);
        if (data.code?.startsWith("22") || data.code?.startsWith("23")) {
          throw new RequestError("invalid_request", 400);
        }
        console.error("Designer email database error", data.code);
        throw new RequestError("unavailable", 503);
      }
      return data;
    };

    const mailAction = mailActions.get(action);
    const token = mailAction
      ? Array.from(
        crypto.getRandomValues(new Uint8Array(32)),
        (byte) => byte.toString(16).padStart(2, "0"),
      ).join("")
      : body.token;
    if (token !== undefined) {
      if (typeof token !== "string" || !/^[0-9a-f]{64}$/.test(token)) {
        return json({ error: "invalid_link" }, 400);
      }
      const digest = await crypto.subtle.digest(
        "SHA-256",
        new TextEncoder().encode(token),
      );
      args.token_hash = Array.from(
        new Uint8Array(digest),
        (byte) => byte.toString(16).padStart(2, "0"),
      ).join("");
    }

    let result;
    if (action === "change_request") {
      if (
        typeof body.password !== "string" || body.password.length === 0 ||
        !user.email
      ) {
        return json({ error: "password" }, 400);
      }
      const check = await rpc("change_password_check", {});
      if (!check?.allowed) return json({ error: "rate_limit" }, 429);
      const passwordResponse = await authRequest(
        "token?grant_type=password",
        `Bearer ${anonKey}`,
        {
          email: user.email,
          password: body.password,
        },
      );
      if (passwordResponse.status === 429) {
        return json({ error: "rate_limit" }, 429);
      }
      if (!passwordResponse.ok) return json({ error: "password" }, 403);
      const credential = await passwordResponse.json();
      const credentialAuthorization = `Bearer ${credential.access_token}`;
      try {
        if (credential.user.id !== user.id) {
          return json({ error: "sign_in" }, 401);
        }
        args.password_session = sessionId(credentialAuthorization);
        result = await rpc(action, args);
      } finally {
        try {
          const logout = await authRequest(
            "logout?scope=local",
            credentialAuthorization,
            {},
          );
          if (!logout.ok) {
            console.error("Could not close the password check session");
          }
          await logout.body?.cancel();
        } catch {
          console.error("Could not close the password check session");
        }
      }
    } else {
      result = await rpc(action, args);
    }

    if (result === null) return json({ error: "invalid_link" }, 404);
    if (result.limited) return json({ error: "rate_limit" }, 429);
    if (action === "change_confirm" && result.new_email) {
      const updated = await authRequest(
        `admin/users/${user.id}`,
        `Bearer ${serviceKey}`,
        {
          email: result.new_email,
          email_confirm: true,
        },
        true,
      );
      await updated.body?.cancel();
      if (!updated.ok) return json({ error: "email_change_failed" }, 422);
      return json({ changed: true });
    }
    if (mailAction) {
      if (result.to) {
        try {
          await sendMail(result.to, mailAction, token, result.locale);
        } catch (error) {
          const code = error instanceof Error && "code" in error
            ? error.code
            : undefined;
          console.error("Designer email delivery failed", mailAction, code);
          if (mailAction === "invite") {
            await rpc("invite_delivery_failed", { ...args, id: result.id });
          } else {
            return json({ error: "delivery_failed" }, 503);
          }
        }
      }
      return json({ requested: true });
    }
    return json(result);
  } catch (error) {
    if (error instanceof RequestError) {
      return json({ error: error.code }, error.status);
    }
    console.error("Designer email request failed");
    return json({ error: "unavailable" }, 503);
  }
});
