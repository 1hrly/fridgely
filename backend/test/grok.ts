import { vi } from "vitest";
import { grokCompletions } from "../src/lib/grok";

export function mockGrok(complete: (url: string, init: RequestInit) => Response | Promise<Response>) {
  vi.stubGlobal("fetch", (url: string, init: RequestInit) => {
    if (url === grokCompletions && JSON.parse(String(init.body)).response_format?.json_schema?.name === "safety_review") {
      return Response.json({ choices: [{ message: { content: JSON.stringify({ blocked: false }) } }] });
    }
    return complete(url, init);
  });
}
