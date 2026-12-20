import { env, exports } from "cloudflare:workers";
import { afterEach, expect, it, vi } from "vitest";
import { mockMistral } from "./mistral";

const post = (path: string, body: object) => exports.default.fetch("https://api/guest/" + path, {
  method: "POST", body: JSON.stringify(body),
});
const request = { today: "2026-12-19", inventory: [] };
afterEach(() => vi.unstubAllGlobals());

it("offers guest chat and reviewable fridge observations without an account", async () => {
  const mock = vi.fn();
  mockMistral(mock);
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
  mockMistral(mock);
  await env.DB.prepare("INSERT OR REPLACE INTO guest_usage VALUES (1,date('now'),249)").run();
  expect((await post("assistant", {})).status).toBe(400);
  expect((await post("scans", {})).status).toBe(429);
  await env.DB.prepare("UPDATE guest_usage SET day = '2000-01-01'").run();
  expect((await post("scans", {})).status).toBe(400);
  expect(mock).not.toHaveBeenCalled();
});
