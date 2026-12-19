---
name: recraft-api
description: Generate editable SVG illustrations and mascot concepts for Fridgely with the Recraft API. Use for Recraft image generation, not for playing or editing existing Lottie animations.
---

# Recraft illustrations for Fridgely

Based on [Recraft's official skill](https://www.recraft.ai/docs/api-reference/ai-tools).
Read the [current API contract](https://www.recraft.ai/docs/api-reference/agents.md)
before calling the service. Check supported controls, model IDs and cost.

- Use `RECRAFT_API_TOKEN` from the environment. Never print it or store it in the repo.
- Confirm the number of paid generations, cost and any reference uploads with the user first.
  If no token is configured, prepare the brief locally instead of claiming a generation.
- For vector artwork use the SVG model `recraftv4_1_vector`, not the raster default.
  Send the prompt and explicit model to `POST https://external.api.recraft.ai/v1/images/generations`.
  Download the returned artwork promptly; the URLs expire.

## Art direction

Start from the app icon and the current `artwork/Fridgely-Mascots.png`. Describe the
action before the accessories. A clear silhouette, two sprout leaves, a door seam,
mint enamel, evergreen limbs and one contrasting prop should carry the scene.
Use solid color shapes, an asymmetric stance and a clear eye line. Avoid sticker
outlines, glossy bevels, floating confetti and repeated front-facing poses.

Review one new pose at the actual app size before expanding the set. Reject SVGs
containing scripts, remote content or embedded raster images. Separate the face,
leaves, arms and prop for motion; an SVG alone is not a Lottie animation.
Check the loop seam and the still shown with Reduce Motion enabled. Keep full-size
exports out of the app bundle.
