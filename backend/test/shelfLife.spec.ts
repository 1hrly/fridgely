import { env, exports } from "cloudflare:workers";
import { describe, expect, it } from "vitest";
import { parseFoodKeeper, shelfLifeSql } from "../src/lib/foodkeeper";

const row = (cells: Record<string, unknown>) => Object.entries(cells).map(([key, value]) => ({ [key]: value }));
const blank = {
  Pantry_Min: null, Pantry_Max: null, Pantry_Metric: null, Pantry_tips: null,
  DOP_Pantry_Min: null, DOP_Pantry_Max: null, DOP_Pantry_Metric: null,
  Pantry_After_Opening_Min: null, Pantry_After_Opening_Max: null, Pantry_After_Opening_Metric: null,
  Refrigerate_Min: null, Refrigerate_Max: null, Refrigerate_Metric: null, Refrigerate_tips: null,
  DOP_Refrigerate_Min: null, DOP_Refrigerate_Max: null, DOP_Refrigerate_Metric: null,
  Refrigerate_After_Opening_Min: null, Refrigerate_After_Opening_Max: null, Refrigerate_After_Opening_Metric: null,
  Freeze_Min: null, Freeze_Max: null, Freeze_Metric: null, Freeze_Tips: null,
  DOP_Freeze_Min: null, DOP_Freeze_Max: null, DOP_Freeze_Metric: null,
};
const fixture = {
  sheets: [
    { name: "Category", data: [row({ ID: 7, Category_Name: "Produce", Subcategory_Name: "Fresh Fruit" })] },
    { name: "Product", data: [
      row({ ...blank, ID: 1, Category_ID: 7, Name: "Bananas", Name_subtitle: null, Keywords: "Bananas, banana",
        DOP_Pantry_Min: null, DOP_Pantry_Metric: "When Ripe", DOP_Refrigerate_Min: 2, DOP_Refrigerate_Max: 3,
        DOP_Refrigerate_Metric: "Days", Refrigerate_tips: "Skin will darken; the fruit is fine.", Freeze_Tips: "Freeze damage will appear." }),
      row({ ...blank, ID: 2, Category_ID: 99, Name: "Milk", Name_subtitle: "plain", Keywords: "Milk,whole milk",
        Refrigerate_Min: 1, Refrigerate_Max: 1, Refrigerate_Metric: "Weeks",
        Refrigerate_After_Opening_Min: 7, Refrigerate_After_Opening_Max: 7, Refrigerate_After_Opening_Metric: "Days",
        Freeze_Min: 3, Freeze_Max: 3, Freeze_Metric: "Months" }),
      row({ ...blank, ID: 3, Category_ID: 7, Name: "Honey", Keywords: "Honey's", Pantry_Min: 1, Pantry_Metric: "Indefinitely" }),
    ] },
  ],
};

describe("shelf life", () => {
  it("converts FoodKeeper rows to hour ranges and skips advice-only durations", () => {
    const [banana, milk, honey] = parseFoodKeeper(fixture);
    expect(banana).toMatchObject({ category: "Produce / Fresh Fruit", keywords: ["bananas", "banana"],
      pantry: null, fridge: { min: 48, max: 72 }, tips: "Skin will darken; the fruit is fine." });
    expect(milk).toMatchObject({ category: null, fridge: { min: 168, max: 168 }, fridgeOpened: { min: 168, max: 168 },
      freezer: { min: 2191.5, max: 2191.5 } });
    expect(honey).toMatchObject({ pantry: null, keywords: ["honey", "honey's"] });
  });

  it("refuses an export without the expected columns", () => {
    expect(() => parseFoodKeeper({ sheets: [{ name: "Product", data: [row({ ID: 1, Name: "X" })] }] })).toThrow(/missing/);
    expect(() => parseFoodKeeper({})).toThrow(/Product/);
  });

  it("never lets clients cache an empty table", async () => {
    const response = await exports.default.fetch("http://api/shelf-life");
    expect(response.headers.get("Cache-Control")).toBe("no-store");
  });

  it("serves imported rows publicly with an ETag", async () => {
    await env.DB.exec(shelfLifeSql(parseFoodKeeper(fixture), "USDA FSIS FoodKeeper"));
    const response = await exports.default.fetch("http://api/shelf-life");
    expect(response.status).toBe(200);
    expect(response.headers.get("Cache-Control")).toBe("public, max-age=3600");
    const body = await response.json<{ source: { fridgeC: number }; foods: { name: string; fridge: unknown }[] }>();
    expect(body.source.fridgeC).toBe(4);
    expect(body.foods.map(food => food.name)).toEqual(["Bananas", "Milk", "Honey"]);
    expect(body.foods[2]).toMatchObject({ keywords: ["honey", "honey's"], fridge: null });
    const again = await exports.default.fetch("http://api/shelf-life", {
      headers: { "If-None-Match": response.headers.get("ETag")! },
    });
    expect(again.status).toBe(304);
  });
});
