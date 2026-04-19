-- ============================================================================
-- TXDOT Bridge Inspection PoC — Initial Schema
-- Day 1 — creates 8 tables for the minimal data model.
-- Based on v1.1 Field Map (sheets 4, 5, 13, 22 — the subset needed to prove sync)
-- ============================================================================

-- Extensions
CREATE EXTENSION IF NOT EXISTS "pgcrypto";  -- for gen_random_uuid()

-- ---------------------------------------------------------------------------
-- Enums
-- ---------------------------------------------------------------------------
CREATE TYPE inspection_status AS ENUM (
  'draft',
  'in_progress',
  'ready_for_review',
  'approved',
  'submitted'
);

CREATE TYPE crew_work_mode AS ENUM (
  'topside_underside',   -- Mode A
  'photos_ratings',      -- Mode B (with scribe sub-mode)
  'collaborative',       -- Mode C
  'custom',              -- Mode D
  'solo'                 -- Mode E
);

CREATE TYPE photo_category AS ENUM (
  'standard',
  'defect',
  'marketing'
);

CREATE TYPE user_role AS ENUM (
  'tl',
  'atl',
  'inspector',
  'reviewer',
  'safety_manager',
  'project_manager',
  'admin'
);

CREATE TYPE audit_action AS ENUM (
  'insert',
  'update',
  'delete',
  'conflict_resolution'
);

-- ---------------------------------------------------------------------------
-- profiles — extends auth.users with app-specific fields
-- ---------------------------------------------------------------------------
CREATE TABLE profiles (
  id         uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  email      text NOT NULL UNIQUE,
  full_name  text,
  role       user_role NOT NULL DEFAULT 'inspector',
  ncbi_id    text,                     -- Nationally Certified Bridge Inspector ID (B.IE.04)
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- Trigger to auto-create profile row when a new auth.users row is inserted
CREATE OR REPLACE FUNCTION handle_new_user()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER AS $$
BEGIN
  INSERT INTO public.profiles (id, email, full_name)
  VALUES (
    NEW.id,
    NEW.email,
    COALESCE(NEW.raw_user_meta_data->>'full_name', NEW.email)
  )
  ON CONFLICT (id) DO NOTHING;
  RETURN NEW;
END;
$$;

CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION handle_new_user();

-- ---------------------------------------------------------------------------
-- bridges — inventory rows (seeded from AssetWise NBI extract)
-- ---------------------------------------------------------------------------
CREATE TABLE bridges (
  id                  text PRIMARY KEY,           -- 14-digit NBI structure number
  id_display          text GENERATED ALWAYS AS (
    substring(id, 1, 2) || '-' ||
    substring(id, 3, 3) || '-' ||
    substring(id, 6, 4) || '-' ||
    substring(id, 10, 2) || '-' ||
    substring(id, 12, 3)
  ) STORED,
  facility_carried    text,
  feature_intersected text,
  district            text,
  county              text,
  latitude            double precision,
  longitude           double precision,
  -- Geometry (subset of B.G.xx fields)
  total_length_ft     numeric,
  width_out_to_out_ft numeric,
  width_curb_curb_ft  numeric,
  skew_deg            integer,
  year_built          integer,
  -- Provenance
  source_provenance   text DEFAULT 'assetwise',   -- assetwise | dmd_review | rtinsp | lr | inspector
  created_at          timestamptz NOT NULL DEFAULT now(),
  updated_at          timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX idx_bridges_district ON bridges(district);
CREATE INDEX idx_bridges_county ON bridges(county);

-- ---------------------------------------------------------------------------
-- inspections — one row per inspection event on a bridge
-- ---------------------------------------------------------------------------
CREATE TABLE inspections (
  id               uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  bridge_id        text NOT NULL REFERENCES bridges(id),
  inspection_date  date NOT NULL,
  tl_user_id       uuid REFERENCES profiles(id),
  atl_user_id      uuid REFERENCES profiles(id),
  crew_mode        crew_work_mode NOT NULL DEFAULT 'topside_underside',
  status           inspection_status NOT NULL DEFAULT 'draft',
  created_at       timestamptz NOT NULL DEFAULT now(),
  updated_at       timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX idx_inspections_bridge ON inspections(bridge_id);
CREATE INDEX idx_inspections_tl ON inspections(tl_user_id);
CREATE INDEX idx_inspections_atl ON inspections(atl_user_id);

-- ---------------------------------------------------------------------------
-- section_assignments — who owns which SNBI component in a given inspection
-- (per Work Mode from Field Map sheet 22)
-- ---------------------------------------------------------------------------
CREATE TABLE section_assignments (
  inspection_id  uuid NOT NULL REFERENCES inspections(id) ON DELETE CASCADE,
  section_code   text NOT NULL,                 -- e.g. 'B.C.01', 'B.C.02', etc.
  owner_user_id  uuid NOT NULL REFERENCES profiles(id),
  PRIMARY KEY (inspection_id, section_code)
);

CREATE INDEX idx_section_assignments_owner ON section_assignments(owner_user_id);

-- ---------------------------------------------------------------------------
-- component_ratings — SNBI B.C.01–B.C.11 ratings (one per section per inspection)
-- ---------------------------------------------------------------------------
CREATE TABLE component_ratings (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  inspection_id uuid NOT NULL REFERENCES inspections(id) ON DELETE CASCADE,
  section_code  text NOT NULL,
  rating_nbi    text CHECK (rating_nbi ~ '^([0-9]|N)$'),   -- 0–9 or N, enforced
  comment       text,
  updated_by    uuid REFERENCES profiles(id),
  updated_at    timestamptz NOT NULL DEFAULT now(),
  UNIQUE (inspection_id, section_code)
);

-- ---------------------------------------------------------------------------
-- defects — individual defects noted during inspection
-- ---------------------------------------------------------------------------
CREATE TABLE defects (
  id             uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  inspection_id  uuid NOT NULL REFERENCES inspections(id) ON DELETE CASCADE,
  section_code   text NOT NULL,
  defect_type    text,                          -- picklist in UI (crack/spall/etc.)
  severity       smallint CHECK (severity BETWEEN 1 AND 4),   -- aligns to CS1–CS4
  size_value     numeric,
  size_unit      text CHECK (size_unit IN ('in', 'ft', 'sf', 'cy', '%')),
  length_ft      numeric,
  location_text  text,                          -- e.g. 'Span 2 abutment cap'
  description    text,
  created_by     uuid REFERENCES profiles(id),
  created_at     timestamptz NOT NULL DEFAULT now(),
  updated_at     timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX idx_defects_inspection ON defects(inspection_id);
CREATE INDEX idx_defects_section ON defects(inspection_id, section_code);

-- ---------------------------------------------------------------------------
-- photos — captured images + metadata
-- ---------------------------------------------------------------------------
CREATE TABLE photos (
  id                     uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  inspection_id          uuid NOT NULL REFERENCES inspections(id) ON DELETE CASCADE,
  storage_path           text NOT NULL,         -- path in Supabase Storage
  inspector_category     photo_category NOT NULL DEFAULT 'standard',   -- IMMUTABLE by design
  include_in_marketing   boolean NOT NULL DEFAULT false,
  description            text,
  gps_latitude           double precision,
  gps_longitude          double precision,
  gps_accuracy_m         numeric,
  defect_id              uuid REFERENCES defects(id) ON DELETE SET NULL,
  captured_by            uuid REFERENCES profiles(id),
  captured_at            timestamptz NOT NULL DEFAULT now(),
  upload_status          text CHECK (upload_status IN ('pending', 'uploading', 'uploaded', 'error'))
                           NOT NULL DEFAULT 'pending'
);

CREATE INDEX idx_photos_inspection ON photos(inspection_id);
CREATE INDEX idx_photos_defect ON photos(defect_id);

-- ---------------------------------------------------------------------------
-- audit_log — append-only record of every write
-- ---------------------------------------------------------------------------
CREATE TABLE audit_log (
  id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  table_name  text NOT NULL,
  row_id      uuid NOT NULL,
  field_name  text,
  old_value   text,
  new_value   text,
  actor_id    uuid REFERENCES profiles(id),
  action      audit_action NOT NULL,
  device_id   text,
  occurred_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX idx_audit_table_row ON audit_log(table_name, row_id);
CREATE INDEX idx_audit_actor ON audit_log(actor_id);
CREATE INDEX idx_audit_ts ON audit_log(occurred_at);

-- ---------------------------------------------------------------------------
-- updated_at auto-update trigger
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION touch_updated_at()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$;

CREATE TRIGGER t_profiles_touch BEFORE UPDATE ON profiles FOR EACH ROW EXECUTE FUNCTION touch_updated_at();
CREATE TRIGGER t_bridges_touch BEFORE UPDATE ON bridges FOR EACH ROW EXECUTE FUNCTION touch_updated_at();
CREATE TRIGGER t_inspections_touch BEFORE UPDATE ON inspections FOR EACH ROW EXECUTE FUNCTION touch_updated_at();
CREATE TRIGGER t_component_ratings_touch BEFORE UPDATE ON component_ratings FOR EACH ROW EXECUTE FUNCTION touch_updated_at();
CREATE TRIGGER t_defects_touch BEFORE UPDATE ON defects FOR EACH ROW EXECUTE FUNCTION touch_updated_at();

-- ---------------------------------------------------------------------------
-- RLS helper functions (used by the policies file)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION is_assigned_to_inspection(inspection_uuid uuid, user_uuid uuid)
RETURNS boolean
LANGUAGE sql SECURITY DEFINER STABLE AS $$
  SELECT EXISTS (
    SELECT 1 FROM inspections
    WHERE id = inspection_uuid
      AND (tl_user_id = user_uuid OR atl_user_id = user_uuid)
  );
$$;

CREATE OR REPLACE FUNCTION owns_section(inspection_uuid uuid, section text, user_uuid uuid)
RETURNS boolean
LANGUAGE sql SECURITY DEFINER STABLE AS $$
  SELECT EXISTS (
    SELECT 1 FROM section_assignments
    WHERE inspection_id = inspection_uuid
      AND section_code = section
      AND owner_user_id = user_uuid
  );
$$;

-- ============================================================================
-- End of initial schema
-- ============================================================================
