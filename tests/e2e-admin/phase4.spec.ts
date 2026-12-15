import { expect, test, type Locator, type Page } from "@playwright/test";
import { apiState, audit, dialog, NOT_FOUND, open, resetData, seedPublicSite, signIn, submitDialog } from "./helpers";

// Phase 4, task 16: the bed map, residents, check-in, announcements and the student portal, run
// against the local fake API at 1280 and 360 px with axe. The fake API does not prove RLS or the
// allocation rules: pgTAP 030-038 and the parallel tests do.
const HOSTEL = "/t/alder-house";
const SITE = "/sites/alder-house";
const resident = (n: number) => `60000000-0000-4000-8000-0000000000${n}`;

const room = (page: Page, label: string) => page.getByRole("region", { name: `Room ${label}` });
const bedRow = (scope: Locator, label: string) => scope.getByRole("listitem").filter({ hasText: `Bed ${label}` });
const listRow = (page: Page, text: string) => page.getByRole("listitem").filter({ hasText: text });
const allocationsOf = async (residentId: string) => (await apiState()).db.bed_allocations.filter((a) => a.resident_id === residentId);

test.describe.configure({ mode: "serial" });
test.beforeEach(() => seedPublicSite({ phase4: true }));
test.afterAll(resetData);

test("a manager assigns, moves and releases a bed", async ({ page, context }) => {
  await signIn(context, "manager");
  await open(page, `${HOSTEL}/allocations`);
  await expect(page.getByRole("heading", { level: 1, name: "Bed allocation" })).toBeVisible();
  await expect(page.getByLabel("Booking period")).toHaveValue("10000000-0000-4000-8000-000000000008");
  await expect(page.getByRole("heading", { name: "Waiting for a bed (1)" })).toBeVisible();
  await expect(bedRow(room(page, "R-1"), "B2")).toContainText("Kofi Stays");
  await audit(page, "bed map");

  await listRow(page, "ALD-REQ014").getByRole("button", { name: "Assign bed" }).click();
  await expect(dialog(page).getByLabel("Bed")).toHaveValue(/.+/);
  await dialog(page).getByLabel("Bed").selectOption({ label: "R-1 · Bed B4" });
  await audit(page, "assign dialog");
  await submitDialog(page, "Assign bed");
  await expect(page.getByText("Bed assigned.")).toBeVisible();
  await expect(page.getByRole("heading", { name: "Waiting for a bed (0)" })).toBeVisible();
  await expect(bedRow(room(page, "R-1"), "B4")).toContainText("Yaw Waiting");

  await bedRow(room(page, "R-1"), "B4").getByRole("button", { name: "Move" }).click();
  await dialog(page).getByLabel("Bed").selectOption({ label: "R-2 · Bed B1 (Single room)" });
  await dialog(page).getByLabel("Reason").fill("Asked for a quieter room");
  await submitDialog(page, "Move student");
  await expect(page.getByText("Student moved.")).toBeVisible();
  await expect(bedRow(room(page, "R-2"), "B1")).toContainText("Yaw Waiting");

  await bedRow(room(page, "R-2"), "B1").getByRole("button", { name: "Release" }).click();
  await dialog(page).getByLabel("Reason").fill("Booking changed");
  await submitDialog(page, "Release bed");
  await expect(page.getByText("Bed released.")).toBeVisible();
  const yaw = await allocationsOf(resident(14));
  expect(yaw.map((a) => a.status).sort()).toEqual(["cancelled", "cancelled"]);
  await expect(page.getByRole("heading", { name: "Waiting for a bed (1)" })).toBeVisible();
});

test("the front desk checks students in and out, and marks a no-show", async ({ page, context }) => {
  await signIn(context, "desk");
  await open(page, `${HOSTEL}/check-in`);
  await expect(page.getByRole("heading", { name: "Arriving (2)" })).toBeVisible();
  await expect(page.getByRole("heading", { name: "In residence (1)" })).toBeVisible();
  await audit(page, "check-in");

  await listRow(page, "Ama Arrives").getByRole("button", { name: "Check in" }).click();
  await expect(dialog(page).getByLabel("Payment override reason")).toHaveCount(0);
  await dialog(page).getByRole("button", { name: "Check in", exact: true }).click();
  await expect(dialog(page).getByText("Confirm that you have seen the student's ID")).toBeVisible();
  await audit(page, "check-in dialog with error");
  await dialog(page).getByLabel("I have seen the student's ID").check();
  await dialog(page).getByLabel("Keys issued").check();
  await submitDialog(page, "Check in");
  await expect(page.getByText("Checked in.")).toBeVisible();
  expect((await allocationsOf(resident(11)))[0].status).toBe("occupied");

  await listRow(page, "Esi Portal").getByRole("button", { name: "Mark no-show" }).click();
  await submitDialog(page, "Mark no-show");
  await expect(page.getByText(/Marked as a no-show/)).toBeVisible();
  expect((await allocationsOf(resident(13)))[0].status).toBe("cancelled");

  await listRow(page, "Kofi Stays").getByRole("button", { name: "Check out" }).click();
  await dialog(page).getByLabel("Damage charge (GH₵) (optional)").fill("lots");
  await dialog(page).getByRole("button", { name: "Check out", exact: true }).click();
  await expect(dialog(page).getByText("Enter an amount in cedis, e.g. 150 or 150.50")).toBeVisible();
  await dialog(page).getByLabel("Damage charge (GH₵) (optional)").fill("150.50");
  await submitDialog(page, "Check out");
  await expect(page.getByText("Checked out.")).toBeVisible();
  expect((await allocationsOf(resident(12)))[0]).toMatchObject({ status: "vacated", damage_minor: 15050 });
});

test("the front desk reads residents; only the hostel admin edits and blocks", async ({ page, context }) => {
  await signIn(context, "desk");
  await open(page, `${HOSTEL}/residents`);
  await expect(page.getByRole("heading", { level: 1, name: "Residents" })).toBeVisible();
  await audit(page, "resident directory");
  await page.getByLabel("Find by name, email or phone").fill("Esi");
  await page.getByRole("button", { name: "Search" }).click();
  await expect(page.getByRole("link", { name: "Esi Portal" }).locator("visible=true")).toBeVisible();
  await expect(page.getByRole("link", { name: "Ama Arrives" }).locator("visible=true")).toHaveCount(0);
  await page.getByRole("link", { name: "Esi Portal" }).locator("visible=true").click();
  await expect(page.getByRole("heading", { level: 1, name: "Esi Portal" })).toBeVisible();
  await expect(page.getByText("Kojo Portal · Father · +233200000013")).toBeVisible();
  await expect(page.getByRole("button", { name: "Edit details" })).toHaveCount(0);
  await audit(page, "resident profile (front desk)");
  // Swapped id: another hostel's resident is not found here.
  await open(page, `${HOSTEL}/residents/${resident(99)}`);
  await expect(page.getByText(NOT_FOUND)).toBeVisible();

  await signIn(context, "admin");
  await open(page, `${HOSTEL}/residents/${resident(11)}`);
  await page.getByRole("button", { name: "Edit details" }).click();
  await dialog(page).getByLabel("Phone (optional)").fill("020 555 1234");
  await submitDialog(page, "Save details");
  await expect(page.getByText("Resident details saved.")).toBeVisible();
  await page.getByRole("button", { name: "Edit private details" }).click();
  await dialog(page).getByLabel("Emergency contact name (optional)").fill("Abena Arrives");
  await dialog(page).getByRole("button", { name: "Save private details" }).click();
  await expect(dialog(page).getByText("Give both the emergency contact's name and phone, or neither")).toBeVisible();
  await dialog(page).getByLabel("Emergency contact phone (optional)").fill("0244000111");
  await submitDialog(page, "Save private details");
  await page.getByRole("button", { name: "Block", exact: true }).click();
  await dialog(page).getByLabel("Reason").fill("Damaged the common room twice");
  await submitDialog(page, "Block resident");
  await expect(page.getByText("Blocked: Damaged the common room twice")).toBeVisible();
  await audit(page, "resident profile (admin)");
  const ama = (await apiState()).db.residents.find((r) => r.id === resident(11));
  expect(ama).toMatchObject({ phone_e164: "+233205551234", emergency_contact_phone: "+233244000111", status: "blocked" });
});

test("a manager publishes an announcement and the student sees it in their portal", async ({ page, context }) => {
  await signIn(context, "manager");
  await open(page, `${HOSTEL}/announcements`);
  await expect(page.getByRole("heading", { level: 1, name: "Announcements" })).toBeVisible();
  await audit(page, "announcements");
  await page.getByRole("button", { name: "New announcement" }).click();
  await dialog(page).getByLabel("Title").fill("Visiting hours change");
  await dialog(page).getByLabel("Message").fill("Visitors must leave by 20:00 from next week.");
  await dialog(page).getByLabel("Publish now (otherwise it is saved as a draft)").check();
  await submitDialog(page, "Save");
  await expect(page.getByText("Announcement published.")).toBeVisible();
  await listRow(page, "Draft notice").getByRole("button", { name: "Delete draft" }).click();
  await submitDialog(page, "Delete draft");
  await expect(page.getByText("Draft deleted.")).toBeVisible();

  await signIn(context, "student", "aal1");
  await open(page, `${SITE}/portal`);
  await expect(page.getByRole("heading", { name: "Visiting hours change" })).toBeVisible();
  await expect(page.getByRole("heading", { name: "Water off on Monday" })).toBeVisible();
  await expect(page.getByText("Draft notice")).toHaveCount(0);
});

test("the student portal shows only the student's own stay", async ({ page, context }) => {
  await signIn(context, "student", "aal1");
  // Ids in the URL are ignored: the portal reads only the signed-in student's records.
  await open(page, `${SITE}/portal?resident=${resident(11)}`);
  await expect(page.getByRole("heading", { level: 1, name: "Hello, Esi" })).toBeVisible();
  await expect(page.getByText("ALD-REQ013")).toBeVisible();
  await expect(page.getByText("Room R-1, Bed B3").first()).toBeVisible();
  await expect(page.getByText("Ama Arrives")).toHaveCount(0);
  const progress = page.getByRole("list", { name: "Booking progress" });
  await expect(progress.getByRole("listitem").filter({ hasText: "Checked in" })).toHaveAttribute("aria-current", "step");
  await expect(page.getByRole("heading", { name: "Arriving at Alder House" })).toBeVisible();
  await expect(page.getByText("GA-123-4567")).toBeVisible();
  await audit(page, "student portal");

  await page.getByLabel("Institution (optional)").fill("KNUST");
  await page.getByRole("button", { name: "Save details" }).click();
  await expect(page.getByText("Your details are saved.")).toBeVisible();
  expect((await apiState()).db.residents.find((r) => r.id === resident(13))).toMatchObject({ institution: "KNUST", emergency_contact_name: "Kojo Portal" });

  // A student is not staff: every Phase 4 staff page is hidden.
  for (const path of ["/allocations", "/check-in", "/residents", "/announcements", `/residents/${resident(13)}`]) {
    await open(page, `${HOSTEL}${path}`);
    await expect(page.getByRole("heading", { level: 1, name: /Bed allocation|Check-in|Residents|Announcements|Esi Portal/ })).toHaveCount(0);
  }
});

test("staff without the permissions cannot open the Phase 4 pages", async ({ page, context }) => {
  await signIn(context, "accounts");
  for (const path of ["/allocations", "/check-in", "/residents", "/announcements"]) {
    await open(page, `${HOSTEL}${path}`);
    await expect(page.getByText(NOT_FOUND)).toBeVisible();
  }
  await signIn(context, "desk");
  await open(page, `${HOSTEL}/allocations`);
  await expect(page.getByRole("heading", { level: 1, name: "Bed allocation" })).toBeVisible();
  await expect(page.getByRole("button", { name: "Assign bed" })).toHaveCount(0);
  await expect(page.getByRole("button", { name: "Move" })).toHaveCount(0);
  await open(page, `${HOSTEL}/announcements`);
  await expect(page.getByText(NOT_FOUND)).toBeVisible();
});
