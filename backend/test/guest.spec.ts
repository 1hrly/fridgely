import { env, exports } from "cloudflare:workers";
import { afterEach, expect, it, vi } from "vitest";
import { mockGrok } from "./grok";

const post = (path: string, body: object) => exports.default.fetch("https://api/guest/" + path, {
  method: "POST", headers: { "CF-Connecting-IP": path === "tour" ? "192.0.2.2" : "192.0.2.1" }, body: JSON.stringify(body),
});
const request = { today: "2026-12-19", inventory: [] };
afterEach(() => vi.unstubAllGlobals());

it("offers guest chat and reviewable fridge observations without an account", async () => {
  const mock = vi.fn();
  mockGrok(mock);
  const reply = (data: object) => Response.json({ choices: [{ message: { content: JSON.stringify(data) } }] });
  mock.mockImplementationOnce(() => reply({ message: "Hello!" }));
  expect((await post("assistant", { ...request, message: "Hi" })).status).toBe(200);
  const detection = { scene: "door_bin", groceries: [
    { name: "Milk", category: "Dairy", expiry: "", count: 1, box: null, ripe: null },
  ] };
  detection.groceries.unshift({ ...detection.groceries[0], name: "food in plastic container" });
  mock.mockImplementationOnce(() => Response.json({ choices: [{ message: { content: [
    { type: "thinking" }, { type: "text", text: JSON.stringify(detection) },
  ] } }] }));
  mock.mockImplementationOnce(() => reply(detection));
  const scan = await post("scans", { ...request, photo: "/9j/2Q==", includeBounds: true, includeRipeness: true, checkFridge: true });
  expect(await scan.json()).toMatchObject({ fridgeDetected: true, changes: [{ index: -1, item: { name: "Milk" } }] });
  expect(mock).toHaveBeenCalledTimes(3);
});

it("keeps saved data out of the guest router", async () => {
  for (const path of ["events", "household", "me", "items", "recipes"]) {
    expect((await post(path, {})).status).toBe(404);
    expect((await exports.default.fetch("https://api/guest/" + path)).status).toBe(404);
  }
  expect((await exports.default.fetch("https://api/v1/scans", { method: "POST" })).status).toBe(401);
});

it("enforces the shared cap before any AI request and rolls it over on the next UTC day", async () => {
  const mock = vi.fn();
  mockGrok(mock);
  await env.DB.prepare("INSERT OR REPLACE INTO guest_usage VALUES (1,date('now'),249)").run();
  expect((await post("assistant", {})).status).toBe(400);
  expect((await post("scans", {})).status).toBe(429);
  await env.DB.prepare("UPDATE guest_usage SET day = '2000-01-01'").run();
  expect((await post("scans", {})).status).toBe(400);
  expect(mock).not.toHaveBeenCalled();
});

it("generates fresh moderated tour options without receiving personal answers", async () => {
  const mock = vi.fn().mockImplementation((_url, init) => {
    const body = JSON.parse(init.body);
    expect(_url).toBe("https://api.x.ai/v1/chat/completions");
    expect(body.model).toBe("grok-4.20-0309-non-reasoning");
    const options = JSON.parse(body.messages[1].content);
    const lines = Object.fromEntries(Object.keys(options).map(key => [key, ["New idea?", "Another one?"]]));
    if (options.vegan) {
      lines.vegan = ["Oat latte?", "Here is something very long that will wrap"];
      lines.vegetarian = ["A B C D E", "Two\nlines"];
    }
    return Response.json({ choices: [{ message: { content: JSON.stringify(lines) } }] });
  });
  mockGrok(mock);
  for (const body of [{ group: "meals" }, { group: "meals", consent: 1, name: "private" }, { group: "vegan", consent: 1 }]) {
    expect((await post("tour", body)).status).toBe(400);
  }
  expect(mock).not.toHaveBeenCalled();
  for (const group of ["meals", "meals", "cooking", "profile", "routine"]) {
    const response = await post("tour", { group, consent: 1 });
    expect(response.headers.get("Cache-Control")).toContain("no-store");
    expect(response.status).toBe(200);
    if (group === "meals") expect(await response.json()).toMatchObject({ replies: { vegan: ["Oat latte?"], vegetarian: [] } });
  }
  expect(mock).toHaveBeenCalledTimes(5);
});

it("withholds unsafe or malformed tour replies", async () => {
  const mock = vi.fn().mockImplementation((_url, init) => {
    const options = JSON.parse(JSON.parse(init.body).messages[1].content);
    const lines = Object.fromEntries(Object.keys(options).map(key => [key, ["Guaranteed safe!", "A second line"]]));
    return Response.json({ choices: [{ message: { content: JSON.stringify(lines) } }] });
  });
  mockGrok(mock);
  const body = { group: "profile", consent: 1 };
  expect((await post("tour", body)).status).toBe(403);
  mock.mockImplementationOnce(() => Response.json({ choices: [{ message: { content: "{}" } }] }));
  expect((await post("tour", body)).status).toBe(502);
});
