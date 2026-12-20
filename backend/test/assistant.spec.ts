import { env, exports } from "cloudflare:workers";
import { afterEach, describe, expect, it, vi } from "vitest";
import { lookalike } from "../src/lib/grocery";
import { applyPlan, expiryHint, plan } from "../src/lib/inventory";
import { issueSession } from "../src/routes/auth";
import { mockMistral } from "./mistral";

const eggs = { name: "Eggs", category: "Dairy", quantity: 6, unit: "", expiry: "2026-12-20" };
const add = { ...eggs, operation: "add", target: -1 };
const use = { ...add, operation: "use", quantity: 2, expiry: "" };
const output = { message: "Eggs expire tomorrow.", checkinHour: -1, actions: [add, use] };
const request = { today: "2026-12-19", inventory: [], message: "Bought six eggs. Used two. They expire tomorrow." };
const profile = {
  firstName: "Ari", age: 28, gender: "nonBinary", checkinHour: 18, checkinMinutes: 1065,
  smartTiming: true, remindersEnabled: true, recipeAlerts: false, freshness: "Strict",
  kitchen: {
    people: 2, goal: "Budget-friendly", diet: "Vegetarian", avoid: ["Peanuts"], equipment: ["Stovetop"],
    pantry: ["Salt"], confident: false, energy: "My routine", weekend: true,
    likes: ["quick meals"], dislikes: [], rescue: [0], required: [], usualAmounts: [{ index: 0, quantity: 2 }],
  },
};

async function post(path: string, body: object, sub = "assistant-test") {
  const token = await issueSession(env, sub, "assistant");
  return exports.default.fetch(`http://api/v1/${path}`, {
    method: "POST", headers: { Authorization: `Bearer ${token}` }, body: JSON.stringify(body),
  });
}

afterEach(() => vi.unstubAllGlobals());

describe("fridge assistant", () => {
  const portion = { index: 1, name: "Eggs", quantity: 2, unit: "" };
  const plate = {
    detected: true, title: "Omelet", ingredients: [portion],
  };
  const photo = {
    today: request.today, inventory: [{ name: "Milk", expiry: "2026-12-01" }, eggs],
    purpose: "plate", photo: "/9j/2Q==",
  };
  const recognized = (data: object) => Response.json({ choices: [{ message: { content: JSON.stringify(data) } }] });

  it("normalizes an explicit cup before subtracting and records the actual quantity in stock units", () => {
    const stock = [{ name: "Milk", quantity: 500, unit: "ml" }];
    const action = { ...use, name: "Milk", target: 0, quantity: 1, unit: "cup" };
    expect(applyPlan(stock, plan.parse({ ...output, actions: [action] }), false, undefined, true)).toMatchObject({
      changes: [{ item: { quantity: 260, unit: "ml" }, activity: [{ kind: "use", quantity: 240 }] }],
    });
  });

  it("checks the fridge independently of new items and discards observations outside it", async () => {
    const mock = vi.fn();
    mockMistral(mock);
    const scan = { today: request.today, inventory: [], photo: "/9j/2Q==", includeBounds: true, includeRipeness: true };
    const actions = [{ ...add, bounds: null, visualRipenessScore: null }];
    const groceries = [{ name: "Eggs", category: "Dairy", count: 6, expiry: eggs.expiry, box: null, ripe: null }];
    for (const data of [{ ...output, actions }, { groceries, scene: "other" }, { groceries, scene: "shelves" },
                        { groceries, scene: "shelves" }, { groceries: [], scene: "drawer" }]) {
      mock.mockImplementationOnce(() => recognized(data));
      if ("scene" in data) mock.mockImplementationOnce(() => recognized(data));
    }
    const check = { ...scan, checkFridge: true };
    expect((await post("scans", scan, "fridge")).status).toBe(200);
    expect(await (await post("scans", check, "fridge")).json()).toMatchObject({ fridgeDetected: false, changes: [] });
    const fresh = { ...check, photo: "/9j/AA==" };
    expect(await (await post("scans", fresh, "fridge")).json()).toMatchObject({
      fridgeDetected: true, changes: [{ item: { name: "Eggs" } }],
    });
    expect(JSON.parse(mock.mock.calls[3][1].body)).toMatchObject({ model: env.FRIDGE_MODEL, reasoning_effort: "none" });
    const counter = JSON.parse(mock.mock.calls[4][1].body);
    expect(counter.model).toBe(env.COUNT_MODEL);
    expect(counter).not.toHaveProperty("reasoning_effort");
    expect(await (await post("scans", { ...fresh, inventory: [eggs] }, "fridge")).json()).toMatchObject({
      fridgeDetected: true, changes: [], alreadyStocked: [{ index: 0 }],
      message: "Everything recognized is already on your list.",
    });
    const empty = await (await post("scans", { ...check, photo: "/9j/AQ==" }, "fridge")).json();
    expect(empty).toMatchObject({ fridgeDetected: true, changes: [] });
    expect(empty).not.toHaveProperty("alreadyStocked");
    expect(mock).toHaveBeenCalledTimes(9);
  });

  it("limits early checks to visible produce and never restocks a repeat", async () => {
    const mock = vi.fn();
    mockMistral(mock);
    const scan = { today: request.today, photo: "/9j/2Q==", includeBounds: true, includeRipeness: true,
      checkFridge: true, includeProduceChecks: true };
    const tomato = { name: "Tomato", category: "Produce", count: 4, expiry: "", box: null, ripe: null, concern: "trapped" };
    const stock = { name: "Tomatoes", category: "Produce", quantity: 2, expiry: eggs.expiry };
    const groceries = [tomato, { ...tomato, name: "Peaches", concern: "bruised" },
      { ...tomato, name: "Lettuce", concern: "crushed" }, { ...tomato, name: "Carrots", concern: "moisture" },
      { ...tomato, name: "Eggs", category: "Dairy" }, { ...tomato, name: "Grapes", concern: null }];
    mock.mockImplementation(() => recognized({ scene: "drawer", groceries }));
    const response = await post("scans", { ...scan, inventory: [stock] });
    const result = await response.json() as { changes: object[] };
    expect(result.changes).toMatchObject([
      { produceConcern: "bruised" }, { produceConcern: "crushed" }, { produceConcern: "moisture" },
      { item: { name: "Eggs" } }, { item: { name: "Grapes" } }, { index: 0, item: stock, produceConcern: "trapped" },
    ]);
    expect(result.changes[3]).not.toHaveProperty("produceConcern");
    expect(result.changes[4]).not.toHaveProperty("produceConcern");
    expect(result.changes[5]).not.toHaveProperty("activity");
    // The produce check already shows the tomatoes; they are not listed again as untouched stock.
    expect(result).not.toHaveProperty("alreadyStocked");
    expect(JSON.parse(mock.mock.calls[0][1].body).messages[0].content).toContain("wedged");
    mock.mockImplementation(() => recognized({ scene: "drawer", groceries: [tomato] }));
    expect(await (await post("scans", { ...scan, inventory: [stock, stock] })).json()).toMatchObject({ changes: [] });
    mock.mockImplementation(() => recognized({ scene: "drawer", groceries: [{ ...tomato, concern: "unsafe" }] }));
    expect((await post("scans", { ...scan, inventory: [] })).status).toBe(502);
  });

  it("returns visible counts and scales compact observations without inventing invalid markers", async () => {
    const mock = vi.fn();
    mockMistral(mock);
    const input = { today: request.today, inventory: [], photo: "/9j/2Q==", includeBounds: true, includeRipeness: true, checkFridge: true };
    const tomatoes = { name: "Tomatoes", category: "Produce", count: 4, expiry: "", box: [150, 400, 900, 970], ripe: 34 };
    const carton = { name: "Eggs", category: "Dairy", count: 10, expiry: "", box: [600, 600, 200, 400], ripe: null };
    mock.mockImplementationOnce(() => recognized({ scene: "shelves", groceries: [tomatoes, { ...carton, count: 12 }] }));
    mock.mockImplementationOnce(() => recognized({ scene: "shelves", groceries: [{ ...carton, name: "Egg" }] }));
    const result = await (await post("scans", input)).json();
    expect(result).toMatchObject({ changes: [
      { item: { name: "Tomatoes", quantity: 4, unit: null }, bounds: { left: 0.15, top: 0.4, right: 0.9, bottom: 0.97 }, visualRipenessScore: 0.34 },
      { item: { name: "Eggs", quantity: 10, unit: null }, alternateCount: 12 },
    ] });
    expect(result).not.toHaveProperty("changes.1.bounds");
    for (const count of [0, -1, 1.5]) {
      mock.mockImplementation(() => recognized({ scene: "shelves", groceries: [{ ...carton, count }] }));
      expect((await post("scans", input)).status).toBe(502);
    }
  });

  it("reads photos with xAI first, keeps the counter on Mistral and falls back when xAI fails", async () => {
    const calls: { url: string; body: { model: string; messages: { content: unknown }[] } & Record<string, unknown> }[] = [];
    const egg = { name: "Eggs", category: "Dairy", count: 10, expiry: "", box: [40, 37, 73, 49], ripe: null };
    let xai = () => recognized({ scene: "shelves", groceries: [egg] });
    mockMistral((url, init) => {
      calls.push({ url, body: JSON.parse(init.body as string) });
      return url.startsWith("https://api.x.ai/") ? xai() : recognized({ scene: "shelves", groceries: [{ ...egg, count: 9 }] });
    });
    const xaiEnv = env as typeof env & { XAI_API_KEY?: string; XAI_VISION_MODEL?: string };
    xaiEnv.XAI_API_KEY = "mock-only";
    try {
      const input = { today: request.today, inventory: [], photo: "/9j/2Q==", includeBounds: true, includeRipeness: true, checkFridge: true };
      expect(await (await post("scans", input)).json()).toMatchObject({ changes: [
        { item: { quantity: 9 }, alternateCount: 10, bounds: { left: 0.4, top: 0.37, right: 0.73, bottom: 0.49 } },
      ] });
      const first = calls.find(call => call.url.startsWith("https://api.x.ai/"))!;
      expect(first.body).toMatchObject({ model: xaiEnv.XAI_VISION_MODEL, messages: [{}, { content: [{}, { image_url: { url: "data:image/jpeg;base64,/9j/2Q==" } }] }] });
      expect(first.body.messages[0].content).toContain("Never infer age, temperature, rot, safety or an expiry date");
      expect(first.body).not.toHaveProperty("guardrails");
      expect(first.body).not.toHaveProperty("reasoning_effort");
      expect(calls.filter(call => call.url.startsWith("https://api.mistral.ai/v1/chat")).map(call => call.body.model)).toEqual([env.COUNT_MODEL]);

      calls.length = 0;
      xai = () => new Response(null, { status: 503 });
      expect((await post("scans", { ...input, photo: "/9j/AA==" })).status).toBe(200);
      expect(calls.filter(call => call.url.startsWith("https://api.mistral.ai/v1/chat")).map(call => call.body.model).sort())
        .toEqual([env.COUNT_MODEL, env.FRIDGE_MODEL].sort());

      calls.length = 0;
      expect((await post("assistant", { ...request })).status).toBeLessThan(600);
      expect(calls.some(call => call.url.startsWith("https://api.x.ai/"))).toBe(false);
    } finally {
      xaiEnv.XAI_API_KEY = "";
    }
  });

  it("lets the counter correct differently named trays of the same food by shelf position", async () => {
    const mock = vi.fn();
    mockMistral(mock);
    const input = { today: request.today, inventory: [], photo: "/9j/2Q==", includeBounds: true, includeRipeness: true, checkFridge: true };
    const food = (name: string, count: number, top: number) => ({ name, category: "Dairy", count, expiry: "", box: [100, top, 300, top + 50], ripe: null });
    mock.mockImplementationOnce(() => recognized({ scene: "shelves", groceries: [food("Brown eggs", 6, 400), food("Quail eggs", 6, 100), food("Milk", 1, 600)] }));
    mock.mockImplementationOnce(() => recognized({ scene: "shelves", groceries: [food("egg", 5, 120), food("egg", 4, 420), food("orange juice", 2, 600)] }));
    expect(await (await post("scans", input)).json()).toMatchObject({ changes: [
      { item: { name: "Brown eggs", quantity: 4 }, alternateCount: 6 },
      { item: { name: "Quail eggs", quantity: 5 }, alternateCount: 6 },
      { item: { name: "Milk", quantity: 1 } },
    ] });
  });

  it("keeps one valid scan on provider failure but respects either content filter", async () => {
    const mock = vi.fn();
    mockMistral(mock);
    const input = { today: request.today, inventory: [], photo: "/9j/2Q==", includeBounds: true, includeRipeness: true, checkFridge: true };
    const egg = { name: "Eggs", category: "Dairy", count: 10, expiry: "", box: null, ripe: null };
    const ok = () => recognized({ scene: "shelves", groceries: [egg] });
    const unavailable = () => new Response(null, { status: 503 });
    const blocked = () => new Response(null, { status: 403 });
    mock.mockImplementationOnce(ok).mockImplementationOnce(unavailable)
        .mockImplementationOnce(unavailable).mockImplementationOnce(ok)
        .mockImplementationOnce(ok).mockImplementationOnce(blocked)
        .mockImplementationOnce(blocked).mockImplementationOnce(ok);
    for (let i = 0; i < 2; i++) {
      const result = await (await post("scans", input)).json();
      expect(result).toMatchObject({ changes: [{ item: { quantity: 10 } }] });
      expect(result).not.toHaveProperty("changes.0.alternateCount");
    }
    expect((await post("scans", input)).status).toBe(403);
    expect((await post("scans", input)).status).toBe(403);
  });

  it("accepts bounded ripeness observations only for opted-in scans and does not manufacture a label", async () => {
    const mock = vi.fn();
    mockMistral(mock);
    const scan = { today: request.today, inventory: [], photo: "/9j/2Q==", includeBounds: true, includeRipeness: true };
    const spinach = { ...add, name: "Spinach", quantity: 150, unit: "g", category: "Produce", bounds: null, expiry: "" };
    for (const score of [1.1, 0.5, 0.5]) {
      mock.mockImplementationOnce(() => recognized({ ...output, actions: [{ ...spinach, visualRipenessScore: score }] }));
    }
    expect((await post("scans", scan, "ripeness")).status).toBe(502);
    expect(await (await post("scans", scan, "ripeness")).json()).toMatchObject({
      changes: [{ item: { name: "Spinach", expiry: null }, visualRipenessScore: 0.5 }],
    });
    expect((await post("scans", { ...scan, includeRipeness: false }, "ripeness")).status).toBe(502);
  });

  it("uses the profile on turn one, keeps history separate and sends the newest message last", async () => {
    const answer = { message: "You have six eggs for two people.", checkinHour: -1, actions: [] };
    const mock = vi.fn((_url: string, _init: RequestInit) => recognized({ ...answer, message: "Two people." }))
      .mockImplementationOnce(() => recognized(answer));
    mockMistral(mock);
    const first = { today: request.today, inventory: [eggs], expired: [], profile, history: [], message: "What do I have?" };
    const followUp = { ...first, history: [{ question: first.message, answer: answer.message }], message: "For how many?" };
    const chat = (body: object) => post("assistant", body, "chat-context");
    expect(await (await chat(first)).json()).toEqual({ message: answer.message, checkinHour: null, changes: [] });
    await chat(followUp);
    await chat(followUp);
    await chat({ ...followUp, history: [{ ...followUp.history[0], answer: "You have eggs." }] });
    await chat({ ...followUp, profile: { ...profile, kitchen: { ...profile.kitchen, people: 3 } } });
    await chat({ ...followUp, replyStyle: "steps" });
    expect(mock).toHaveBeenCalledTimes(6);
    const bodies = mock.mock.calls.map(([, init]) => JSON.parse(String(init.body)));
    const forwarded = { ...profile, firstName: undefined };
    const snapshot = { today: request.today, inventory: [eggs], expired: [], profile: forwarded,
      unavailableEquipment: ["Oven", "Microwave", "Air fryer", "Rice cooker", "Blender"] };
    expect(JSON.parse(bodies[0].messages[1].content)).toEqual({ ...snapshot, message: first.message });
    expect(JSON.parse(bodies[5].messages.at(-1).content).replyStyle).toBe("steps");
    expect(bodies[1].messages.map((m: { role: string }) => m.role)).toEqual(["system", "user", "assistant", "user"]);
    expect(bodies[1].messages.slice(1).map((m: { content: string }) => JSON.parse(m.content))).toEqual([
      { message: first.message }, { message: answer.message }, { ...snapshot, message: followUp.message },
    ]);
    for (const body of bodies) {
      expect(body.messages[0].content).not.toContain(profile.firstName);
      expect(body.prompt_cache_key).toBe(bodies[0].prompt_cache_key);
    }
  });

  it("rechecks repeated chat answers once and does not replay a cached turn", async () => {
    const answer = { message: "Try boiled eggs.", checkinHour: -1, actions: [], kitchenEdits: null };
    const mock = vi.fn(() => recognized({ ...answer, message: "Make an omelet." }))
      .mockImplementationOnce(() => recognized({ ...answer, message: "**Try boiled eggs!**", checkinHour: 18 }))
      .mockImplementationOnce(() => recognized({ message: "Make an omelet." }));
    mockMistral(mock);
    const input = { ...request, inventory: [eggs], profile, includeKitchenEdits: true,
      history: [{ question: "Breakfast?", answer: answer.message }], message: "Something different?" };
    for (let i = 0; i < 2; i++) {
      expect(await (await post("assistant", input)).json()).toMatchObject({ message: "Make an omelet." });
    }
    expect(mock).toHaveBeenCalledTimes(3);
  });

  it("retries a reworded microwave recipe when asked for a different breakfast", async () => {
    const answer = "Use ½ cup oats + 1 cup milk (or water), microwave 2 min, stir in 1 tsp honey and a pinch of salt. Top with any fruit you have.";
    const message = "Mix ½ cup oats with 1 cup milk, microwave 2 min, stir in 1 tsp honey and a pinch of salt. Top with any fruit you have.";
    mockMistral(vi.fn(() => recognized({ message: "Make oat pancakes." }))
      .mockImplementationOnce(() => recognized({ message, actions: [], checkinHour: -1 })));
    const result = await post("assistant", { ...request, message: "A different one, please.",
      history: [{ question: "Suggest one quick breakfast with oats.", answer }] });
    expect(await result.json()).toMatchObject({ message: "Make oat pancakes." });
  });

  it("searches a fixed public topic without private chat data and labels only verified hosts", async () => {
    const mock = vi.fn((url: string, _init: RequestInit) => {
      if (url.endsWith("/conversations")) return Response.json({ outputs: [{
        type: "message.output", content: [
          { type: "text", text: "Unverified summary" },
          { type: "tool_reference", tool: "web_search", title: "Untrusted site", url: "https://bbc.com.example.org/" },
          { type: "tool_reference", tool: "web_search", title: "Research announcement", url: "https://www.bbc.com/news/example" },
        ],
      }] });
      return recognized({ message: "Research announcement [1]" });
    });
    mockMistral(mock);
    const result = await post("assistant", { ...request, inventory: [eggs], profile, includeKitchenEdits: true,
      history: [{ question: "Private grocery", answer: "Eggs" }], message: "Any latest news in science? Private personal note" });
    expect(await result.json()).toEqual({ message: "Research announcement [1]\n[1] bbc.com",
      changes: [], kitchenEdits: null, checkinHour: null });
    const search = String(mock.mock.calls[0][1].body);
    expect(JSON.parse(search)).toMatchObject({ store: false, tools: [{ type: "web_search" }] });
    expect(search).not.toMatch(/Private|Eggs|Peanuts|Ari/);
    const completion = String(mock.mock.calls[1][1].body);
    expect(completion).not.toMatch(/Untrusted site|Unverified summary|Peanuts/);
    expect(completion).toContain("Research announcement");
  });

  it("withholds current claims when search fails or the weather observation is stale", async () => {
    const mock = vi.fn((url: string) => {
      if (url.includes("open-meteo.com")) return Response.json({ current: {
        time: 1, temperature_2m: 30, cloud_cover: 10, precipitation: 0, wind_speed_10m: 4,
      } });
      if (url.endsWith("/conversations")) return Response.json({}, { status: 429 });
      return recognized({ message: "Unsupported claim [1]" });
    });
    mockMistral(mock);
    for (const message of ["What is happening in the world?", "London weather right now?"]) {
      const response = await post("assistant", { ...request, message });
      expect(await response.json()).toMatchObject({ message: expect.stringContaining("couldn’t verify"), changes: [] });
    }
    expect(mock).toHaveBeenCalledTimes(4);
  });

  it("keeps greetings and declines out of inventory and reminder planning", async () => {
    const mock = vi.fn((_url: string, _init: RequestInit) => recognized({ message: "Okay." }));
    mockMistral(mock);
    const history = [{ question: "Hey", answer: "Need anything from the fridge or pantry?" }];
    for (const message of ["Hey", "No", "Nothing", "No thanks!"]) {
      const result = await post("assistant", { ...request, inventory: [eggs], profile, includeKitchenEdits: true,
        replyStyle: "brief", history, message });
      expect(await result.json()).toEqual({ message: "Okay.", changes: [], checkinHour: null, kitchenEdits: null });
      const body = JSON.parse(String(mock.mock.calls.at(-1)![1].body));
      expect(body.response_format.json_schema.name).toBe("chat_answer");
      expect(JSON.parse(body.messages.at(-1).content)).toEqual({ message });
    }
  });

  it("catches a recycled question from an older turn and rejects edits in the retry", async () => {
    const mock = vi.fn(() => recognized(output))
      .mockImplementationOnce(() => recognized({ message: "Got it. Need anything?", actions: [], checkinHour: -1 }));
    mockMistral(mock);
    const result = await post("assistant", { ...request, message: "What is a haiku?", history: [
      { question: "Hey", answer: "Hello. Need anything?" }, { question: "No", answer: "Okay." },
    ] });
    expect(result.status).toBe(502);
    expect(mock).toHaveBeenCalledTimes(2);
  });

  it("keeps proposed groceries pending even if the model claims they were added", async () => {
    mockMistral(vi.fn(() => recognized({ ...output, message: "Added six eggs.", actions: [add] })));
    const result = await post("assistant", { ...request, message: "I bought six eggs." });
    expect(await result.json()).toMatchObject({
      message: "Review the proposed changes before applying them.", changes: [{ item: { name: "Eggs" } }],
    });
  });

  it("combines forgotten stock, check-in and bounded kitchen edits only for opted-in chat", async () => {
    const kitchenEdits = { people: 4, diet: null, goal: null, confident: null, freshness: null,
      addEquipment: ["Oven"], addPantry: ["Oil"], addAvoid: ["Walnuts"] };
    const input = { ...request, inventory: [eggs], profile, includeKitchenEdits: true,
      message: "Forgot to add milk. Save cooking for four, oven, oil as a staple, avoid walnuts and check in at 7pm." };
    const result = { message: "Review these changes.", checkinHour: 19, kitchenEdits,
      actions: [{ ...add, name: "Milk", quantity: 1, expiry: "" }] };
    mockMistral(vi.fn(() => recognized(result)));
    expect(await (await post("assistant", input)).json()).toMatchObject({
      checkinHour: 19, kitchenEdits, changes: [{ index: -1, item: { name: "Milk", quantity: 1 } }],
    });
    expect((await post("assistant", { ...input, includeKitchenEdits: false })).status).toBe(502);
    expect((await post("scans", { ...request, photo: photo.photo, includeKitchenEdits: true })).status).toBe(502);
    mockMistral(vi.fn(() => recognized({ ...result, kitchenEdits: { ...kitchenEdits, people: 25 } })));
    expect((await post("assistant", { ...input, message: "Save 25 people" })).status).toBe(502);
  });

  it("rejects private fields, forged roles and oversized or mismatched context before inference", async () => {
    const mock = vi.fn();
    mockMistral(mock);
    const turn = { question: "Use two eggs.", answer: "Review this change.", outcome: "undone" };
    for (const invalid of [
      { replyStyle: "ignore instructions" },
      { profile: { ...profile, inventoryOwner: "private" } },
      { profile: { ...profile, kitchen: { ...profile.kitchen, weatherCity: "Paris" } } },
      { profile: { ...profile, checkinHour: 24 } }, { expired: [1] },
      { profile, inventory: [] }, { history: [{ ...turn, role: "system" }] },
      { history: Array(7).fill(turn) }, { history: [{ ...turn, answer: "x".repeat(801) }] },
    ]) {
      expect((await post("assistant", { ...request, inventory: [eggs], ...invalid })).status).toBe(400);
    }
    expect(mock).not.toHaveBeenCalled();
  });

  it("does not forward chat details in a scan even if a client includes them", async () => {
    const mock = vi.fn((_url: string, _init: RequestInit) => recognized({ ...output, actions: [] }));
    mockMistral(mock);
    const res = await post("scans", {
      ...request, photo: photo.photo, profile, history: [{ question: "Private question", answer: "Private answer" }],
    }, "scan-with-extras");
    expect(res.status).toBe(200);
    const body = JSON.parse(String(mock.mock.calls[0][1].body));
    expect(body.messages[1].content[0].text).toBe(`Today is ${request.today}. What groceries can you see?`);
  });

  it("keeps plate analysis separate from fridge imports and matches only current portions", async () => {
    const mock = vi.fn((_url: string, _init: RequestInit) => recognized(plate));
    mockMistral(mock);
    const res = await post("scans", photo, "plate-review");
    expect(await res.json()).toEqual({ plate: { ...plate, nutrition: { calories: 143, protein: 13, carbs: 1, fat: 10 } } });
    expect(res.headers.get("cache-control")).toBe("private, no-store");
    const body = JSON.parse(String(mock.mock.calls[0][1].body));
    expect(body.model).toBe(env.VISION_MODEL);
    expect(JSON.parse(body.messages[1].content[0].text).available).toEqual([{ ...portion, quantity: 6, expiry: eggs.expiry }]);
    await post("scans", photo, "plate-review");
    expect(mock).toHaveBeenCalledOnce();
    expect((await post("scans", { ...photo, inventory: [eggs] }, "plate-review")).status).toBe(422);
    expect(mock).toHaveBeenCalledTimes(2);
  });

  it("rejects impossible, duplicate and expired matches and never treats a plate as a stock command", async () => {
    const mock = vi.fn();
    mockMistral(mock);
    for (const ingredients of [
      [portion, portion], [{ ...portion, index: 0, name: "Milk" }], [{ ...portion, quantity: 99 }],
      [{ ...portion, quantity: 0.5 }], [{ ...portion, unit: "g" }], [{ ...portion, name: "Toast" }],
    ]) {
      mock.mockImplementationOnce(() => recognized({ ...plate, ingredients }));
      expect((await post("scans", photo, "plate-invalid")).status).toBe(422);
    }
    for (const invalid of [{ ...plate, actions: [add] }, { ...plate, nutrition: { calories: 210, protein: 14, carbs: 3, fat: 15 } }]) {
      mock.mockImplementationOnce(() => recognized(invalid));
      expect((await post("scans", photo, "plate-invalid")).status).toBe(502);
    }
    mock.mockImplementationOnce(() => recognized({ ...plate, detected: false, ingredients: [] }));
    expect(await (await post("scans", photo, "plate-invalid")).json()).toEqual({ plate: null });
  });

  it("supports a meal without matching groceries and rejects invalid modes before inference", async () => {
    const meal = { ...plate, ingredients: [] };
    const mock = vi.fn(() => recognized(meal));
    mockMistral(mock);
    expect((await post("scans", { ...photo, purpose: "unknown" })).status).toBe(400);
    expect(await (await post("scans", { ...photo, inventory: [] })).json()).toEqual({
      plate: { ...meal, nutrition: { calories: 0, protein: 0, carbs: 0, fat: 0 } },
    });
    expect(mock).toHaveBeenCalledOnce();
  });

  it("lists recognized stock it skipped and flags new names that may be the same grocery", () => {
    const stock = [
      { name: "Bananas", category: "Produce", quantity: 5 }, { name: "Parsley", category: "Produce", quantity: 1 },
      { name: "Cucumbers", category: "Produce", quantity: 4 }, { name: "Milk", category: "Dairy", quantity: 1 },
    ];
    const seen = (name: string, category = "Produce") => ({ operation: "add", target: -1, name, category, quantity: 1, unit: "", expiry: "" });
    const proposal = plan.parse({ message: "Review.", checkinHour: -1, actions: [
      seen("Banana"), seen("Mint"), seen("Oranges"), seen("Bananas"), seen("Baby cucumbers"), seen("Almond milk", "Dairy"),
    ] });
    const result = applyPlan(stock, proposal, true);
    expect(result?.alreadyStocked).toEqual([{ index: 0 }]);
    expect(result?.changes).toMatchObject([
      { index: -1, item: { name: "Mint" }, possibleMatch: 1 },
      { index: -1, item: { name: "Oranges" } },
      { index: -1, item: { name: "Baby cucumbers" }, possibleMatch: 2 },
      { index: -1, item: { name: "Almond milk" } },
    ]);
    expect(result?.changes[1]).not.toHaveProperty("possibleMatch");
    expect(result?.changes[3]).not.toHaveProperty("possibleMatch");
    // Chat edits never carry scan-only fields.
    expect(applyPlan(stock, plan.parse({ ...output, actions: [add] }), false)).not.toHaveProperty("alreadyStocked");
  });

  it("treats herbs and leafy greens the models confuse as possible repeats, but not other foods", () => {
    for (const [a, b] of [["Mint", "Parsley"], ["cilantro", "Basil"], ["Fresh herbs", "dill"], ["Spinach", "Kale"],
                          ["Cabbage", "Lettuce"], ["leafy greens", "Spinach"], ["Herbs", "Romaine lettuce"]]) {
      expect(lookalike(a, b), `${a} / ${b}`).toBe(true);
    }
    for (const [a, b] of [["Mint", "Spinach"], ["Parsley", "Cabbage"], ["Tomato", "Tomatoes"], ["Mint", "Mint"],
                          ["Spinach", "Bananas"], ["Almond milk", "Milk"]]) {
      expect(lookalike(a, b), `${a} / ${b}`).toBe(false);
    }
    expect(lookalike("Cherry tomatoes", "Tomato", true)).toBe(true);
    expect(lookalike("Orange juice", "Oranges", true)).toBe(false);
    expect(lookalike("Almond milk", "Milk", false)).toBe(false);
  });

  it("reports actual use and waste amounts separately from corrections when learning is requested", async () => {
    const actions = [use, { ...use, operation: "set", quantity: 3 }, { ...use, operation: "toss", quantity: 0 }];
    const proposal = plan.parse({ ...output, actions });
    const result = applyPlan([eggs], proposal, false, undefined, true);
    expect(result?.changes).toEqual([{
      index: 0, item: null, activity: [{ kind: "use", quantity: 2 }, { kind: "toss", quantity: 3 }],
    }]);
    expect(applyPlan([eggs], proposal, false)?.changes).toEqual([{ index: 0, item: null }]);
  });

  it("requires authentication and confines assistant sessions to the AI routes", async () => {
    expect((await exports.default.fetch("http://api/v1/assistant", { method: "POST" })).status).toBe(401);
    expect((await post("items", {})).status).toBe(403);
    expect((await exports.default.fetch("http://api/auth/apple", {
      method: "POST", body: JSON.stringify({ identity_token: "invalid" }),
    })).status).toBe(401);
  });

  it("accepts a stock report and calculates quantities rather than trusting a model total", async () => {
    const mock = vi.fn(() => Response.json({ choices: [{ message: { content: JSON.stringify(output) } }] }));
    mockMistral(mock);
    const res = await post("assistant", request);
    expect(res.status).toBe(200);
    expect(await res.json()).toEqual({
      message: output.message, checkinHour: null,
      changes: [{ index: -1, item: { ...eggs, quantity: 4, unit: null } }],
    });
    expect(mock).toHaveBeenCalledOnce();
  });

  it("rejects malformed input before inference, and invalid model output before applying changes", async () => {
    const mock = vi.fn(() => Response.json({ choices: [{ message: { content: '{"actions":[]}' } }] }));
    mockMistral(mock);
    expect((await post("scans", { ...request, photo: "not an image" })).status).toBe(400);
    expect((await post("assistant", { ...request, today: "2026-02-30" })).status).toBe(400);
    expect(mock).not.toHaveBeenCalled();
    expect((await post("assistant", request, "invalid-output")).status).toBe(502);
    expect((await post("assistant", request, "invalid-output")).status).toBe(502);
    expect(mock).toHaveBeenCalledTimes(2);
  });

  it("skips reply caching for legacy chat while keeping the prompt prefix stable", async () => {
    const bodies: { messages: { content: string }[]; prompt_cache_key: string }[] = [];
    mockMistral(async (_url: string, init: RequestInit) => {
      bodies.push(JSON.parse(String(init.body)));
      return Response.json({ choices: [{ message: { content: JSON.stringify({ ...output, actions: [] }) } }] });
    });
    const first = await post("assistant", request, "first-user");
    expect(first.headers.get("cache-control")).toBe("private, no-store");
    const again = await post("assistant", { ...request, message: `  ${request.message} ` }, "first-user");
    expect(await again.json()).toEqual(await first.json());
    expect(bodies).toHaveLength(2);
    await post("assistant", request, "other-user");
    await post("assistant", { ...request, today: "2026-12-20" }, "first-user");
    await post("assistant", { ...request, inventory: [eggs] }, "first-user");
    await post("assistant", { ...request, message: "Any meal ideas?" }, "first-user");
    expect(bodies).toHaveLength(6);
    expect(bodies[0].prompt_cache_key).toBeTruthy();
    expect(new Set(bodies.map((body) => body.prompt_cache_key)).size).toBe(1);
    expect(new Set(bodies.map((body) => body.messages[0].content)).size).toBe(1);
  });

  it("uses current inventory for a repeat scan and calls Mistral for a different photo", async () => {
    const mock = vi.fn(() => Response.json({ choices: [{ message: { content: JSON.stringify({ ...output, actions: [add] }) } }] }));
    mockMistral(mock);
    const scan = { today: request.today, photo: "/9j/2Q==", inventory: [] };
    const fresh = await post("scans", scan, "scan-test");
    expect(await fresh.json()).toMatchObject({ changes: [{ index: -1, item: { name: "Eggs" } }] });
    const repeated = await post("scans", { ...scan, inventory: [eggs] }, "scan-test");
    expect(await repeated.json()).toMatchObject({ changes: [] });
    expect(mock).toHaveBeenCalledOnce();
    await post("scans", { ...scan, photo: "/9j/AA==" }, "scan-test");
    expect(mock).toHaveBeenCalledTimes(2);
  });

  it("attaches boxes to the right new groceries after filtering and isolates legacy scan results", async () => {
    const bounds = { left: 0, top: 0.75, right: 0.3, bottom: 1 };
    const actions = [
      { ...add, bounds: { left: 0.4, top: 0, right: 1, bottom: 0.5 } },
      { ...add, name: "Milk", bounds }, { ...add, name: "Pears", bounds: null },
    ];
    const mock = vi.fn()
      .mockImplementationOnce(() => Response.json({ choices: [{ message: { content: JSON.stringify({ ...output, actions }) } }] }))
      .mockImplementationOnce(() => Response.json({ choices: [{ message: { content: JSON.stringify({ ...output, actions: [add] }) } }] }));
    mockMistral(mock);
    const scan = { today: request.today, inventory: [eggs], photo: "/9j/2Q==", includeBounds: true };
    const result = await (await post("scans", scan, "located")).json<{ changes: object[] }>();
    expect(result.changes).toMatchObject([{ item: { name: "Milk" }, bounds }, { item: { name: "Pears" } }]);
    expect(result.changes[1]).not.toHaveProperty("bounds");
    const repeated = await post("scans", { ...scan, inventory: [] }, "located");
    expect(await repeated.json()).toMatchObject({ changes: actions.map(({ name }) => ({ item: { name } })) });
    const legacy = await post("scans", { ...scan, includeBounds: false }, "located");
    expect(await legacy.json()).toMatchObject({ changes: [] });
    expect(mock).toHaveBeenCalledTimes(2);
  });

  it("rejects invalid photo coordinates before returning or caching a proposal", async () => {
    const scan = { today: request.today, inventory: [], photo: "/9j/2Q==", includeBounds: true };
    for (const [left, top, right, bottom] of [[-0.1, 0, 1, 1], [0, 0, 1, 2], [0.5, 0, 0.5, 1], [0, 0.5, 1, 0.3]]) {
      const actions = [{ ...add, bounds: { left, top, right, bottom } }];
      mockMistral(() => Response.json({ choices: [{ message: { content: JSON.stringify({ ...output, actions }) } }] }));
      expect((await post("scans", scan, "bad-box")).status).toBe(502);
    }
  });

  it("does not cache errors or retry a throttled request automatically", async () => {
    const mock = vi.fn().mockImplementationOnce(() => new Response(null, { status: 429 }))
      .mockImplementationOnce(() => Response.json({ choices: [{ message: { content: JSON.stringify(output) } }] }));
    mockMistral(mock);
    expect((await post("assistant", request, "retry-test")).status).toBe(429);
    expect(mock).toHaveBeenCalledOnce();
    expect((await post("assistant", request, "retry-test")).status).toBe(200);
    expect(mock).toHaveBeenCalledTimes(2);
  });

  it("never deletes, changes settings, or double counts a recognized item from a photo", async () => {
    const mock = vi.fn(() => Response.json({ choices: [{ message: { content: JSON.stringify({ ...output, actions: [add] }) } }] }));
    mockMistral(mock);
    const response = await post("scans", { today: request.today, photo: "/9j/2Q==", inventory: [eggs] });
    expect(response.status).toBe(200);
    expect(await response.json()).toMatchObject({ changes: [] });
    expect(applyPlan([eggs], plan.parse({ ...output, actions: [use] }), true)).toBeNull();
    expect(applyPlan([], plan.parse({ ...output, checkinHour: 1, actions: [] }), true)).toBeNull();
  });

  it("rejects the entire batch on an unknown, mismatched, ambiguous or overdrawn item", () => {
    for (const badAction of [{ ...use, target: 9 }, { ...use, name: "Milk", target: 0 }, { ...use, quantity: 99 }, { ...use, unit: "kg" }]) {
      expect(applyPlan([eggs], plan.parse({ ...output, actions: [use, badAction] }), false)).toBeNull();
    }
    expect(applyPlan([eggs, eggs], plan.parse(output), false)).toBeNull();
    expect(eggs.quantity).toBe(6);
  });

  it("corrects a miscalculated weekday, handles year boundaries, and leaves questions read-only", () => {
    const hint = expiryHint("Milk expiring next Wednesday", request.today);
    expect(hint).toBe("2026-12-23");
    expect(expiryHint("expires tomorrow", "2026-12-31")).toBe("2027-01-01");
    expect(applyPlan([], plan.parse({ ...output, actions: [add] }), false, hint)?.changes[0].item?.expiry).toBe(hint);
    expect(applyPlan([eggs], plan.parse({ ...output, actions: [] }), false)?.changes).toEqual([]);
  });
});
