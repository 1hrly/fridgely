import { env, exports } from "cloudflare:workers";
import { beforeEach, describe, expect, it } from "vitest";
import { measure, nutrition } from "../src/lib/catalog";
import { issueSession } from "../src/routes/auth";
import { runCheckins } from "../src/scheduler";

const at = new Date("2026-12-18T18:00:00Z");
const timestamp = at.getTime() / 1000;
function stock(id: string) {
  return {
    id: crypto.randomUUID(), groupId: crypto.randomUUID(), timestamp, kind: "SCAN_IN",
    deltaQtyBase: 500, consumedBase: 0, wastedBase: 0,
    batch: {
      id, catalogId: "milk_whole", name: "Milk", unit: "ml", initialQtyBase: 500, remainingQtyBase: 500,
      addedAt: timestamp, zoneEnteredAt: timestamp, zone: "fridge", visualRipenessScore: 0,
    },
  };
}

let owner: string;
async function request(path: string, data?: object[], sub = "apple-a", scope: "inventory" | "assistant" = "inventory") {
  const token = await issueSession(env, sub + owner, scope);
  return exports.default.fetch(`http://api/v1/${path}`, {
    headers: { Authorization: `Bearer ${token}` },
    ...(data && { method: "POST", body: JSON.stringify({ events: data }) }),
  });
}

beforeEach(async () => {
  owner = crypto.randomUUID();
  await env.DB.prepare(`INSERT INTO users (id, apple_sub, apns_token)
    VALUES (?,?, 'token'), (?,?,NULL)`).bind(owner, "apple-a" + owner, crypto.randomUUID(), "apple-b" + owner).run();
});

describe("kitchen ledger", () => {
  it("replays a retried commit once, without rolling a newer revision back", async () => {
    const first = stock("m");
    const cooked = {
      ...first, id: crypto.randomUUID(), previousId: first.id, groupId: crypto.randomUUID(), kind: "RECIPE_COOKED",
      consumedBase: 240, deltaQtyBase: -240, batch: { ...first.batch, remainingQtyBase: 260 },
    };
    expect((await request("events/batch", [first, cooked])).status).toBe(200);
    expect((await request("events/batch", [first])).status).toBe(200);
    const page = await (await request("events")).json<{ events: object[]; cursor: number }>();
    expect(page.events).toEqual([first, cooked]);
    expect(await (await request(`events?after=${page.cursor}`)).json()).toMatchObject({ events: [], more: false });
    expect(await (await request("items")).json()).toMatchObject({ items: [{ quantity: 260, unit: "ml" }] });
    expect((await request("events/batch", [{ ...first, timestamp: timestamp + 1 }])).status).toBe(409);
    expect((await request("events/batch", [stock("other"), { ...cooked, id: crypto.randomUUID() }])).status).toBe(409);
    expect(await env.DB.prepare("SELECT count(*) FROM fridge_items WHERE user_id=?").bind(owner).first("count(*)")).toBe(1);
    expect(await env.DB.prepare("SELECT count(*) FROM stock_ledger_events WHERE user_id=?").bind(owner).first("count(*)")).toBe(2);
  });

  it("isolates accounts, rejects invalid measurements and never grants an assistant inventory access", async () => {
    const first = stock("private");
    expect((await request("events/batch", [first], "apple-a", "assistant")).status).toBe(403);
    expect((await request("events", undefined, "apple-a", "assistant")).status).toBe(403);
    expect((await request("events/batch", [first])).status).toBe(200);
    expect((await request("events/batch", [first], "apple-b")).status).toBe(409);
    expect(await (await request("events", undefined, "apple-b")).json()).toMatchObject({ events: [] });
    for (const bad of [{ unit: "pcs" }, { visualRipenessScore: 1.1 }, { remainingQtyBase: -1 }, { owner: "two" }]) {
      expect((await request("events/batch", [{ ...first, batch: { ...first.batch, ...bad } }])).status).toBe(400);
    }
    expect((await request("events/batch", [{ ...stock("x"), deltaQtyBase: 42 }])).status).toBe(409);
    expect((await request("events/batch", [{ ...first, rescued: 99 }])).status).toBe(400);
  });

  it("derives estimates from the same inputs as Swift and skips frozen and depleted stock at cron time", async () => {
    const first = stock("expires");
    first.batch.zoneEnteredAt -= 48 * 3600;
    first.batch.addedAt = first.batch.zoneEnteredAt;
    first.batch.visualRipenessScore = 0.5;
    const opened = {
      ...first, id: crypto.randomUUID(), previousId: first.id, kind: "OPENED", deltaQtyBase: 0,
      batch: { ...first.batch, openedAt: timestamp },
    };
    expect((await request("events/batch", [first, opened])).status).toBe(200);
    expect(await (await request("items")).json()).toMatchObject({ items: [{ expires_at: timestamp + 33 * 3600 }] });
    expect(await runCheckins(env, at)).toBe(1);
    const frozen = {
      ...opened, id: crypto.randomUUID(), previousId: opened.id, kind: "MOVED_ZONE",
      batch: { ...opened.batch, zone: "freezer", zoneEnteredAt: timestamp, labelExpiryDate: timestamp + 600 },
    };
    expect((await request("events/batch", [frozen])).status).toBe(200);
    expect(await (await request("items")).json()).toMatchObject({ items: [{ expires_at: timestamp + 600 }] });
    expect(await runCheckins(env, at)).toBe(0);
    const gone = {
      ...frozen, id: crypto.randomUUID(), previousId: frozen.id, kind: "MARKED_SPOILED", deltaQtyBase: -500, wastedBase: 500,
      batch: { ...frozen.batch, remainingQtyBase: 0 },
    };
    expect((await request("events/batch", [gone])).status).toBe(200);
    expect(await (await request("items")).json()).toEqual({ items: [] });
    expect(await env.DB.prepare("SELECT status FROM fridge_items WHERE user_id=?").bind(owner).first("status")).toBe("tossed");
    expect(await runCheckins(env, at)).toBe(0);
  });

  it("does not confuse a package with a known mass, or a cup of leaves with a cup of milk", () => {
    expect(measure("milk", "cup").factor).toBe(240);
    expect(measure("spinach", "cup").factor).toBe(30);
    expect(measure("Spinach", "bag").entry).toBeUndefined();
    expect(nutrition([{ name: "Eggs", quantity: 2, unit: "" }, { name: "Spinach", quantity: 120, unit: "g" },
      { name: "Paneer", quantity: 100, unit: "g" }]).protein).toBe(34);
  });

  it("checks slow-use stock before the expiry window and ignores compensated consumption", async () => {
    const first = stock("slow");
    first.timestamp -= 2 * 86400;
    first.batch.addedAt = first.timestamp;
    first.batch.zoneEnteredAt = first.timestamp;
    const meal = {
      ...first, id: crypto.randomUUID(), groupId: crypto.randomUUID(), previousId: first.id, timestamp,
      kind: "PLATE_LOGGED", consumedBase: 100, deltaQtyBase: -100, batch: { ...first.batch, remainingQtyBase: 400 },
    };
    expect((await request("events/batch", [first, meal])).status).toBe(200);
    // Empty in eight days at 50 ml/day, but only seven days until expiry.
    expect(await runCheckins(env, at)).toBe(1);
    const undo = { ...first, id: crypto.randomUUID(), groupId: meal.groupId, previousId: meal.id, kind: "UNDO", timestamp,
      deltaQtyBase: 100 };
    expect((await request("events/batch", [undo])).status).toBe(200);
    expect(await runCheckins(env, at)).toBe(0);
  });
});
