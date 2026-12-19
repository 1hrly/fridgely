import { env, exports } from "cloudflare:workers";
import { describe, expect, it } from "vitest";
import { issueSession } from "../src/routes/auth";

async function request(sub: string, data?: object, scope: "household" | "assistant" = "household", path = "household") {
  const token = await issueSession(env, sub, scope);
  return exports.default.fetch(`https://api/v1/${path}`, {
    method: data ? "POST" : "GET", headers: { Authorization: `Bearer ${token}` },
    body: data ? JSON.stringify(data) : undefined,
  });
}

async function state(sub: string) {
  return (await request(sub)).json<{
    members: { id: string; nickname: string; shoppingUntil: number | null; me: number }[];
    entries: { label: string; id: string }[];
  }>();
}

async function create(sub: string) {
  expect((await request(sub, { action: "create", nickname: "Chef" })).status).toBe(200);
}

async function invite(sub: string) {
  return (await (await request(sub, { action: "invite" })).json<{ code: string }>()).code;
}

describe("shared kitchen", () => {
  it("requires terms and rejects objectionable public fields without sending them to AI", async () => {
    expect((await exports.default.fetch("https://api/auth/apple", {
      method: "POST", body: JSON.stringify({ scope: "household", identity_token: "invalid" }),
    })).status).toBe(403);
    expect((await request("guest", { action: "create", nickname: "kill yourself" })).status).toBe(403);
    await create("labels");
    expect((await request("labels", { action: "buy", label: "https://example.com" })).status).toBe(403);
    expect((await request("labels", { action: "buy", label: "Cr\u00e8me fra\u00eeche 15%" })).status).toBe(200);
  });

  it("binds reports to visible content and hides members, posts and shopping requests in both directions", async () => {
    await create("viewer");
    await create("outside");
    await request("peer", { action: "join", nickname: "Guest", code: await invite("viewer") });
    await request("peer", { action: "buy", label: "Grapes" });
    await request("viewer", { action: "claim", label: "Cheese", until: Math.floor(Date.now() / 1000) + 120 });
    await request("peer", { action: "shopping", active: true });
    const before = await state("viewer");
    const person = before.members.find((m) => !m.me)!.id;
    const entry = before.entries.find((e) => e.label === "Grapes")!.id;
    const report = { action: "report", kind: "entry", id: entry };
    const block = { action: "block", id: person };
    expect((await request("outside", report)).status).toBe(409);
    expect((await request("outside", block)).status).toBe(409);
    expect((await request("viewer", report)).status).toBe(200);
    expect((await request("viewer", { ...report, kind: "member", id: person })).status).toBe(200);
    expect(await env.DB.prepare("SELECT content, subject FROM review_inbox WHERE kind='entry'").first())
      .toEqual({ content: "Grapes", subject: "peer" });
    expect((await request("viewer", block)).status).toBe(200);
    for (const sub of ["viewer", "peer"]) {
      const after = await state(sub);
      expect(after.members).toHaveLength(1);
      expect(after.entries.map((e) => e.label)).toEqual([sub === "viewer" ? "Cheese" : "Grapes"]);
    }
    expect((await request("viewer", { action: "remove", id: entry })).status).toBe(409);
    expect((await request("viewer", { action: "buy", label: "Milk", shopper: person })).status).toBe(409);
    await request("peer", { action: "leave" });
    expect((await request("peer", { action: "join", nickname: "New", code: await invite("viewer") })).status).toBe(409);
  });

  it("keeps assistant, household and personal inventory access separate", async () => {
    expect((await request("one", undefined, "assistant")).status).toBe(403);
    expect((await request("one", undefined, "household", "items")).status).toBe(403);
    expect((await request("one", {}, "household", "scans")).status).toBe(403);
    expect((await request("one", { action: "buy", label: "Eggs" })).status).toBe(409);
    expect((await request("one", { action: "create", nickname: "A", inventory: [] })).status).toBe(400);
  });

  it("rotates, expires and atomically consumes invitations", async () => {
    await create("host");
    const join = (user: string, code: string) => request(user, { action: "join", nickname: "Guest", code });
    const revoked = await invite("host");
    const expired = await invite("host");
    expect((await join("guest", revoked)).status).toBe(409);
    await env.DB.prepare("UPDATE household_members SET invite_until = 0 WHERE user_id = 'host'").run();
    expect((await join("guest", expired)).status).toBe(409);
    const current = await invite("host");
    expect((await join("host", current)).status).toBe(409);
    const responses = await Promise.all([join("guest", current), join("second", current)]);
    expect(responses.map((r) => r.status).sort()).toEqual([200, 409]);
    const response = await request("host");
    expect(response.headers.get("Cache-Control")).toContain("no-store");
    const json = await response.text();
    expect(json).not.toContain("host");
    expect(json).not.toContain("invite");
    expect((await state("host")).members).toHaveLength(2);
  });

  it("shares a list and time-limited presence, never another home's data or claim controls", async () => {
    await create("alice");
    await create("other");
    await request("bob", { action: "join", nickname: "B", code: await invite("alice") });
    await request("alice", { action: "shopping", active: true });
    await request("bob", { action: "buy", label: "Eggs" });
    expect((await request("alice", { action: "buy", label: "  eggs " })).status).toBe(409);
    const claim = { action: "claim", label: "Soup", until: Math.floor(Date.now() / 1000) + 600 };
    expect((await request("bob", { ...claim, until: 1 })).status).toBe(400);
    expect((await request("bob", claim)).status).toBe(200);
    expect((await request("alice", claim)).status).toBe(409);
    const { entries, members } = await state("bob");
    expect(entries.map((e) => e.label)).toEqual(["Eggs", "Soup"]);
    expect(members.find((m) => !m.me)?.shoppingUntil).toBeGreaterThan(Date.now() / 1000);
    expect((await state("other")).entries).toEqual([]);
    const remove = (sub: string, id: string) => request(sub, { action: "remove", id });
    expect((await remove("other", entries[0].id)).status).toBe(409);
    expect((await remove("alice", entries[1].id)).status).toBe(409);
    expect((await remove("alice", entries[0].id)).status).toBe(200);
    await request("bob", { action: "leave" });
    expect((await state("alice")).entries).toEqual([]);
    expect((await state("bob")).members).toEqual([]);
    await request("alice", { action: "buy", label: "Milk" });
    await request("alice", { action: "leave" });
    expect(await env.DB.prepare("SELECT id FROM household_entries WHERE label = 'Milk'").first()).toBeNull();
  });

  it("accepts lock-screen requests only for a current shopper in the same kitchen", async () => {
    await create("shopper");
    await create("unrelated");
    await request("partner", { action: "join", nickname: "Pat", code: await invite("shopper") });
    const shopper = (await state("shopper")).members.find((m) => m.me)?.id;
    const requestMilk = { action: "buy", label: "Milk", shopper };
    await request("shopper", { action: "shopping", active: true });
    expect((await request("unrelated", requestMilk)).status).toBe(409);
    expect((await request("partner", requestMilk)).status).toBe(200);
    await request("shopper", { action: "shopping", active: false });
    expect((await request("partner", { ...requestMilk, label: "Eggs" })).status).toBe(409);
    expect((await state("shopper")).entries.map((entry) => entry.label)).toEqual(["Milk"]);
  });
});
