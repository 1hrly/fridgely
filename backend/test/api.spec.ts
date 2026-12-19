import { env, exports } from "cloudflare:workers";
import { auth } from "../src/routes/auth";
import { sign } from "hono/jwt";
import { describe, expect, it } from "vitest";
import { localHour, runCheckins } from "../src/scheduler";

const authHeader = async (sub: string) => ({
  Authorization: `Bearer ${await sign({ sub }, env.JWT_SECRET, "HS256")}`,
});

describe("api", () => {
  it("disables tester pairing without a configured secret", async () => {
    const response = await auth.request("/preview", {
      method: "POST", body: JSON.stringify({ code: "a".repeat(64) }),
    }, { ...env, PREVIEW_ACCESS_CODE: undefined });
    expect(response.status).toBe(404);
  });

  it("requires the preview code and issues only assistant access", async () => {
    const login = (code: string) => exports.default.fetch("http://api/auth/preview", {
      method: "POST", body: JSON.stringify({ code, scope: "inventory" }),
    });
    expect((await login("b".repeat(64))).status).toBe(401);
    const response = await login("a".repeat(64));
    expect(response.status).toBe(200);
    const { token } = await response.json<{ token: string }>();
    const headers = { Authorization: "Bearer " + token };
    expect((await exports.default.fetch("http://api/v1/items", { headers })).status).toBe(403);
    for (const path of ["assistant", "recipes/optimize", "scans"]) {
      const result = await exports.default.fetch("http://api/v1/" + path, { method: "POST", headers, body: "{}" });
      expect(result.status).toBe(400);
    }
  });

  it("serves health without auth", async () => {
    const res = await exports.default.fetch("http://api/health");
    expect(await res.json()).toEqual({ ok: true });
  });

  it("rejects missing and invalid tokens", async () => {
    expect((await exports.default.fetch("http://api/v1/items")).status).toBe(401);
    const res = await exports.default.fetch("http://api/v1/items", { headers: { Authorization: "Bearer nope" } });
    expect(res.status).toBe(401);
  });

  it("lists only the caller's active items", async () => {
    await env.DB.batch([
      env.DB.prepare("INSERT INTO users (id, apple_sub) VALUES ('u1', 'a1'), ('u2', 'a2')"),
      env.DB.prepare(
        "INSERT INTO fridge_items (id, user_id, name, status) VALUES ('i1', 'u1', 'milk', 'active'), ('i2', 'u1', 'eggs', 'used'), ('i3', 'u2', 'kale', 'active')",
      ),
    ]);
    const res = await exports.default.fetch("http://api/v1/items", { headers: await authHeader("u1") });
    const body = await res.json<{ items: { id: string }[] }>();
    expect(body.items.map((i) => i.id)).toEqual(["i1"]);
  });

  it("returns 501 for unimplemented routes", async () => {
    const res = await exports.default.fetch("http://api/v1/items", { method: "POST", headers: await authHeader("u1") });
    expect(res.status).toBe(501);
  });
});

describe("scheduler", () => {
  it("computes local hour across timezones", () => {
    const at = new Date("2026-12-18T23:30:00Z");
    expect(localHour("UTC", at)).toBe(23);
    expect(localHour("America/Los_Angeles", at)).toBe(15);
    expect(localHour("Asia/Kolkata", at)).toBe(5);
  });

  it("prompts only users at their check-in hour with expiring items", async () => {
    const at = new Date("2026-12-18T18:00:00Z");
    const soon = Math.floor(at.getTime() / 1000) + 3600;
    await env.DB.batch([
      env.DB.prepare(
        "INSERT INTO users (id, apple_sub, timezone, checkin_hour, apns_token) VALUES ('s1', 'sa1', 'UTC', 18, 't'), ('s2', 'sa2', 'UTC', 9, 't'), ('s3', 'sa3', 'UTC', 18, 't')",
      ),
      env.DB.prepare(
        "INSERT INTO fridge_items (id, user_id, name, expires_at) VALUES ('e1', 's1', 'milk', ?1), ('e2', 's2', 'eggs', ?1)",
      ).bind(soon),
    ]);
    expect(await runCheckins(env, at)).toBe(1);
  });
});
