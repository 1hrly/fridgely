import { expect, it } from "vitest";
import { groceryKey, identifiableFood } from "../src/lib/grocery";
import { applyPlan } from "../src/lib/inventory";

it("keeps distinct egg varieties separate", () => {
  expect(groceryKey("Egg")).not.toBe(groceryKey("Quail eggs"));
});

it("skips aliases on repeat scans but keeps distinct foods and exact chat targets", () => {
  const inventory = [{ name: "Courgette" }, { name: "Tomato" }];
  const proposal = {
    message: "Review", checkinHour: -1,
    actions: ["Zucchini", "Tomatoes", "Cherry tomatoes", "Cucumber", "Cucumbers"].map(name => ({
      name, operation: "add" as const, target: -1, quantity: 1, unit: "", category: "Produce" as const, expiry: "",
    })),
  };
  expect(applyPlan(inventory, proposal, true)?.changes.map(c => c.item?.name)).toEqual(["Cherry tomatoes", "Cucumber"]);
  expect(applyPlan(inventory, proposal, false)?.changes).toHaveLength(5);
});

it("drops packaging descriptions without rejecting identifiable groceries", () => {
  for (const name of ["food in plastic container", "green glass bottles", "small clear bottle", "dark bottle", "small cans"]) {
    expect(identifiableFood(name)).toBe(false);
  }
  for (const name of ["milk bottle", "jar of olives", "bottle gourd", "eggs", "green grapes"]) {
    expect(identifiableFood(name)).toBe(true);
  }
});
