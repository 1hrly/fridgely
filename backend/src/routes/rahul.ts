import { envOf, lockedPanel, requireSignIn } from "../lib/panel";
import { scriptCsp } from "../lib/security";
import { collect } from "../stats/data";
import { loadCredit, loadDomain } from "../stats/external";
import { OVERVIEW_FONTS, OVERVIEW_SCRIPT, overview } from "../stats/overview";

// rahul.1hrl.com: the owner's overview of AI credit, site age, builds and health (owner's request, 2027-01-01).
// Same password as stats.1hrl.com.
export const rahul = lockedPanel();
let csp: Promise<string> | undefined;

rahul.get("/", async (c) => {
  const refused = await requireSignIn(c);
  if (refused) return refused;
  const env = envOf(c);
  const [data, credit, domain, guest] = await Promise.all([
    collect(env), loadCredit(env), loadDomain(),
    env.DB.prepare("SELECT requests FROM guest_usage WHERE id = 1 AND day = date('now')").first<{ requests: number }>(),
  ]);
  c.header("Content-Security-Policy", await (csp ??= scriptCsp([OVERVIEW_SCRIPT], "'none'").then((rules) =>
    rules.replace("style-src 'unsafe-inline'", `style-src 'unsafe-inline' ${OVERVIEW_FONTS.style}; font-src ${OVERVIEW_FONTS.font}`))));
  return c.html(overview({ data, credit, domain, guestRequests: guest?.requests ?? 0 }));
});
