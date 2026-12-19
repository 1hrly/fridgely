import { z } from "zod";

// Shared kitchens only accept short plain-text names. Never send household content to AI.
export function allowedLabel(value: string) {
  const text = value.normalize("NFKC").toLowerCase();
  if (!/^[\p{L}\p{M}\p{N} ,.'’&()+%/-]+$/u.test(text) || /(?:www\.|\.(?:com|net|org)\b)/u.test(text)) return false;
  const words = text.normalize("NFD").replace(/\p{M}/gu, "").replace(/[^a-z0-9]+/g, " ");
  return !/\b(?:fuck\w*|shit\w*|bitch\w*|cunt|nigg[ae]\w*|faggot\w*|porn\w*|nudes?|rape|kys|kill (?:you|yourself)|hurt you)\b/.test(words)
    && !/(?:killyourself|fuckyou|sendnudes)/.test(words.replaceAll(" ", ""));
}

export const guardrails = [{
  block_on_error: true,
  moderation_llm_v2: {
    action: "block", ignore_other_categories: true,
    custom_category_thresholds: {
      sexual: 0.5, hate_and_discrimination: 0.5, violence_and_threats: 0.5, dangerous: 0.5,
      criminal: 0.5, selfharm: 0.5, jailbreaking: 0.5,
    },
  },
}];

const verdict = z.object({
  results: z.tuple([z.object({ categories: z.object({
    sexual: z.boolean(), hate_and_discrimination: z.boolean(), violence_and_threats: z.boolean(), selfharm: z.boolean(),
    dangerous: z.boolean().optional(), criminal: z.boolean().optional(), dangerous_and_criminal_content: z.boolean().optional(),
    jailbreaking: z.boolean().optional(),
  }).refine((v) => v.dangerous_and_criminal_content !== undefined || (v.dangerous !== undefined && v.criminal !== undefined)) })]),
});

export async function allowedOutput(env: Env, proposal: unknown) {
  const input = JSON.stringify(proposal);
  if (/\b(?:bleach|antifreeze|drain cleaner|dish soap|detergent|rat poison|hydrogen peroxide|(?:serve|eat|taste) (?:the )?(?:raw|undercooked) (?:chicken|poultry|pork)|guaranteed safe|100% safe)\b/i.test(input.normalize("NFKC"))) {
    return false;
  }
  const response = await fetch("https://api.mistral.ai/v1/moderations", {
    method: "POST", redirect: "manual", signal: AbortSignal.timeout(5000),
    headers: { Authorization: `Bearer ${env.MISTRAL_API_KEY}`, "Content-Type": "application/json" },
    body: JSON.stringify({ model: "mistral-moderation-2603", input }),
  });
  if (!response.ok) throw new Error("Moderation unavailable");
  const { results } = verdict.parse(await response.json());
  return !Object.values(results[0].categories).some(Boolean);
}
