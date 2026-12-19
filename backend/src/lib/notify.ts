export type ExpiringItem = { id: string; name: string; expires_at: number };
export type CheckinUser = { id: string; apns_token: string | null; phone: string | null };

// TODO: send via APNs (JWT provider token) when apns_token is set, else fall back to Twilio SMS/WhatsApp.
export async function sendCheckin(_env: Env, user: CheckinUser, items: ExpiringItem[]): Promise<void> {
  console.log(JSON.stringify({ event: "checkin.skipped", userId: user.id, items: items.length }));
}
