// TEST ONLY. A small in-memory stand-in for the Supabase HTTP API, so the real staff and platform
// screens and server actions can run in a browser without keys or Docker. It holds made-up data.
// It does NOT prove row level security: that is covered by the pgTAP suite on the real schema.
import http from "node:http";
import { randomUUID } from "node:crypto";

const PORT = Number(process.env.FAKE_SUPABASE_PORT ?? 54399);
const T = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa";
const S = "cccccccc-cccc-4ccc-8ccc-cccccccccccc";
const id = (suffix) => `00000000-0000-4000-8000-0000000000${suffix}`;
const USERS = { platform: id("e1"), admin: id("a1"), manager: id("a2"), desk: id("a3"), pricer: id("a4"), accounts: id("a5"), suspended: id("c1"), student: id("d1"), reviewer: id("a6") };
const SET = { desk: "90000000-0000-4000-8000-000000000001", manager: "90000000-0000-4000-8000-000000000002", pricer: "90000000-0000-4000-8000-000000000003", accounts: "90000000-0000-4000-8000-000000000004" };
const CATALOG = ["inventory.read", "inventory.manage", "pricing.manage", "settings.read", "settings.manage", "staff.manage", "audit.read", "bookings.read", "bookings.review", "bookings.cancel", "residents.read",
  "residents.read_sensitive", "residents.manage", "allocations.read", "allocations.manage", "checkin.manage", "announcements.manage"];

let db;
const objects = new Map();

function seed() {
  objects.clear();
  const member = (key, role, set, tenant = T) => ({
    id: randomUUID(), tenant_id: tenant, user_id: USERS[key], role, status: "active", permission_set_id: set, invited_email: `${key}@alder.test`, accepted_at: "2026-01-01T00:00:00Z", created_at: "2026-01-01T00:00:00Z",
  });
  const profile = (tenant, name, published) => ({
    tenant_id: tenant, display_name: name, tagline: "A place to live.", about: null, logo_path: null, hero_image_path: null, primary_color: "#234536", accent_color: null,
    contact_phone: null, whatsapp_phone: null, contact_email: null, address: null, digital_address: null, landmark_directions: null, map_url: null, policies_md: null, terms_md: null, is_published: published,
  });
  db = {
    tenants: [
      { id: T, name: "Alder House", legal_name: null, slug: "alder-house", reference_prefix: "ALD", status: "active", suspended_at: null, suspension_reason: null, created_at: "2026-10-26T10:00:00Z" },
      { id: S, name: "Closed Hostel", legal_name: null, slug: "closed-hostel", reference_prefix: "CLO", status: "suspended", suspended_at: "2026-11-01T10:00:00Z", suspension_reason: "Unpaid", created_at: "2026-10-26T10:00:00Z" },
    ],
    tenant_domains: [],
    platform_admins: [{ user_id: USERS.platform }],
    tenant_profiles: [profile(T, "Alder House", true), profile(S, "Closed Hostel", true)],
    tenant_settings: [{ tenant_id: T, hold_duration_hours: 120, hold_extension_max: 1, deposit_policy: "fixed", deposit_value: 0, min_paid_percent_for_checkin: 100, require_payment_before_allocation: false, student_id_required: false, gender_policy_enforced: false }],
    permission_sets: [
      { id: SET.desk, tenant_id: null, key: "front_desk", name: "Front Desk", description: "Arrivals and check-in.", permissions: ["inventory.read", "bookings.read", "residents.read", "residents.read_sensitive", "allocations.read", "checkin.manage"], is_system: true },
      { id: SET.manager, tenant_id: null, key: "manager", name: "Manager", description: "Day-to-day running.", permissions: ["inventory.read", "inventory.manage", "settings.read", "audit.read", "bookings.read", "bookings.review", "bookings.cancel", "residents.read", "allocations.read", "allocations.manage", "announcements.manage"], is_system: true },
      { id: SET.pricer, tenant_id: T, key: "pricing", name: "Pricing", description: null, permissions: ["pricing.manage"], is_system: false },
      { id: SET.accounts, tenant_id: null, key: "accounts", name: "Accounts", description: null, permissions: ["finance.read"], is_system: true },
    ],
    user_profiles: [{ id: USERS.admin, display_name: "Abena Owusu" }, { id: USERS.manager, display_name: "Kojo Manager" }],
    tenant_memberships: [
      member("admin", "hostel_admin", null),
      member("manager", "staff", SET.manager),
      member("desk", "staff", SET.desk),
      member("pricer", "staff", SET.pricer),
      member("accounts", "staff", SET.accounts),
      member("suspended", "hostel_admin", null, S),
    ],
    booking_periods: [],
    room_types: [],
    room_type_photos: [],
    rooms: [],
    beds: [],
    bed_blocks: [],
    room_type_prices: [],
    booking_requests: [],
    reservations: [],
    residents: [],
    bed_allocations: [],
    announcements: [],
    // Made-up bookings for the lookup page, kept apart so submitted references stay predictable.
    lookup_bookings: [
      ["ALD-SUBM1T", "submitted"], ["ALD-REV1EW", "under_review"], ["ALD-WA1TL5", "waitlisted"], ["ALD-APPR0V", "approved"], ["ALD-C0NF1R", "confirmed"],
      ["ALD-CHECK1", "checked_in"], ["ALD-REJECT", "rejected"], ["ALD-CANCEL", "cancelled"], ["ALD-LAPSED", "lapsed"],
    ].map(([reference, status]) => ({ tenant_id: T, reference, status, email: "ama@example.com", phone: "+233241234567" }))
      .concat([{ tenant_id: S, reference: "CLO-7K3Q9P", status: "approved", email: "kofi@example.com", phone: "+233201234567" }]),
    lookup_hits: {},
  };
}
seed();

const subject = (req) => {
  try {
    return JSON.parse(Buffer.from((req.headers.authorization ?? "").split(" ")[1].split(".")[1], "base64url").toString()).sub ?? null;
  } catch {
    return null;
  }
};
const send = (res, value, status = 200, headers = {}) => {
  res.writeHead(status, { "content-type": "application/json", ...headers });
  res.end(JSON.stringify(value));
};
const fail = (res, status, code) => send(res, { code, message: code, details: null, hint: null }, status);
const refuse = (code) => {
  throw code;
};

const activeMembership = (uid) => db.tenant_memberships.find((m) => m.user_id === uid && m.status === "active" && db.tenants.find((t) => t.id === m.tenant_id)?.status === "active");
const permissionsOf = (m) => (m.role === "hostel_admin" ? CATALOG : (db.permission_sets.find((s) => s.id === m.permission_set_id)?.permissions ?? []));
const has = (uid, permission) => {
  const m = activeMembership(uid);
  return Boolean(m) && permissionsOf(m).includes(permission);
};
const isPlatform = (uid) => uid === USERS.platform;
const canSeeRooms = (uid) => has(uid, "inventory.read") || has(uid, "inventory.manage");
const nextDay = (day) => new Date(Date.parse(`${day}T00:00:00Z`) + 86_400_000).toISOString().slice(0, 10);

function capacity(uid) {
  return canSeeRooms(uid) ? capacityRows() : [];
}

function capacityRows() {
  return db.booking_periods.filter((p) => p.status !== "archived").flatMap((p) =>
    db.room_types.map((t) => {
      const rooms = db.rooms.filter((r) => r.room_type_id === t.id && r.status !== "retired");
      const beds = rooms.flatMap((r) => db.beds.filter((b) => b.room_id === r.id && b.status !== "retired").map((b) => ({ ...b, ok: b.status === "active" && r.status === "active" })));
      const blocked = (b) => db.bed_blocks.some((x) => x.bed_id === b.id && !x.released_at && x.start <= p.ends_on && x.end >= p.starts_on);
      return {
        room_type_id: t.id,
        booking_period_id: p.id,
        total_beds: beds.length,
        out_of_service_beds: beds.filter((b) => !b.ok).length,
        blocked_beds: beds.filter((b) => b.ok && blocked(b)).length,
        sellable_beds: beds.filter((b) => b.ok && !blocked(b)).length,
      };
    }),
  );
}

// What room_type_public_offers returns on the real schema (pgTAP 028 covers the real function).
function publicOffers(a) {
  const tenant = db.tenants.find((t) => t.id === a.p_tenant_id);
  const profile = db.tenant_profiles.find((p) => p.tenant_id === a.p_tenant_id);
  if (tenant?.status !== "active" || !profile?.is_published) return [];
  const settings = db.tenant_settings.find((s) => s.tenant_id === a.p_tenant_id);
  return db.room_type_prices.flatMap((price) => {
    const type = db.room_types.find((t) => t.id === price.room_type_id);
    const period = db.booking_periods.find((p) => p.id === price.booking_period_id);
    if (price.tenant_id !== a.p_tenant_id || !type?.is_published || period?.status !== "open") return [];
    const beds = db.rooms.filter((r) => r.room_type_id === type.id && r.status === "active").flatMap((r) => db.beds.filter((b) => b.room_id === r.id && b.status === "active")).length;
    return [{
      room_type_id: type.id, booking_period_id: period.id, period_name: period.name, period_kind: period.kind, starts_on: period.starts_on, ends_on: period.ends_on,
      amount_minor: price.amount_minor, deposit_minor: settings?.deposit_policy === "none" ? 0 : price.deposit_minor,
      availability: beds === 0 ? "full" : beds <= 3 ? "limited" : "available",
    }];
  }).sort((x, y) => x.starts_on.localeCompare(y.starts_on));
}

// Made-up public hostel content for tests/e2e-admin/public-site.spec.ts.
const TINY_WEBP = Buffer.from("UklGRiIAAABXRUJQVlA4IBYAAAAwAQCdASoBAAEADsD+JaQAA3AAAAAA", "base64");
function seedPublicSite() {
  const ref = (group, n) => `${group}0000000-0000-4000-8000-00000000000${n}`;
  const logo = `${T}/branding/logo-0001.webp`;
  const hero = `${T}/branding/hero-0001.webp`;
  const photo = `${T}/room-types/${ref(2, 1)}/photo-0001.webp`;
  for (const path of [logo, hero, photo]) objects.set(path, TINY_WEBP);
  Object.assign(db.tenant_profiles.find((p) => p.tenant_id === T), {
    tagline: "A calm place to study and live", about: "Ten minutes from campus.\n<b>Quiet</b> and secure.", logo_path: logo, hero_image_path: hero,
    primary_color: "#7a1f3d", accent_color: "#7a5e26", contact_phone: "+233241234567", whatsapp_phone: "+233241234567", contact_email: "hello@alder.example.com",
    address: "12 Legon Road, Accra", digital_address: "GA-123-4567", landmark_directions: "Behind the main bus stop", map_url: "https://maps.example.com/alder",
    policies_md: "Quiet hours start at 22:00.\n<script>window.__xss = 1</script>\n**Not bold**", terms_md: "Deposits are explained at booking.",
  });
  const period = (n, name, kind, starts_on, ends_on, status) => ({ id: ref(1, n), tenant_id: T, name, kind, starts_on, ends_on, status, booking_opens_at: null, booking_closes_at: null });
  db.booking_periods = [
    period(1, "2040/41 Academic Year", "academic_year", "2040-09-01", "2041-07-31", "open"),
    period(2, "Vacation 2041", "vacation", "2041-08-01", "2041-08-31", "open"),
    period(3, "Draft period", "semester", "2042-01-01", "2042-05-31", "draft"),
  ];
  const type = (n, name, slug, occupancy, gender_policy, is_published) => ({
    id: ref(2, n), tenant_id: T, name, slug, description: `${name} with a desk and wardrobe.`, occupancy, gender_policy, amenities: ["Wi-Fi", "Study desk"], is_published, sort_order: n,
  });
  db.room_types = [type(1, "Two in a room", "two-in-a-room", 6, "any", true), type(2, "Single room", "single-room", 2, "female", true), type(3, "Four in a room", "four-in-a-room", 4, "male", true), type(4, "Hidden room", "hidden-room", 2, "any", false)];
  db.room_type_photos = [{ id: ref(5, 1), tenant_id: T, room_type_id: ref(2, 1), storage_path: photo, alt_text: "Two beds by a bright window", sort_order: 0 }];
  db.rooms = [1, 2, 4].map((n) => ({ id: ref(3, n), tenant_id: T, room_type_id: ref(2, n), label: `R-${n}`, block: null, floor: null, gender_policy_override: null, status: "active", notes: null }));
  db.beds = [[1, 5], [2, 2], [4, 2]].flatMap(([n, beds]) => Array.from({ length: beds }, (_, i) => ({ id: randomUUID(), tenant_id: T, room_id: ref(3, n), label: `B${i + 1}`, status: "active" })));
  const price = (n, p, amount_minor, deposit_minor) => ({ id: randomUUID(), tenant_id: T, room_type_id: ref(2, n), booking_period_id: ref(1, p), amount_minor, deposit_minor, currency: "GHS" });
  db.room_type_prices = [price(1, 1, 450000, 100000), price(2, 1, 800000, 0), price(3, 1, 300000, 50000), price(4, 1, 100000, 0), price(1, 2, 60000, 0), price(1, 3, 99900, 0)];
}

// Made-up bookings for the staff queue (the real RPCs are covered by pgTAP 022, 023 and 021).
function seedBookings() {
  db.tenant_memberships.push({ id: randomUUID(), tenant_id: T, user_id: USERS.reviewer, role: "staff", status: "active", permission_set_id: "90000000-0000-4000-8000-000000000005", invited_email: "reviewer@alder.test", accepted_at: "2026-01-01T00:00:00Z", created_at: "2026-01-01T00:00:00Z" });
  db.permission_sets.push({ id: "90000000-0000-4000-8000-000000000005", tenant_id: T, key: "review_only", name: "Review only", description: null, permissions: ["bookings.read", "bookings.review"], is_system: false });
  const uuid = (group, n) => `${group}0000000-0000-4000-8000-0000000000${String(n).padStart(2, "0")}`;
  const hours = (n) => new Date(Date.now() + n * 3_600_000).toISOString();
  const rows = [
    [1, "submitted", 1], [2, "under_review", 1], [3, "waitlisted", 1], [4, "approved", 1, "held", hours(50)], [5, "approved", 1, "held", hours(-2)],
    [6, "approved", 1, "confirmed"], [7, "rejected", 1], [8, "submitted", 3], [9, "submitted", 1, null, null, "1"],
  ];
  for (const [n, status, room, held, expires, past] of rows) {
    db.residents.push({ id: uuid(6, n), tenant_id: T, user_id: null, full_name: `Student ${n}`, email: `student${n}@example.com`, phone_e164: "+233241234567", institution: "University of Ghana", programme: "Nursing", level: "200", status: "applicant" });
    db.booking_requests.push({
      id: uuid(7, n), tenant_id: T, reference: `ALD-REQ0${String(n).padStart(2, "0")}`, status, resident_id: uuid(6, n), room_type_id: uuid(2, room).replace(/0000000000(\d\d)$/, (_, d) => `00000000000${Number(d)}`),
      booking_period_id: past ? "10000000-0000-4000-8000-000000000009" : "10000000-0000-4000-8000-000000000001", quoted_amount_minor: 450000, quoted_deposit_minor: 100000,
      student_note: n === 1 ? "Near the library please" : null, submitted_at: hours(-100 + n), decided_at: ["approved", "rejected"].includes(status) ? hours(-5) : null,
      decision_reason: status === "rejected" ? "Details were incomplete" : null, cancel_reason: null, idempotency_key: randomUUID(),
    });
    if (held) db.reservations.push({ id: uuid(8, n), tenant_id: T, booking_request_id: uuid(7, n), room_type_id: db.booking_requests.at(-1).room_type_id, booking_period_id: db.booking_requests.at(-1).booking_period_id, status: held, hold_expires_at: expires ?? null, extensions_used: 0 });
  }
  db.booking_periods.push({ id: "10000000-0000-4000-8000-000000000009", tenant_id: T, name: "Past term", kind: "semester", starts_on: "2020-01-01", ends_on: "2020-05-01", status: "closed", booking_opens_at: null, booking_closes_at: null });
}

const liveHolds = (type, period) => db.reservations.filter((r) => r.room_type_id === type && r.booking_period_id === period && (["confirmed", "fulfilled"].includes(r.status) || (r.status === "held" && r.hold_expires_at > new Date().toISOString()))).length;

function availabilityRows(uid) {
  if (!canSeeRooms(uid) && !has(uid, "bookings.read")) return [];
  return capacityRows().map((c) => {
    const reserved = liveHolds(c.room_type_id, c.booking_period_id);
    return { room_type_id: c.room_type_id, booking_period_id: c.booking_period_id, sellable_beds: c.sellable_beds, reserved_beds: reserved, remaining_beds: Math.max(c.sellable_beds - reserved, 0), overcommitted: reserved > c.sellable_beds };
  });
}

const staffRequest = (requestId, permission, uid) => {
  const r = db.booking_requests.find((x) => x.id === requestId);
  if (!r || !has(uid, permission)) refuse("42501");
  return r;
};
const staffHold = (reservationId, uid) => {
  const r = db.reservations.find((x) => x.id === reservationId);
  if (!r || !has(uid, "bookings.review")) refuse("42501");
  if (r.status !== "held") refuse({ code: "55000", message: "wrong state" });
  return r;
};
const allowFrom = (r, statuses) => {
  if (!statuses.includes(r.status)) refuse({ code: "55000", message: "wrong state" });
};
const BOOKING_RPC = {
  room_type_availability: (_a, uid) => availabilityRows(uid),
  start_booking_review: (a, uid) => {
    const r = staffRequest(a.p_request_id, "bookings.review", uid);
    allowFrom(r, ["submitted", "under_review"]);
    r.status = "under_review";
    return r.status;
  },
  approve_booking_request: (a, uid) => {
    const r = staffRequest(a.p_request_id, "bookings.review", uid);
    allowFrom(r, ["submitted", "under_review", "waitlisted"]);
    const row = availabilityRows(uid).find((x) => x.room_type_id === r.room_type_id && x.booking_period_id === r.booking_period_id);
    if (!row || row.remaining_beds < 1) refuse({ code: "AS409", message: "no capacity" });
    const hold = { id: randomUUID(), tenant_id: r.tenant_id, booking_request_id: r.id, room_type_id: r.room_type_id, booking_period_id: r.booking_period_id, status: "held", hold_expires_at: new Date(Date.now() + 120 * 3_600_000).toISOString(), extensions_used: 0 };
    db.reservations.push(hold);
    Object.assign(r, { status: "approved", decided_at: new Date().toISOString() });
    return [{ approved_request_id: r.id, new_reservation_id: hold.id, hold_until: hold.hold_expires_at }];
  },
  reject_booking_request: (a, uid) => {
    const r = staffRequest(a.p_request_id, "bookings.review", uid);
    allowFrom(r, ["under_review", "waitlisted"]);
    Object.assign(r, { status: "rejected", decision_reason: a.p_reason, decided_at: new Date().toISOString() });
    return r.status;
  },
  waitlist_booking_request: (a, uid) => {
    const r = staffRequest(a.p_request_id, "bookings.review", uid);
    allowFrom(r, ["submitted", "under_review"]);
    r.status = "waitlisted";
    return r.status;
  },
  cancel_booking_request: (a, uid) => {
    const r = staffRequest(a.p_request_id, "bookings.cancel", uid);
    allowFrom(r, ["approved"]);
    const hold = db.reservations.find((x) => x.booking_request_id === r.id);
    Object.assign(hold, { status: "cancelled", end_reason: a.p_reason });
    Object.assign(r, { status: "cancelled", cancel_reason: a.p_reason });
    return r.status;
  },
  extend_hold: (a, uid) => {
    const hold = staffHold(a.p_reservation_id, uid);
    if (hold.extensions_used >= 1) refuse({ code: "55000", message: "used" });
    if (a.p_hours > 120) refuse({ code: "22023", message: "too long" });
    const from = Math.max(Date.parse(hold.hold_expires_at), Date.now());
    Object.assign(hold, { hold_expires_at: new Date(from + a.p_hours * 3_600_000).toISOString(), extensions_used: hold.extensions_used + 1 });
    return hold.hold_expires_at;
  },
  confirm_reservation: (a, uid) => {
    const hold = staffHold(a.p_reservation_id, uid);
    hold.status = "confirmed";
    return hold.status;
  },
};

// The behaviour of lookup_booking the page depends on (pgTAP 025 covers the real function).
function lookupBooking(a) {
  if (!/^[0-9a-f]{64}$/.test(a.p_client_key ?? "")) refuse("22023");
  db.lookup_hits[a.p_client_key] = (db.lookup_hits[a.p_client_key] ?? 0) + 1;
  if (db.lookup_hits[a.p_client_key] > 5) return [{ outcome: "rate_limited", booking_status: null }];
  const reference = a.p_reference.toUpperCase().replace(/\s/g, "");
  const booking = db.lookup_bookings.find((b) => b.tenant_id === a.p_tenant_id && b.reference === reference && (a.p_contact.includes("@") ? b.email === a.p_contact : b.phone === a.p_contact));
  return booking ? [{ outcome: "found", booking_status: booking.status }] : [{ outcome: "not_found", booking_status: null }];
}

// The parts of submit_booking_request the form depends on (pgTAP 020 covers the real function).
function submitBooking(a, uid) {
  if (!uid) refuse("42501");
  const mine = db.booking_requests.filter((r) => r.user_id === uid && r.tenant_id === a.p_tenant_id);
  const row = (r, created) => [{ request_id: r.id, booking_reference: r.reference, request_status: r.status, created }];
  const retry = mine.find((r) => r.idempotency_key === a.p_idempotency_key);
  if (retry) return row(retry, false);
  const settings = db.tenant_settings.find((s) => s.tenant_id === a.p_tenant_id);
  if (settings?.student_id_required && !a.p_student_id_number) refuse({ code: "22023", message: "enter your student ID number" });
  if (settings?.gender_policy_enforced && !a.p_gender) refuse({ code: "22023", message: "choose a gender" });
  if (mine.some((r) => r.booking_period_id === a.p_booking_period_id)) refuse({ code: "23505", message: "you already have a booking request for this period" });
  const request = {
    id: randomUUID(), tenant_id: a.p_tenant_id, user_id: uid, reference: `ALD-7K3Q${db.booking_requests.length}P`, status: "submitted",
    booking_period_id: a.p_booking_period_id, room_type_id: a.p_room_type_id, idempotency_key: a.p_idempotency_key, full_name: a.p_full_name, phone: a.p_phone_e164, note: a.p_student_note,
  };
  db.booking_requests.push(request);
  return row(request, true);
}

function importInventory(a, uid) {
  if (!has(uid, "inventory.manage")) refuse("42501");
  const errors = [];
  const plan = [];
  for (const row of a.p_rows) {
    const type = db.room_types.find((t) => t.slug === row.room_type.toLowerCase() || t.name.toLowerCase() === row.room_type.toLowerCase());
    if (!type) errors.push({ line: row.line, field: "room_type", message: "No room type with this name. Add it first." });
    if (db.rooms.some((r) => r.label.toLowerCase() === row.room.toLowerCase())) errors.push({ line: row.line, field: "room", message: "This room already exists." });
    if (type && row.beds.length > type.occupancy) errors.push({ line: row.line, field: "beds", message: `This room type allows ${type.occupancy} bed(s) per room.` });
    if (type) plan.push({ type, row });
  }
  if (errors.length) return { ok: false, dry_run: a.p_dry_run, rooms: 0, beds: 0, by_type: [], error_count: errors.length, errors };
  const by = new Map();
  for (const { type, row } of plan) {
    const entry = by.get(type.name) ?? { room_type: type.name, rooms: 0, beds: 0 };
    entry.rooms += 1;
    entry.beds += row.beds.length;
    by.set(type.name, entry);
    if (!a.p_dry_run) {
      const roomId = randomUUID();
      db.rooms.push({ id: roomId, tenant_id: T, room_type_id: type.id, label: row.room, block: row.block || null, floor: row.floor || null, gender_policy_override: null, status: "active", notes: null });
      for (const label of row.beds) db.beds.push({ id: randomUUID(), tenant_id: T, room_id: roomId, label, status: "active" });
    }
  }
  const list = [...by.values()];
  return { ok: true, dry_run: a.p_dry_run, rooms: plan.length, beds: list.reduce((n, x) => n + x.beds, 0), by_type: list, error_count: 0, errors: [] };
}

const requirePlatform = (uid) => {
  if (!isPlatform(uid)) refuse("42501");
};
const domain = (domainId) => db.tenant_domains.find((d) => d.id === domainId) ?? refuse("22023");
const invite = (tenant, email, role, set) => {
  if (db.tenant_memberships.some((m) => m.tenant_id === tenant && m.invited_email === email && m.status !== "revoked")) refuse("23505");
  const membershipId = randomUUID();
  db.tenant_memberships.push({ id: membershipId, tenant_id: tenant, user_id: null, role, status: "invited", permission_set_id: set, invited_email: email, accepted_at: null, created_at: new Date().toISOString() });
  return membershipId;
};
const resolved = (t) => (t && t.status !== "archived" ? [{ tenant_id: t.id, slug: t.slug, status: t.status }] : []);

// Phase 4 allocation RPCs (the real ones are covered by pgTAP 030-033).
const ALLOCATION_RPC = {
  block_bed: (a, uid) => {
    const bed = db.beds.find((b) => b.id === a.p_bed_id);
    if (!bed || !has(uid, "inventory.manage")) refuse({ code: "42501", message: "not allowed" });
    if (!a.p_reason || a.p_reason.trim().length < 3 || a.p_ends_on < a.p_starts_on) refuse({ code: "22023", message: "invalid" });
    const taken = (db.bed_allocations ?? []).some((x) => x.bed_id === bed.id && ["assigned", "occupied"].includes(x.status));
    if (taken) refuse({ code: "AS409", message: "allocated" });
    if (db.bed_blocks.some((x) => x.bed_id === bed.id && !x.released_at && x.start <= a.p_ends_on && x.end >= a.p_starts_on)) refuse({ code: "AS409", message: "blocked" });
    const row = { id: randomUUID(), tenant_id: bed.tenant_id, bed_id: bed.id, start: a.p_starts_on, end: a.p_ends_on, reason: a.p_reason.trim(), released_at: null };
    db.bed_blocks.push(row);
    return [{ block_id: row.id, overcommitted: false }];
  },
  release_bed_block: (a, uid) => {
    const row = db.bed_blocks.find((x) => x.id === a.p_block_id);
    if (!row || !has(uid, "inventory.manage")) refuse({ code: "42501", message: "not allowed" });
    if (row.released_at) refuse({ code: "55000", message: "released" });
    row.released_at = new Date().toISOString();
    return null;
  },
};

// Phase 4 screens (tasks 11-15). A current term around today, so arrivals and no-shows are real dates.
const P4 = "10000000-0000-4000-8000-000000000008";
const dayOffset = (n) => new Date(Date.now() + n * 86_400_000).toISOString().slice(0, 10);
const stayOf = (period) => `[${period.starts_on},${nextDay(period.ends_on)})`;
const rangeStart = (range) => range.slice(1, 11);

function seedPhase4() {
  const term = { id: P4, tenant_id: T, name: "Current term", kind: "semester", starts_on: dayOffset(-8), ends_on: dayOffset(120), status: "open", booking_opens_at: null, booking_closes_at: null };
  db.booking_periods.push(term);
  const uuid = (group, n) => `${group}0000000-0000-4000-8000-0000000000${n}`;
  const room1 = "30000000-0000-4000-8000-000000000001";
  const bedsR1 = db.beds.filter((b) => b.room_id === room1);
  const people = [
    [11, "Ama Arrives", null, "confirmed", "assigned", 0],
    [12, "Kofi Stays", null, "fulfilled", "occupied", 1],
    [13, "Esi Portal", USERS.student, "confirmed", "assigned", 2],
    [14, "Yaw Waiting", null, "held", null, null],
  ];
  for (const [n, name, user, hold, allocation, bed] of people) {
    db.residents.push({ id: uuid(6, n), tenant_id: T, user_id: user, full_name: name, email: `student${n}@example.com`, phone_e164: "+233241234567", institution: "University of Ghana", programme: "Nursing", level: "200", status: allocation === "occupied" ? "active" : "applicant",
      gender: "female", student_id_number: `UG-${n}`, emergency_contact_name: n === 13 ? "Kojo Portal" : null, emergency_contact_phone: n === 13 ? "+233200000013" : null, emergency_contact_relationship: n === 13 ? "Father" : null, blocked_reason: null, created_at: "2026-08-01T10:00:00Z" });
    db.booking_requests.push({ id: uuid(7, n), tenant_id: T, reference: `ALD-REQ0${n}`, status: "approved", resident_id: uuid(6, n), room_type_id: "20000000-0000-4000-8000-000000000001", booking_period_id: P4,
      quoted_amount_minor: 450000, quoted_deposit_minor: 100000, student_note: null, submitted_at: "2026-08-01T10:00:00Z", decided_at: "2026-08-02T10:00:00Z", decision_reason: null, cancel_reason: null, idempotency_key: randomUUID() });
    db.reservations.push({ id: uuid(8, n), tenant_id: T, booking_request_id: uuid(7, n), room_type_id: "20000000-0000-4000-8000-000000000001", booking_period_id: P4, status: hold,
      hold_expires_at: hold === "held" ? new Date(Date.now() + 50 * 3_600_000).toISOString() : null, confirmed_at: hold === "held" ? null : "2026-08-03T10:00:00Z", extensions_used: 0 });
    if (allocation) {
      db.bed_allocations.push({ id: uuid("b", n), tenant_id: T, reservation_id: uuid(8, n), bed_id: bedsR1[bed].id, resident_id: uuid(6, n), booking_period_id: P4, stay: stayOf(term), status: allocation,
        assigned_at: "2026-08-04T10:00:00Z", checked_in_at: allocation === "occupied" ? `${term.starts_on}T09:00:00Z` : null, checked_out_at: null });
    }
  }
  // Another hostel's resident, for the swapped-id checks.
  db.residents.push({ id: uuid(6, 99), tenant_id: S, user_id: null, full_name: "Other Hostel Student", email: "other@example.com", phone_e164: null, institution: null, programme: null, level: null, status: "applicant", blocked_reason: null, created_at: "2026-08-01T10:00:00Z" });
  db.announcements.push(
    { id: uuid("c", "01"), tenant_id: T, title: "Water off on Monday", body: "The water will be off from 9:00 to 12:00 on Monday.", audience: "all_residents", booking_period_id: null, published_at: "2026-08-05T10:00:00Z", expires_at: null, created_at: "2026-08-05T10:00:00Z" },
    { id: uuid("c", "02"), tenant_id: T, title: "Draft notice", body: "Not ready yet.", audience: "all_residents", booking_period_id: null, published_at: null, expires_at: null, created_at: "2026-08-06T10:00:00Z" },
  );
}

const liveAllocation = (bedId, except) => db.bed_allocations.some((x) => x.bed_id === bedId && x.id !== except && ["assigned", "occupied"].includes(x.status));
const staffAllocation = (allocationId, permission, uid) => {
  const row = db.bed_allocations.find((x) => x.id === allocationId);
  if (!row || !has(uid, permission)) refuse({ code: "42501", message: "not allowed" });
  return row;
};
const bedRoomType = (bedId) => db.rooms.find((r) => r.id === db.beds.find((b) => b.id === bedId)?.room_id)?.room_type_id;
const staffResident = (residentId, uid, extra) => {
  const row = db.residents.find((r) => r.id === residentId);
  if (!row || !has(uid, "residents.manage") || (extra && !has(uid, extra))) refuse({ code: "42501", message: "not allowed" });
  return row;
};
const ownResident = (tenantId, uid) => db.residents.find((r) => r.tenant_id === tenantId && r.user_id === uid);

const PHASE4_RPC = {
  assign_bed: (a, uid) => {
    const reservation = db.reservations.find((r) => r.id === a.p_reservation_id);
    if (!reservation || !has(uid, "allocations.manage")) refuse({ code: "42501", message: "not allowed" });
    if (!["held", "confirmed"].includes(reservation.status) || db.bed_allocations.some((x) => x.reservation_id === reservation.id && ["assigned", "occupied"].includes(x.status))) refuse({ code: "55000", message: "state" });
    if (liveAllocation(a.p_bed_id)) refuse({ code: "AS409", message: "taken" });
    if (bedRoomType(a.p_bed_id) !== reservation.room_type_id && !a.p_override_reason) refuse({ code: "22023", message: "room type" });
    const request = db.booking_requests.find((r) => r.id === reservation.booking_request_id);
    const period = db.booking_periods.find((p) => p.id === reservation.booking_period_id);
    const row = { id: randomUUID(), tenant_id: T, reservation_id: reservation.id, bed_id: a.p_bed_id, resident_id: request.resident_id, booking_period_id: period.id, stay: stayOf(period), status: "assigned", assigned_at: new Date().toISOString(), checked_in_at: null, checked_out_at: null };
    db.bed_allocations.push(row);
    return row.id;
  },
  move_bed: (a, uid) => {
    const row = staffAllocation(a.p_allocation_id, "allocations.manage", uid);
    if (!["assigned", "occupied"].includes(row.status)) refuse({ code: "55000", message: "state" });
    if (liveAllocation(a.p_new_bed_id, row.id)) refuse({ code: "AS409", message: "taken" });
    const moved = { ...row, id: randomUUID(), bed_id: a.p_new_bed_id };
    row.status = row.status === "occupied" ? "vacated" : "cancelled";
    db.bed_allocations.push(moved);
    return moved.id;
  },
  release_bed: (a, uid) => {
    const row = staffAllocation(a.p_allocation_id, "allocations.manage", uid);
    if (row.status !== "assigned") refuse({ code: "55000", message: "state" });
    row.status = "cancelled";
    return null;
  },
  check_in: (a, uid) => {
    const row = staffAllocation(a.p_allocation_id, "checkin.manage", uid);
    if (row.status !== "assigned") refuse({ code: "55000", message: "state" });
    if (!a.p_checklist?.id_sighted) refuse({ code: "22023", message: "id" });
    Object.assign(row, { status: "occupied", checked_in_at: new Date().toISOString() });
    db.reservations.find((r) => r.id === row.reservation_id).status = "fulfilled";
    db.residents.find((r) => r.id === row.resident_id).status = "active";
    return null;
  },
  check_out: (a, uid) => {
    const row = staffAllocation(a.p_allocation_id, "checkin.manage", uid);
    if (row.status !== "occupied") refuse({ code: "55000", message: "state" });
    Object.assign(row, { status: "vacated", checked_out_at: new Date().toISOString(), damage_minor: a.p_damage_minor });
    db.residents.find((r) => r.id === row.resident_id).status = "former";
    return null;
  },
  mark_no_show: (a, uid) => {
    const row = staffAllocation(a.p_allocation_id, "checkin.manage", uid);
    if (row.status !== "assigned" || dayOffset(0) < new Date(Date.parse(`${rangeStart(row.stay)}T00:00:00Z`) + 7 * 86_400_000).toISOString().slice(0, 10)) refuse({ code: "55000", message: "state" });
    row.status = "cancelled";
    db.reservations.find((r) => r.id === row.reservation_id).status = "cancelled";
    return null;
  },
  update_resident: (a, uid) => {
    const row = staffResident(a.p_resident_id, uid);
    Object.assign(row, { full_name: a.p_full_name, email: a.p_email, phone_e164: a.p_phone_e164, institution: a.p_institution, programme: a.p_programme, level: a.p_level });
    return null;
  },
  update_resident_sensitive: (a, uid) => {
    const row = staffResident(a.p_resident_id, uid, "residents.read_sensitive");
    Object.assign(row, { gender: a.p_gender, student_id_number: a.p_student_id_number, emergency_contact_name: a.p_emergency_contact_name, emergency_contact_phone: a.p_emergency_contact_phone, emergency_contact_relationship: a.p_emergency_contact_relationship });
    return null;
  },
  set_resident_blocked: (a, uid) => {
    const row = staffResident(a.p_resident_id, uid);
    if (a.p_blocked === (row.status === "blocked")) refuse({ code: "55000", message: "state" });
    Object.assign(row, { status: a.p_blocked ? "blocked" : "applicant", blocked_reason: a.p_blocked ? a.p_reason : null });
    return row.status;
  },
  get_resident_sensitive: (a, uid) => {
    const row = db.residents.find((r) => r.id === a.p_resident_id);
    if (!row || (row.user_id !== uid && !has(uid, "residents.read_sensitive"))) return [];
    return [{ resident_id: row.id, gender: row.gender ?? null, student_id_number: row.student_id_number ?? null, emergency_contact_name: row.emergency_contact_name ?? null, emergency_contact_phone: row.emergency_contact_phone ?? null, emergency_contact_relationship: row.emergency_contact_relationship ?? null }];
  },
  my_stays: (a, uid) => {
    if (!uid) refuse({ code: "42501", message: "not allowed" });
    const me = ownResident(a.p_tenant_id, uid);
    if (!me) return [];
    return db.booking_requests.filter((r) => r.resident_id === me.id).map((r) => {
      const hold = db.reservations.find((x) => x.booking_request_id === r.id);
      const allocation = hold && db.bed_allocations.find((x) => x.reservation_id === hold.id && x.status !== "cancelled");
      const bed = allocation && db.beds.find((b) => b.id === allocation.bed_id);
      const room = bed && db.rooms.find((x) => x.id === bed.room_id);
      const period = db.booking_periods.find((p) => p.id === r.booking_period_id);
      return {
        booking_request_id: r.id, reference: r.reference, request_status: r.status, submitted_at: r.submitted_at, decided_at: r.decided_at,
        room_type_name: db.room_types.find((t) => t.id === r.room_type_id)?.name ?? "Room", period_name: period?.name ?? "Period", period_starts_on: period?.starts_on, period_ends_on: period?.ends_on,
        quoted_amount_minor: r.quoted_amount_minor, quoted_deposit_minor: r.quoted_deposit_minor, currency: "GHS",
        reservation_status: hold?.status ?? null, hold_expires_at: hold?.hold_expires_at ?? null, confirmed_at: hold?.confirmed_at ?? null,
        allocation_status: allocation?.status ?? null, room_label: room?.label ?? null, room_block: room?.block ?? null, room_floor: room?.floor ?? null, bed_label: bed?.label ?? null,
        checked_in_at: allocation?.checked_in_at ?? null, checked_out_at: allocation?.checked_out_at ?? null,
      };
    });
  },
  update_my_resident_profile: (a, uid) => {
    const me = ownResident(a.p_tenant_id, uid);
    if (!me) refuse({ code: "42501", message: "not allowed" });
    Object.assign(me, { phone_e164: a.p_phone_e164, institution: a.p_institution, programme: a.p_programme, level: a.p_level, emergency_contact_name: a.p_emergency_contact_name, emergency_contact_phone: a.p_emergency_contact_phone, emergency_contact_relationship: a.p_emergency_contact_relationship });
    return null;
  },
};
const RPC = {  my_memberships: (_a, uid) =>
    db.tenant_memberships
      .filter((m) => m.user_id === uid && m.status === "active" && db.tenants.find((t) => t.id === m.tenant_id)?.status === "active")
      .map((m) => {
        const t = db.tenants.find((x) => x.id === m.tenant_id);
        return { tenant_id: t.id, slug: t.slug, name: t.name, role: m.role, permissions: permissionsOf(m) };
      }),
  am_i_platform_admin: (_a, uid) => isPlatform(uid),
  accept_my_invitations: () => 0,
  resolve_tenant_by_slug: (a) => resolved(db.tenants.find((t) => t.slug === a.p_slug)),
  resolve_tenant_by_host: (a) => {
    const d = db.tenant_domains.find((x) => x.hostname === a.p_host && x.status === "verified");
    return resolved(d && db.tenants.find((t) => t.id === d.tenant_id));
  },
  can_upload_public_asset: (a, uid) => (a.p_name.includes("/branding/") ? has(uid, "settings.manage") : has(uid, "inventory.manage")),
  room_type_capacity: (_a, uid) => capacity(uid),
  room_type_public_offers: publicOffers,
  submit_booking_request: submitBooking,
  lookup_booking: lookupBooking,
  ...BOOKING_RPC,
  ...ALLOCATION_RPC,
  ...PHASE4_RPC,
  booking_form_rules: (a) => {
    const s = db.tenant_settings.find((x) => x.tenant_id === a.p_tenant_id);
    return s ? [{ student_id_required: s.student_id_required, gender_required: s.gender_policy_enforced }] : [];
  },
  import_inventory: importInventory,
  invite_staff_member: (a, uid) => {
    if (!has(uid, "staff.manage")) refuse("42501");
    return invite(a.p_tenant_id, a.p_email, a.p_role, a.p_permission_set_id);
  },
  change_member_role: (a, uid) => {
    if (!has(uid, "staff.manage")) refuse("42501");
    const m = db.tenant_memberships.find((x) => x.id === a.p_membership_id);
    if (m.user_id === uid) refuse("42501");
    Object.assign(m, { role: a.p_role, permission_set_id: a.p_permission_set_id });
    return null;
  },
  revoke_membership: (a, uid) => {
    if (!has(uid, "staff.manage")) refuse("42501");
    db.tenant_memberships.find((x) => x.id === a.p_membership_id).status = "revoked";
    return null;
  },
  create_tenant: (a, uid) => {
    requirePlatform(uid);
    if (db.tenants.some((t) => t.slug === a.p_slug || t.reference_prefix === a.p_reference_prefix)) refuse("23505");
    const tenantId = randomUUID();
    db.tenants.push({ id: tenantId, name: a.p_name, legal_name: a.p_legal_name, slug: a.p_slug, reference_prefix: a.p_reference_prefix, status: "onboarding", suspended_at: null, suspension_reason: null, created_at: new Date().toISOString() });
    db.tenant_profiles.push({ ...db.tenant_profiles[0], tenant_id: tenantId, display_name: a.p_name, is_published: false });
    invite(tenantId, a.p_admin_email, "hostel_admin", null);
    return tenantId;
  },
  platform_hostel_admin_invitations: (a, uid) => {
    requirePlatform(uid);
    return db.tenant_memberships
      .filter((m) => m.tenant_id === a.p_tenant_id && m.role === "hostel_admin" && m.status !== "revoked")
      .map((m) => ({ membership_id: m.id, email: m.invited_email, status: m.status, accepted_at: m.accepted_at }));
  },
  platform_invite_hostel_admin: (a, uid) => {
    requirePlatform(uid);
    return invite(a.p_tenant_id, a.p_email, "hostel_admin", null);
  },
  set_tenant_status: (a, uid) => {
    requirePlatform(uid);
    const t = db.tenants.find((x) => x.id === a.p_tenant_id);
    Object.assign(t, { status: a.p_status, suspended_at: a.p_status === "suspended" ? new Date().toISOString() : null, suspension_reason: a.p_status === "suspended" ? a.p_reason : null });
    return null;
  },
  add_custom_domain: (a, uid) => {
    requirePlatform(uid);
    if (db.tenant_domains.some((d) => d.hostname === a.p_hostname && d.status !== "removed")) refuse("23505");
    const domainId = randomUUID();
    db.tenant_domains.push({ id: domainId, tenant_id: a.p_tenant_id, hostname: a.p_hostname, kind: "custom", status: "pending", is_primary: false, verification: null, last_checked_at: null });
    return domainId;
  },
  set_domain_status: (a, uid) => {
    requirePlatform(uid);
    const d = domain(a.p_domain_id);
    if (d.is_primary && a.p_status !== "verified") refuse("22023");
    d.status = a.p_status;
    return null;
  },
  set_primary_domain: (a, uid) => {
    requirePlatform(uid);
    const d = domain(a.p_domain_id);
    if (d.status !== "verified") refuse("22023");
    db.tenant_domains.filter((x) => x.tenant_id === d.tenant_id).forEach((x) => { x.is_primary = false; });
    d.is_primary = true;
    return null;
  },
  remove_domain: (a, uid) => {
    requirePlatform(uid);
    const d = domain(a.p_domain_id);
    if (d.is_primary) refuse("22023");
    d.status = "removed";
    return null;
  },
};

function matches(row, url) {
  for (const [key, value] of url.searchParams) {
    if (["select", "order", "limit", "offset", "columns", "or"].includes(key)) continue;
    if (value.startsWith("eq.") && String(row[key]) !== value.slice(3)) return false;
    if (value.startsWith("neq.") && String(row[key]) === value.slice(4)) return false;
    if (value === "is.null" && row[key] != null) return false;
    if (value === "not.is.null" && row[key] == null) return false;
    if (value.startsWith("in.(") && !value.slice(4, -1).split(",").map((x) => x.replaceAll('"', "")).includes(String(row[key]))) return false;
    if (value.startsWith("ilike.") && !String(row[key]).toLowerCase().includes(value.slice(6).replace(/[%*]/g, "").toLowerCase())) return false;
  }
  const or = url.searchParams.get("or");
  if (or) {
    const terms = [...or.matchAll(/(\w+)\.ilike\."%([^"]*)%"/g)];
    if (terms.length && !terms.some(([, column, term]) => String(row[column] ?? "").toLowerCase().includes(term.toLowerCase()))) return false;
  }
  return true;
}

function visible(table, uid) {
  const rows = db[table];
  if (["rooms", "beds", "bed_blocks"].includes(table)) return canSeeRooms(uid) ? rows : [];
  if (table === "tenants" || table === "tenant_domains") return isPlatform(uid) ? rows : [];
  if (table === "tenant_settings") return has(uid, "settings.read") || has(uid, "settings.manage") ? rows : [];
  if (table === "tenant_memberships") return has(uid, "staff.manage") ? rows.filter((m) => m.tenant_id === T) : [];
  if (table === "tenant_profiles") {
    const member = activeMembership(uid);
    return rows.filter((p) => p.tenant_id === member?.tenant_id || (p.is_published && db.tenants.find((t) => t.id === p.tenant_id)?.status === "active"));
  }
  if (table === "platform_admins") return rows.filter((r) => r.user_id === uid);
  if (table === "booking_requests" || table === "reservations") return has(uid, "bookings.read") ? rows : [];
  if (table === "residents") return has(uid, "residents.read") ? rows : rows.filter((r) => r.user_id === uid);
  if (table === "bed_allocations") return has(uid, "allocations.read") || has(uid, "checkin.manage") ? rows : [];
  if (table === "announcements") {
    if (has(uid, "announcements.manage")) return rows;
    const now = new Date().toISOString();
    const current = db.residents.some((r) => r.user_id === uid && db.booking_requests.some((b) => b.resident_id === r.id && db.reservations.some((h) => h.booking_request_id === b.id && ["held", "confirmed", "fulfilled"].includes(h.status))));
    return current ? rows.filter((a) => a.published_at && a.published_at <= now && (!a.expires_at || a.expires_at > now)) : [];
  }
  return rows;
}

const WRITE_PERMISSION = {
  booking_periods: "inventory.manage", room_types: "inventory.manage", room_type_photos: "inventory.manage", rooms: "inventory.manage", beds: "inventory.manage", bed_blocks: "inventory.manage",
  room_type_prices: "pricing.manage", announcements: "announcements.manage", tenant_profiles: "settings.manage", tenant_settings: "settings.manage", permission_sets: "staff.manage",
};

function constraint(table, row, uid) {
  if (!WRITE_PERMISSION[table] || !has(uid, WRITE_PERMISSION[table])) return "42501";
  const clash = (key, scope = () => true) => db[table].some((r) => r[key] === row[key] && r.id !== row.id && scope(r));
  if (table === "rooms" && clash("label")) return "23505";
  if (table === "room_types" && clash("slug")) return "23505";
  if (table === "booking_periods" && clash("name")) return "23505";
  if (table === "permission_sets" && clash("key")) return "23505";
  if (table === "beds") {
    if (clash("label", (r) => r.room_id === row.room_id)) return "23505";
    const room = db.rooms.find((r) => r.id === row.room_id);
    const type = db.room_types.find((t) => t.id === room?.room_type_id);
    if (!row.id && type && db.beds.filter((b) => b.room_id === row.room_id && b.status !== "retired").length >= type.occupancy) return "23514";
  }
  return null;
}

function present(table, row) {
  if (table === "rooms") return { ...row, beds: db.beds.filter((b) => b.room_id === row.id) };
  if (table === "bed_blocks") return { ...row, blocked: `[${row.start},${nextDay(row.end)})` };
  const one = (rows, id) => rows.find((x) => x.id === id) ?? null;
  if (table === "reservations") return { ...row, booking_requests: (({ reference, resident_id }) => ({ reference, resident_id }))(one(db.booking_requests, row.booking_request_id) ?? {}) };
  if (table === "booking_requests") return { ...row, room_types: { name: one(db.room_types, row.room_type_id)?.name }, booking_periods: { name: one(db.booking_periods, row.booking_period_id)?.name } };
  if (table === "bed_allocations") {
    const bed = one(db.beds, row.bed_id);
    const hold = one(db.reservations, row.reservation_id);
    return { ...row, beds: bed && { label: bed.label, rooms: { label: one(db.rooms, bed.room_id)?.label } }, reservations: hold && { booking_requests: { reference: one(db.booking_requests, hold.booking_request_id)?.reference } } };
  }
  if (table === "beds") return { ...row, bed_blocks: db.bed_blocks.filter((x) => x.bed_id === row.id).map((x) => ({ ...x, blocked: `[${x.start},${nextDay(x.end)})` })) };
  return row;
}

function removeRows(table, rows) {
  if (table === "room_types" && rows.some((t) => db.rooms.some((r) => r.room_type_id === t.id))) return "23503";
  if (table === "permission_sets" && rows.some((s) => db.tenant_memberships.some((m) => m.permission_set_id === s.id && m.status !== "revoked"))) return "23503";
  if (table === "rooms") {
    const beds = db.beds.filter((b) => rows.some((r) => r.id === b.room_id));
    if (beds.some((b) => db.bed_blocks.some((x) => x.bed_id === b.id))) return "23503";
    beds.forEach((b) => db.beds.splice(db.beds.indexOf(b), 1));
  }
  if (table === "beds" && rows.some((b) => db.bed_blocks.some((x) => x.bed_id === b.id))) return "23503";
  rows.forEach((r) => db[table].splice(db[table].indexOf(r), 1));
  return null;
}

function handleTable(req, res, url, raw, table) {
  const uid = subject(req);
  if (req.method === "GET" || req.method === "HEAD") {
    let rows = visible(table, uid).filter((r) => matches(r, url));
    const count = rows.length;
    if (url.searchParams.get("order")?.startsWith("label")) rows = [...rows].sort((a, b) => a.label.localeCompare(b.label, undefined, { numeric: true }));
    const offset = Number(url.searchParams.get("offset") ?? 0);
    const limit = url.searchParams.get("limit");
    if (limit) rows = rows.slice(offset, offset + Number(limit));
    const headers = { "content-range": `${rows.length ? `${offset}-${offset + rows.length - 1}` : "*"}/${count}` };
    if (req.method === "HEAD") {
      res.writeHead(200, headers);
      return res.end();
    }
    const out = rows.map((r) => present(table, r));
    if ((req.headers.accept ?? "").includes("vnd.pgrst.object")) return out[0] ? send(res, out[0]) : fail(res, 406, "PGRST116");
    return send(res, out, 200, headers);
  }
  const status = (code) => (code === "42501" ? 403 : 409);
  if (req.method === "POST") {
    const body = JSON.parse(raw);
    if (table === "bed_blocks") {
      const m = /^\[(.+),(.+)\]$/.exec(body.blocked);
      Object.assign(body, { start: m[1], end: m[2] });
      if (db.bed_blocks.some((x) => x.bed_id === body.bed_id && !x.released_at && x.start <= body.end && x.end >= body.start)) return fail(res, 409, "23P01");
    }
    const problem = constraint(table, body, uid);
    if (problem) return fail(res, status(problem), problem);
    const row = { id: randomUUID(), sort_order: 0, is_system: false, ...body };
    db[table].push(row);
    return send(res, [row], 201);
  }
  const rows = visible(table, uid).filter((r) => matches(r, url));
  if (req.method === "PATCH") {
    const body = JSON.parse(raw);
    for (const r of rows) {
      const problem = constraint(table, { ...r, ...body }, uid);
      if (problem) return fail(res, status(problem), problem);
    }
    rows.forEach((r) => Object.assign(r, body));
    return send(res, rows);
  }
  if (req.method === "DELETE") {
    if (!has(uid, WRITE_PERMISSION[table])) return send(res, []);
    const problem = removeRows(table, [...rows]);
    return problem ? fail(res, 409, problem) : send(res, rows);
  }
  return fail(res, 405, "method");
}

http
  .createServer((req, res) => {
    const chunks = [];
    req.on("data", (chunk) => chunks.push(chunk));
    req.on("end", () => {
      const raw = Buffer.concat(chunks);
      const url = new URL(req.url, "http://localhost");
      const path = url.pathname;
      if (path === "/__health") return send(res, { ok: true });
      if (path === "/__reset") {
        seed();
        return send(res, {});
      }
      if (path === "/__state") return send(res, { db, objects: [...objects.keys()] });
      if (path === "/__seed-public") {
        seedPublicSite();
        if (url.searchParams.get("rules") === "1") Object.assign(db.tenant_settings[0], { student_id_required: true, gender_policy_enforced: true });
        if (url.searchParams.get("bookings") === "1") seedBookings();
        if (url.searchParams.get("phase4") === "1") seedPhase4();
        return send(res, {});
      }
      // The student's email code: 123456 is correct, and the token is unsigned like signIn's.
      if (path === "/auth/v1/otp") return send(res, {});
      if (path === "/auth/v1/verify") {
        if (JSON.parse(raw).token !== "123456") return send(res, { code: 403, error_code: "otp_expired", msg: "Token has expired or is invalid" }, 403);
        const b64 = (value) => Buffer.from(JSON.stringify(value)).toString("base64url");
        const exp = Math.floor(Date.now() / 1000) + 3600;
        const user = { id: USERS.student, aud: "authenticated", role: "authenticated", email: "student@alder.test", app_metadata: {}, user_metadata: {}, created_at: "2026-01-01T00:00:00Z" };
        const claims = { sub: USERS.student, email: user.email, role: "authenticated", aud: "authenticated", aal: "aal1", amr: [], session_id: "e2e", exp, iat: exp - 60 };
        return send(res, { access_token: `${b64({ alg: "HS256", typ: "JWT" })}.${b64(claims)}.e2e`, refresh_token: "e2e", token_type: "bearer", expires_in: 3600, expires_at: exp, user });
      }
      if (path === "/auth/v1/user") {
        const uid = subject(req);
        const needsFactor = uid === USERS.platform || db.tenant_memberships.some((m) => m.user_id === uid && m.role === "hostel_admin");
        return send(res, {
          id: uid, aud: "authenticated", role: "authenticated", email: `${uid}@alder.test`, app_metadata: {}, user_metadata: {}, created_at: "2026-01-01T00:00:00Z",
          factors: needsFactor ? [{ id: "10000000-0000-4000-8000-000000000001", factor_type: "totp", status: "verified", created_at: "2026-01-01T00:00:00Z", updated_at: "2026-01-01T00:00:00Z" }] : [],
        });
      }
      if (path.endsWith("/jwks.json")) return send(res, { keys: [] });
      if (path === "/auth/v1/invite") return send(res, { id: randomUUID(), email: JSON.parse(raw).email });
      const PUBLIC = "/storage/v1/object/public/tenant-public/";
      if (path.startsWith(PUBLIC)) {
        const body = objects.get(decodeURIComponent(path.slice(PUBLIC.length)));
        if (!body) return fail(res, 404, "not_found");
        res.writeHead(200, { "content-type": "image/webp" });
        return res.end(body);
      }
      if (path === "/storage/v1/object/tenant-public" && req.method === "DELETE") {
        for (const name of JSON.parse(raw).prefixes) objects.delete(name);
        return send(res, []);
      }
      if (path.startsWith("/storage/v1/object/tenant-public/")) {
        const name = decodeURIComponent(path.slice("/storage/v1/object/tenant-public/".length));
        const start = raw.indexOf(Buffer.from("RIFF"));
        objects.set(name, start >= 0 ? raw.subarray(start) : raw);
        return send(res, { Id: randomUUID(), Key: `tenant-public/${name}` });
      }
      if (path.startsWith("/rest/v1/rpc/")) {
        const fn = RPC[path.slice("/rest/v1/rpc/".length)];
        if (!fn) return fail(res, 404, "PGRST202");
        try {
          const result = fn(raw.length ? JSON.parse(raw) : {}, subject(req));
          // .maybeSingle() / .single() ask for one object.
          if ((req.headers.accept ?? "").includes("vnd.pgrst.object") && Array.isArray(result)) return send(res, result[0] ?? null);
          return send(res, result);
        } catch (error) {
          if (error?.code && error.message) return send(res, { code: error.code, message: error.message, details: null, hint: null }, 400);
          return typeof error === "string" ? fail(res, 400, error) : fail(res, 500, "XX000");
        }
      }
      if (path.startsWith("/rest/v1/")) {
        const table = path.slice("/rest/v1/".length);
        return db[table] ? handleTable(req, res, url, raw, table) : fail(res, 404, "42P01");
      }
      return fail(res, 404, "not_found");
    });
  })
  .listen(PORT, "127.0.0.1", () => console.log(`fake supabase on ${PORT}`));
