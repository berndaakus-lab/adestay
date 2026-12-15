import { expect, test, type Page } from "@playwright/test";
import { audit, open, resetData, seedPublicSite } from "./helpers";

// Phase 4, task 17: the motion system (UI_UX_DESIGN_SYSTEM §4a, test plan items 2-5).
const SITE = "/sites/alder-house";

/** Animations that would still be running or waiting, with their target and duration. */
const runningAnimations = (page: Page) =>
  page.evaluate(() =>
    document.getAnimations()
      .filter((a) => a.playState === "running" || a.playState === "paused")
      .map((a) => {
        const target = (a.effect as KeyframeEffect | null)?.target as Element | null;
        const timing = a.effect?.getComputedTiming();
        return { name: (a as CSSAnimation).animationName ?? "transition", target: target?.className?.toString() ?? "", duration: Number(timing?.duration ?? 0) };
      }),
  );

/** Opacity and transform of an element as painted, plus any animation on it. */
const paint = (page: Page, selector: string) =>
  page.locator(selector).first().evaluate((el) => ({
    opacity: getComputedStyle(el).opacity,
    transform: getComputedStyle(el).transform,
    animations: el.getAnimations().length,
  }));

test.describe.configure({ mode: "serial" });
test.beforeEach(() => seedPublicSite());
test.afterAll(resetData);

test("the hero heading and photo never animate, and the first room card is usable at once", async ({ page }) => {
  await open(page, SITE);
  expect(await paint(page, "h1")).toEqual({ opacity: "1", transform: "none", animations: 0 });
  expect(await paint(page, "section img")).toMatchObject({ opacity: "1", animations: 0 });
  await audit(page, "home with motion");

  await open(page, `${SITE}/rooms`);
  const first = page.locator("article").first();
  expect(await first.evaluate((el) => el.classList.contains("motion-reveal"))).toBe(false);
  expect(await paint(page, "article img")).toMatchObject({ opacity: "1", animations: 0 });
  await first.getByRole("link").click({ timeout: 2_000 });
  await expect(page.getByRole("heading", { level: 1 })).toBeVisible();
});

test("later room cards reveal, staggered, only as they scroll in", async ({ page }) => {
  await open(page, `${SITE}/rooms`);
  const cards = page.locator("article.motion-reveal");
  await expect(cards.first()).toHaveAttribute("style", /--i:\s*1/);
  await cards.last().scrollIntoViewIfNeeded();
  await expect(cards.last()).toBeVisible();
  // Reveals move but never fade, so text keeps full contrast while a card is half in view.
  for (const card of await cards.all()) expect(await card.evaluate((el) => getComputedStyle(el).opacity)).toBe("1");
  await expect.poll(() => cards.last().evaluate((el) => getComputedStyle(el).transform)).toMatch(/^(none|matrix\(1, 0, 0, 1, 0, 0\))$/);
});

test("with reduced motion nothing moves and nothing waits", async ({ browser }) => {
  const context = await browser.newContext({ reducedMotion: "reduce" });
  const page = await context.newPage();
  for (const path of [SITE, `${SITE}/rooms`]) {
    await open(page, path);
    const moving = (await runningAnimations(page)).filter((a) => a.duration > 120);
    expect(moving, path).toEqual([]);
    for (const card of await page.locator("article").all()) expect(await card.evaluate((el) => getComputedStyle(el).opacity)).toBe("1");
  }
  await context.close();
});
