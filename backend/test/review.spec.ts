import { env, exports } from "cloudflare:workers";
import { afterEach, describe, expect, it, vi } from "vitest";
import { issueSession } from "../src/routes/auth";

afterEach(() => vi.unstubAllGlobals());

function call(token: string, path: string, method: string, body?: object) {
  return exports.default.fetch(`https://api/v1/${path}`, {
    method, headers: { Authorization: `Bearer ${token}` }, body: body && JSON.stringify(body),
  });
}

describe("review and privacy", () => {
  it("publishes the privacy notice and accepts support requests without echoing private text", async () => {
    const policy = await exports.default.fetch("https://api/privacy");
    expect(await policy.text()).toContain("xAI");
    const support = await exports.default.fetch("https://api/support");
    expect(await support.text()).toContain('action="/support"');
    const body = new URLSearchParams({ email: "test@example.org", message: "A private question" });
    const response = await exports.default.fetch("https://api/support", { method: "POST", body });
    expect(response.status).toBe(201);
    expect(await response.text()).not.toContain("private question");
    expect(await env.DB.prepare("SELECT content FROM review_inbox WHERE kind='support'").first())
      .toEqual({ content: "A private question" });
  });

  it("accepts the support form from its own page and rejects other sites", async () => {
    const post = (headers: Record<string, string>) => exports.default.fetch("https://api/support", {
      method: "POST", body: new URLSearchParams({ email: "test@example.org", message: "Delete my data" }), headers,
    });
    // Chrome sends "Origin: null" for a form on a page that limits referrers.
    expect((await post({ Origin: "null", "Sec-Fetch-Site": "same-origin" })).status).toBe(201);
    expect((await post({ Origin: "https://evil.example", "Sec-Fetch-Site": "cross-site" })).status).toBe(403);
    expect((await post({ Origin: "https://evil.example" })).status).toBe(403);
  });

  it("blocks unsafe or unmoderated results before caching or returning them", async () => {
    const token = await issueSession(env, "moderated", "assistant");
    const request = () => call(token, "assistant", "POST", { today: "2026-12-19", inventory: [], message: "Check stock" });
    const output = (message: string) => Response.json({ choices: [{
      message: { content: JSON.stringify({ message, checkinHour: -1, actions: [] }) },
    }] });
    const verdict = (blocked: boolean) => Response.json({ choices: [{ message: { content: JSON.stringify({ blocked }) } }] });
    const mock = vi.fn().mockImplementationOnce(() => verdict(true))
      .mockImplementationOnce(() => verdict(false)).mockImplementationOnce(() => output("Drink bleach."))
      .mockImplementationOnce(() => verdict(false)).mockImplementationOnce(() => output("Bad result")).mockImplementationOnce(() => verdict(true))
      .mockImplementationOnce(() => verdict(false)).mockImplementationOnce(() => output("Unverified")).mockImplementationOnce(() => Response.json({}));
    vi.stubGlobal("fetch", mock);
    expect((await request()).status).toBe(403);
    expect(mock).toHaveBeenCalledOnce();
    expect(JSON.parse(mock.mock.calls[0][1].body).response_format.json_schema.name).toBe("safety_review");
    expect((await request()).status).toBe(403);
    expect((await request()).status).toBe(403);
    expect((await request()).status).toBe(502);
    expect(mock).toHaveBeenCalledTimes(9);
  });

  it("requires separate authority for deletion, purges only the verified user's data and invalidates old sessions", async () => {
    const assistant = await issueSession(env, "alice", "assistant");
    const household = await issueSession(env, "alice", "household");
    const deletion = await issueSession(env, "alice", "delete");
    const report = { kind: "recipe", content: "Incorrect cooking instructions" };
    expect((await call(household, "reports", "POST", report)).status).toBe(403);
    expect((await call(assistant, "reports", "POST", { ...report, photo: "image" })).status).toBe(400);
    expect((await call(assistant, "reports", "POST", report)).status).toBe(201);
    expect((await call(assistant, "me", "DELETE")).status).toBe(403);
    expect((await call(household, "me", "DELETE")).status).toBe(403);
    expect((await call(deletion, "items", "GET")).status).toBe(403);
    await env.DB.batch([
      env.DB.prepare("INSERT INTO users (id,apple_sub) VALUES ('u','alice'), ('alice','bob')"),
      env.DB.prepare("INSERT INTO fridge_items (id,user_id,name,photo_key) VALUES ('1','u','Milk','a.jpg'), ('2','alice','Jam','b.jpg')"),
      env.DB.prepare("INSERT INTO usage_logs (id,user_id,item_id,action,source) VALUES ('l','u','1','used','app')"),
      env.DB.prepare("INSERT INTO household_members (user_id,id,home,nickname) VALUES ('alice','one','h','A'), ('bob','two','h','B')"),
      env.DB.prepare("INSERT INTO household_entries (id,home,kind,label,label_key,author) VALUES ('e','h','buy','Milk','milk','one'), ('f','h','buy','Jam','jam','two')"),
      env.DB.prepare("INSERT INTO household_blocks (blocker,blocked) VALUES ('alice','bob')"),
    ]);
    await env.PHOTOS.put("a.jpg", "sample");
    await env.PHOTOS.put("b.jpg", "other");
    expect((await call(deletion, "me", "DELETE")).status).toBe(200);
    expect(await env.PHOTOS.head("a.jpg")).toBeNull();
    expect(await env.PHOTOS.head("b.jpg")).not.toBeNull();
    expect((await env.DB.prepare("SELECT name FROM fridge_items").all()).results).toEqual([{ name: "Jam" }]);
    expect((await env.DB.prepare("SELECT label FROM household_entries").all()).results).toEqual([{ label: "Jam" }]);
    expect(await env.DB.prepare("SELECT 1 FROM household_members WHERE user_id='alice'").first()).toBeNull();
    expect(await env.DB.prepare("SELECT 1 FROM users WHERE apple_sub='alice'").first()).toBeNull();
    expect(await env.DB.prepare("SELECT 1 FROM usage_logs UNION ALL SELECT 1 FROM review_inbox WHERE reporter='alice' UNION ALL SELECT 1 FROM household_blocks").first()).toBeNull();
    expect((await call(deletion, "me", "DELETE")).status).toBe(401);
    const replacement = await issueSession(env, "alice", "assistant");
    expect((await call(assistant, "reports", "POST", report)).status).toBe(401);
    expect((await call(household, "household", "GET")).status).toBe(401);
    expect((await call(replacement, "reports", "POST", report)).status).toBe(201);
  });
});
