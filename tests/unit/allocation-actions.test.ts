import { beforeEach, describe, expect, it, vi } from "vitest";

// Phase 4, task 10. Staff bed, check-in and announcement actions; the student's profile action.
const TENANT = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa";
const RES = "90000000-0000-4000-8000-000000000001";
const ALLOC = "b0000000-0000-4000-8000-000000000001";
const BED = "40000000-0000-4000-8000-000000000001";
const PERIOD = "10000000-0000-4000-8000-000000000001";

const h = vi.hoisted(() => ({
  access: null as null | { tenantId: string; slug: string; name: string; role: string; permissions: string[] },
  surface: "app",
  session: vi.fn(async () => ({ id: "user" })),
  sessionUser: vi.fn(async () => ({ id: "student" }) as null | { id: string }),
  site: { tenant: { id: "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa", status: "active", slug: "hostel-a" }, mode: "slug" } as unknown,
  revalidate: vi.fn(),
  rpc: vi.fn(),
  owned: { data: { id: "x" } as unknown, error: null as null | { code: string } },
  write: { data: [{ id: "new" }] as unknown, error: null as null | { code: string } },
  calls: [] as { table: string; op: string; payload?: unknown; filters: [string, unknown][] }[],
}));

vi.mock("server-only", () => ({}));
vi.mock("next/cache", () => ({ revalidatePath: h.revalidate, updateTag: vi.fn(), cacheLife: vi.fn(), cacheTag: vi.fn() }));
vi.mock("@/lib/server/auth", () => ({ requireStaffSession: h.session, getSessionUser: h.sessionUser }));
vi.mock("@/lib/server/tenant/context", () => ({ getTenantContext: async () => ({ surface: h.surface }) }));
vi.mock("@/lib/server/tenant/site", () => ({ getSiteTenant: async () => h.site, sitePath: (_s: unknown, p: string) => `/sites/hostel-a${p}` }));
vi.mock("@/lib/server/authz", async () => {
  const { hasPermission } = await import("@/lib/permissions");
  class AuthorizationError extends Error {}
  return {
    AuthorizationError,
    requireTenantMember: async () => {
      if (!h.access) throw new AuthorizationError("Not found");
      return h.access;
    },
    requirePermission: (access: never, permission: never) => {
      if (!hasPermission(access, permission)) throw new AuthorizationError("Forbidden");
    },
  };
});
vi.mock("@/lib/server/supabase/server", () => ({
  createSupabaseServerClient: async () => ({
    rpc: h.rpc,
    from(table: string) {
      const call = { table, op: "select", payload: undefined as unknown, filters: [] as [string, unknown][] };
      h.calls.push(call);
      const query = {
        select: () => query,
        insert(payload: unknown) { call.op = "insert"; call.payload = payload; return query; },
        update(payload: unknown) { call.op = "update"; call.payload = payload; return query; },
        delete() { call.op = "delete"; return query; },
        eq(column: string, value: unknown) { call.filters.push([column, value]); return query; },
        is(column: string, value: unknown) { call.filters.push([column, value]); return query; },
        not(column: string, _op: string, value: unknown) { call.filters.push([`not ${column}`, value]); return query; },
        maybeSingle: async () => h.owned,
        then(resolve: (value: unknown) => unknown) { return Promise.resolve(h.write).then(resolve); },
      };
      return query;
    },
  }),
}));

import {
  assignBed,
  checkInStudent,
  checkOutStudent,
  deleteAnnouncementDraft,
  markNoShow,
  moveBed,
  releaseBed,
  saveAnnouncement,
  withdrawAnnouncement,
  type StaffFormState,
} from "@/lib/server/actions/allocation-actions";
import { updateMyProfile, type ProfileFormState } from "@/lib/server/actions/resident-profile-actions";

const idle: StaffFormState = { status: "idle" };
const form = (fields: Record<string, string>) => {
  const data = new FormData();
  for (const [key, value] of Object.entries(fields)) data.set(key, value);
  return data;
};
const staff = (...permissions: string[]) => ({ tenantId: TENANT, slug: "hostel-a", name: "A", role: "staff", permissions });

beforeEach(() => {
  h.access = null;
  h.surface = "app";
  h.rpc.mockReset().mockResolvedValue({ data: null, error: null });
  h.owned = { data: { id: "x" }, error: null };
  h.write = { data: [{ id: "new" }], error: null };
  h.calls = [];
  h.revalidate.mockReset();
  h.sessionUser.mockResolvedValue({ id: "student" });
});

describe("bed actions", () => {
  it("refuses without allocations.manage and never calls the RPC", async () => {
    h.access = staff("allocations.read", "checkin.manage");
    const result = await assignBed("hostel-a", idle, form({ reservationId: RES, bedId: BED }));
    expect(result.message).toMatch(/permission/);
    expect(h.rpc).not.toHaveBeenCalled();
  });

  it("checks the reservation belongs to the hostel in the URL before assigning", async () => {
    h.access = staff("allocations.manage");
    h.owned = { data: null, error: null };
    const result = await assignBed("hostel-a", idle, form({ reservationId: RES, bedId: BED }));
    expect(result.message).toMatch(/no longer exists/);
    expect(h.calls[0]).toMatchObject({ table: "reservations", filters: [["tenant_id", TENANT], ["id", RES]] });
    expect(h.rpc).not.toHaveBeenCalled();
  });

  it("assigns a bed with an optional override reason", async () => {
    h.access = staff("allocations.manage");
    const result = await assignBed("hostel-a", idle, form({ reservationId: RES, bedId: BED, overrideReason: "Upgrade agreed" }));
    expect(h.rpc).toHaveBeenCalledWith("assign_bed", { p_reservation_id: RES, p_bed_id: BED, p_override_reason: "Upgrade agreed" });
    expect(result).toMatchObject({ status: "success", message: "Bed assigned." });
    expect(h.revalidate).toHaveBeenCalledWith("/t/hostel-a", "layout");
  });

  it("explains a bed taken a moment ago (AS409 and 23P01) without raw database text", async () => {
    h.access = staff("allocations.manage");
    for (const code of ["AS409", "23P01"]) {
      h.rpc.mockResolvedValueOnce({ data: null, error: { code, message: "raw bed_allocations_no_double_booking" } });
      const result = await assignBed("hostel-a", idle, form({ reservationId: RES, bedId: BED }));
      expect(result.status).toBe("error");
      expect(result.message).toMatch(/just assigned to someone else/);
      expect(result.message).not.toContain("raw");
    }
  });

  it("asks for a reason when the bed is in another room type", async () => {
    h.access = staff("allocations.manage");
    h.rpc.mockResolvedValueOnce({ data: null, error: { code: "22023" } });
    const result = await assignBed("hostel-a", idle, form({ reservationId: RES, bedId: BED }));
    expect(result.message).toMatch(/different room type/);
  });

  it("validates the move reason before calling move_bed", async () => {
    h.access = staff("allocations.manage");
    const bad = await moveBed("hostel-a", idle, form({ id: ALLOC, bedId: BED, reason: "x" }));
    expect(bad.fieldErrors?.reason).toBeTruthy();
    const ok = await moveBed("hostel-a", idle, form({ id: ALLOC, bedId: BED, reason: "Window bed" }));
    expect(h.rpc).toHaveBeenCalledWith("move_bed", { p_allocation_id: ALLOC, p_new_bed_id: BED, p_reason: "Window bed" });
    expect(ok.status).toBe("success");
  });

  it("releases a bed and explains an occupied one", async () => {
    h.access = staff("allocations.manage");
    h.rpc.mockResolvedValueOnce({ data: null, error: { code: "55000" } });
    const result = await releaseBed("hostel-a", idle, form({ id: ALLOC, reason: "Room change" }));
    expect(result.message).toMatch(/check them out instead/);
  });
});

describe("check-in actions", () => {
  it("requires checkin.manage", async () => {
    h.access = staff("allocations.manage");
    const result = await checkInStudent("hostel-a", idle, form({ id: ALLOC, idSighted: "on" }));
    expect(result.message).toMatch(/permission/);
  });

  it("requires the ID check before calling the RPC", async () => {
    h.access = staff("checkin.manage");
    const result = await checkInStudent("hostel-a", idle, form({ id: ALLOC }));
    expect(result.fieldErrors?.idSighted).toMatch(/seen the student's ID/);
    expect(h.rpc).not.toHaveBeenCalled();
  });

  it("sends the checklist and explains the payment threshold (AS402)", async () => {
    h.access = staff("checkin.manage");
    h.rpc.mockResolvedValueOnce({ data: null, error: { code: "AS402" } });
    const result = await checkInStudent("hostel-a", idle, form({ id: ALLOC, idSighted: "on", keysIssued: "on", notes: "With parent" }));
    expect(h.rpc).toHaveBeenCalledWith("check_in", {
      p_allocation_id: ALLOC,
      p_checklist: { id_sighted: true, keys_issued: true, room_condition: null },
      p_notes: "With parent",
      p_override_reason: null,
    });
    expect(result.message).toMatch(/hostel admin can check the student in with a reason/);
  });

  it("converts the damage amount to pesewas on check-out", async () => {
    h.access = staff("checkin.manage");
    await checkOutStudent("hostel-a", idle, form({ id: ALLOC, keysReturned: "on", damage: "150.50" }));
    expect(h.rpc).toHaveBeenCalledWith("check_out", expect.objectContaining({ p_damage_minor: 15050 }));
  });

  it("explains a no-show marked too early", async () => {
    h.access = staff("checkin.manage");
    h.rpc.mockResolvedValueOnce({ data: null, error: { code: "55000" } });
    const result = await markNoShow("hostel-a", idle, form({ id: ALLOC }));
    expect(result.message).toMatch(/7 days after the stay starts/);
  });
});

describe("announcement actions", () => {
  const notice = { title: "Water outage", body: "Water is off on Monday.", audience: "all_residents" };

  it("requires announcements.manage", async () => {
    h.access = staff("checkin.manage");
    const result = await saveAnnouncement("hostel-a", idle, form(notice));
    expect(result.message).toMatch(/permission/);
  });

  it("needs a period for a period audience", async () => {
    h.access = staff("announcements.manage");
    const result = await saveAnnouncement("hostel-a", idle, form({ ...notice, audience: "period" }));
    expect(result.fieldErrors?.periodId).toBe("Choose a period");
  });

  it("saves a draft with the tenant from the membership", async () => {
    h.access = staff("announcements.manage");
    const result = await saveAnnouncement("hostel-a", idle, form({ ...notice, tenant_id: "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb" }));
    expect(h.calls[0]).toMatchObject({ table: "announcements", op: "insert" });
    expect(h.calls[0].payload).toMatchObject({ tenant_id: TENANT, published_at: null, booking_period_id: null });
    expect(result.message).toBe("Draft saved.");
  });

  it("publishes to one period with an end date", async () => {
    h.access = staff("announcements.manage");
    const result = await saveAnnouncement("hostel-a", idle,
      form({ ...notice, audience: "period", periodId: PERIOD, publish: "on", expiresOn: "2099-01-31" }));
    expect(h.calls[0].payload).toMatchObject({ booking_period_id: PERIOD, expires_at: "2099-01-31T23:59:59Z" });
    expect((h.calls[0].payload as { published_at: string }).published_at).toBeTruthy();
    expect(result.message).toBe("Announcement published.");
  });

  it("withdraws only published announcements and deletes only drafts", async () => {
    h.access = staff("announcements.manage");
    await withdrawAnnouncement("hostel-a", idle, form({ id: PERIOD }));
    expect(h.calls[0].filters).toContainEqual(["not published_at", null]);
    h.write = { data: [], error: null };
    const result = await deleteAnnouncementDraft("hostel-a", idle, form({ id: PERIOD }));
    expect(h.calls[1].filters).toContainEqual(["published_at", null]);
    expect(result.message).toMatch(/Only drafts can be deleted/);
  });
});

describe("student profile action", () => {
  const prev: ProfileFormState = { status: "idle" };

  it("sends no resident id: the hostel comes from the site and the student from the session", async () => {
    await updateMyProfile(prev, form({
      site: "hostel-a", residentId: "60000000-0000-4000-8000-0000000000a2", phone: "024 123 4567",
      emergencyName: "Ama Mensah", emergencyPhone: "0241112222", emergencyRelationship: "Mother",
    }));
    expect(h.rpc).toHaveBeenCalledWith("update_my_resident_profile", {
      p_tenant_id: TENANT,
      p_phone_e164: "+233241234567",
      p_institution: null,
      p_programme: null,
      p_level: null,
      p_emergency_contact_name: "Ama Mensah",
      p_emergency_contact_phone: "+233241112222",
      p_emergency_contact_relationship: "Mother",
    });
  });

  it("needs both the emergency contact's name and phone", async () => {
    const result = await updateMyProfile(prev, form({ site: "hostel-a", emergencyName: "Ama" }));
    expect(result.fieldErrors?.emergencyPhone).toBeTruthy();
    expect(h.rpc).not.toHaveBeenCalled();
  });

  it("asks a signed-out student to sign in", async () => {
    h.sessionUser.mockResolvedValueOnce(null);
    const result = await updateMyProfile(prev, form({ site: "hostel-a" }));
    expect(result.message).toMatch(/Sign in again/);
  });

  it("does not reveal whether a student exists at another hostel", async () => {
    h.rpc.mockResolvedValueOnce({ data: null, error: { code: "42501" } });
    const result = await updateMyProfile(prev, form({ site: "hostel-a" }));
    expect(result.message).toBe("We could not find a booking for you at this hostel.");
  });
});
