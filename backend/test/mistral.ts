import { vi } from "vitest";

export function mockMistral(complete: (url: string, init: RequestInit) => Response | Promise<Response>) {
  vi.stubGlobal("fetch", (url: string, init: RequestInit) => {
    if (url !== "https://api.mistral.ai/v1/moderations") return complete(url, init);
    return Response.json({ results: [{ categories: {
      sexual: false, hate_and_discrimination: false, violence_and_threats: false,
      selfharm: false, criminal: false, dangerous: false, jailbreaking: false,
    } }] });
  });
}
