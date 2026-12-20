// The first start: one question, "Where are you?". The app asks for no permission before the tap. The
// same tap starts the motion sensors, because iOS needs a tap for them.

export const firstStartHtml = (reason: string): string => `
<section id="first-start" class="hidden" role="dialog" aria-labelledby="first-title">
  <div class="glass">
    <h1 id="first-title">Where are you?</h1>
    <p>${reason} Your location stays on this phone.</p>
    <button id="first-location" class="wide primary">Use my location</button>
    <button id="first-choose" class="wide quiet">Choose a place</button>
  </div>
</section>`;

export function setupFirstStart(actions: { location(): void; choose(): void }) {
  const panel = document.getElementById("first-start")!;
  document.getElementById("first-location")!.addEventListener("click", actions.location);
  document.getElementById("first-choose")!.addEventListener("click", actions.choose);
  const set = (open: boolean) => {
    panel.classList.toggle("hidden", !open);
    document.body?.classList?.toggle("asking", open);
  };
  return { show: () => set(true), hide: () => set(false) };
}

/** The location of the device, or null without one. */
export function locate(): Promise<GeolocationPosition | null> {
  return new Promise((resolve) => {
    if (!navigator.geolocation) return resolve(null);
    navigator.geolocation.getCurrentPosition(resolve, () => resolve(null), {
      enableHighAccuracy: false,
      timeout: 20000,
    });
  });
}

/** True if the user allowed the location before, so the app can read it without a question. */
export async function locationAllowed(): Promise<boolean> {
  try {
    return (await navigator.permissions.query({ name: "geolocation" })).state === "granted";
  } catch {
    return false;
  }
}
