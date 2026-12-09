// Drizzle schema for Railway Postgres. Column names match the original
// Supabase schema so the data layer barely changed — the exceptions are
// the file columns, which now hold S3 object keys instead of public URLs.

import {
  boolean,
  date,
  integer,
  jsonb,
  numeric,
  pgTable,
  primaryKey,
  text,
  timestamp,
  unique,
  uuid,
} from "drizzle-orm/pg-core";

const id = () => uuid("id").primaryKey().defaultRandom();
const createdAt = () => timestamp("created_at", { withTimezone: true }).notNull().defaultNow();
const userId = () =>
  uuid("user_id")
    .notNull()
    .references(() => users.id, { onDelete: "cascade" });

export const users = pgTable("users", {
  id: id(),
  email: text("email").notNull().unique(),
  passwordHash: text("password_hash").notNull(),
  // Set for accounts created with a temporary password; cleared on change.
  mustChangePassword: boolean("must_change_password").notNull().default(false),
  createdAt: createdAt(),
});

export const storageLocations = pgTable("storage_locations", {
  id: id(),
  userId: userId(),
  name: text("name").notNull(),
  createdAt: createdAt(),
});

export const yarns = pgTable("yarns", {
  id: id(),
  userId: userId(),
  brand: text("brand"),
  productLine: text("product_line"),
  fiber: text("fiber"),
  weightCategory: text("weight_category"),
  yardage: integer("yardage"),
  meters: integer("meters"),
  skeinWeightGrams: integer("skein_weight_grams"),
  colorway: text("colorway"),
  dyeLot: text("dye_lot"),
  needleSize: text("needle_size"),
  skeins: integer("skeins").notNull().default(1),
  storageLocationId: uuid("storage_location_id").references(() => storageLocations.id, {
    onDelete: "set null",
  }),
  swatch: text("swatch"),
  imageKey: text("image_key"), // S3 object key
  reserved: boolean("reserved").notNull().default(false),
  notes: text("notes"),
  ravelryYarnId: integer("ravelry_yarn_id"),
  createdAt: createdAt(),
});

export const needles = pgTable("needles", {
  id: id(),
  userId: userId(),
  sizeUs: text("size_us"),
  sizeMm: numeric("size_mm"),
  type: text("type"), // circular | dpn | interchangeable | straight
  lengthCm: integer("length_cm"),
  material: text("material"),
  quantity: integer("quantity").notNull().default(1),
  storageLocationId: uuid("storage_location_id").references(() => storageLocations.id, {
    onDelete: "set null",
  }),
  createdAt: createdAt(),
});

export const hooks = pgTable("hooks", {
  id: id(),
  userId: userId(),
  sizeUs: text("size_us"),
  sizeMm: numeric("size_mm"),
  material: text("material"),
  quantity: integer("quantity").notNull().default(1),
  storageLocationId: uuid("storage_location_id").references(() => storageLocations.id, {
    onDelete: "set null",
  }),
  createdAt: createdAt(),
});

export const notions = pgTable("notions", {
  id: id(),
  userId: userId(),
  name: text("name").notNull(),
  quantity: integer("quantity").notNull().default(1),
  storageLocationId: uuid("storage_location_id").references(() => storageLocations.id, {
    onDelete: "set null",
  }),
  createdAt: createdAt(),
});

export const patterns = pgTable("patterns", {
  id: id(),
  userId: userId(),
  name: text("name").notNull(),
  designer: text("designer"),
  externalUrl: text("external_url"),
  pdfKey: text("pdf_key"), // S3 object key
  coverKey: text("cover_key"), // S3 object key
  yarnWeight: text("yarn_weight"),
  requiredYardage: integer("required_yardage"),
  needleSize: text("needle_size"),
  notes: text("notes"),
  gauge: text("gauge"),
  sizes: text("sizes"),
  construction: text("construction"),
  techniques: text("techniques"),
  garmentType: text("garment_type"),
  recommendedYarn: text("recommended_yarn"),
  createdAt: createdAt(),
});

export const projects = pgTable("projects", {
  id: id(),
  userId: userId(),
  name: text("name").notNull(),
  patternId: uuid("pattern_id").references(() => patterns.id, { onDelete: "set null" }),
  status: text("status").notNull().default("Planned"), // Planned | Active | Paused | Completed
  progress: numeric("progress").notNull().default("0"), // 0..1
  notes: text("notes"),
  hero: text("hero"),
  imageKey: text("image_key"),
  recipient: text("recipient"),
  giftDate: date("gift_date"),
  finishedAt: date("finished_at"),
  // The row counter on the project page and in the app.
  rowCount: integer("row_count").notNull().default(0),
  // Set when the project's used yarn was taken out of the stash, so it can't happen twice.
  yarnUsedAt: timestamp("yarn_used_at", { withTimezone: true }),
  createdAt: createdAt(),
  updatedAt: timestamp("updated_at", { withTimezone: true }).notNull().defaultNow(),
});

export const projectYarns = pgTable(
  "project_yarns",
  {
    projectId: uuid("project_id")
      .notNull()
      .references(() => projects.id, { onDelete: "cascade" }),
    yarnId: uuid("yarn_id")
      .notNull()
      .references(() => yarns.id, { onDelete: "cascade" }),
  },
  (t) => [primaryKey({ columns: [t.projectId, t.yarnId] })]
);

export const projectTools = pgTable(
  "project_tools",
  {
    projectId: uuid("project_id")
      .notNull()
      .references(() => projects.id, { onDelete: "cascade" }),
    needleId: uuid("needle_id")
      .notNull()
      .references(() => needles.id, { onDelete: "cascade" }),
  },
  (t) => [primaryKey({ columns: [t.projectId, t.needleId] })]
);

export const tags = pgTable(
  "tags",
  {
    id: id(),
    userId: userId(),
    name: text("name").notNull(),
  },
  (t) => [unique().on(t.userId, t.name)]
);

// ── Ravelry response cache ────────────────────────────────────────────────
// Shared across users (it only holds public Ravelry data). Rows older than
// the TTL in lib/ravelry-cache.ts are treated as misses and pruned on write.

export const ravelryCache = pgTable("ravelry_cache", {
  key: text("key").primaryKey(),
  payload: jsonb("payload").notNull(),
  fetchedAt: timestamp("fetched_at", { withTimezone: true }).notNull().defaultNow(),
});

// ── Inventory sessions ────────────────────────────────────────────────────
// A counting session: capture on the phone, review + commit on the laptop.
// Nothing touches `yarns` until commit.

export const scanSessions = pgTable("scan_sessions", {
  id: id(),
  userId: userId(),
  name: text("name").notNull(),
  defaultLocationId: uuid("default_location_id").references(() => storageLocations.id, {
    onDelete: "set null",
  }),
  status: text("status").notNull().default("open"), // open | committed
  createdAt: createdAt(),
  updatedAt: timestamp("updated_at", { withTimezone: true }).notNull().defaultNow(),
});

export const scanItems = pgTable("scan_items", {
  id: id(),
  sessionId: uuid("session_id")
    .notNull()
    .references(() => scanSessions.id, { onDelete: "cascade" }),
  userId: userId(),
  seq: integer("seq").notNull(), // capture order within the session
  imageKeys: jsonb("image_keys").$type<string[]>().notNull().default([]),
  label: jsonb("label").$type<YarnLabelJson | null>(),
  raw: jsonb("raw").$type<YarnLabelJson | null>(),
  ravelry: jsonb("ravelry").$type<RavelryMatchJson | null>(),
  skeins: integer("skeins").notNull().default(1),
  // captured | extracting | extracted | failed | accepted | discarded | committed
  status: text("status").notNull().default("captured"),
  matchedYarnId: uuid("matched_yarn_id").references(() => yarns.id, { onDelete: "set null" }),
  mergeIntoMatch: boolean("merge_into_match").notNull().default(true),
  locationId: uuid("location_id").references(() => storageLocations.id, { onDelete: "set null" }),
  notes: text("notes"),
  error: text("error"),
  committedYarnId: uuid("committed_yarn_id").references(() => yarns.id, { onDelete: "set null" }),
  createdAt: createdAt(),
  updatedAt: timestamp("updated_at", { withTimezone: true }).notNull().defaultNow(),
});

// Structural copies of the lib/yarn-label types so the schema stays dependency-free.
type YarnLabelJson = {
  brand: string | null;
  product_line: string | null;
  fiber: string | null;
  weight_category: string | null;
  yardage: number | null;
  meters: number | null;
  skein_weight_grams: number | null;
  colorway: string | null;
  dye_lot: string | null;
  needle_size: string | null;
  swatch_hex: string | null;
};
type RavelryMatchJson = {
  yarn: { id: number; name: string; company: string; url: string } | null;
  matchedBy: "auto" | "ai" | "none";
  candidates: unknown[];
  overrides: string[];
};

// Invite codes for sign-up. An admin (ADMIN_EMAILS) makes one, shares it as a
// link or QR code, and each use puts the new person's email on the allowlist.
export const invites = pgTable("invites", {
  id: id(),
  code: text("code").notNull().unique(), // normalized: uppercase letters and digits only
  label: text("label").notNull(),
  createdBy: userId(),
  maxUses: integer("max_uses").notNull(),
  uses: integer("uses").notNull().default(0),
  expiresAt: timestamp("expires_at", { withTimezone: true }),
  revokedAt: timestamp("revoked_at", { withTimezone: true }),
  createdAt: createdAt(),
});

// Emails allowed to sign up, beyond the ALLOWED_EMAILS env var. Rows are added
// when someone joins with an invite (inviteId says which one).
export const allowedEmails = pgTable("allowed_emails", {
  email: text("email").primaryKey(), // lowercased
  inviteId: uuid("invite_id").references(() => invites.id, { onDelete: "set null" }),
  createdAt: createdAt(),
});
