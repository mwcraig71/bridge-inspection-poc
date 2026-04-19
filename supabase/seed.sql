-- ============================================================================
-- Seed data for the PoC
--
-- PREREQUISITE: two Auth users must exist before running this script.
--   Create them via Supabase Studio > Authentication > Users > Add User:
--     1. tl@strinteg.test   / pick a password
--     2. atl@strinteg.test  / pick a password
--   When you create them the on_auth_user_created trigger will auto-insert
--   matching profile rows for each.
--
-- Then run this script to set the role + create the bridge + inspection.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- 1. Confirm the two users exist; set their roles
-- ---------------------------------------------------------------------------
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM profiles WHERE email = 'tl@strinteg.test') THEN
    RAISE EXCEPTION 'tl@strinteg.test not found in profiles. Create the auth user first.';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM profiles WHERE email = 'atl@strinteg.test') THEN
    RAISE EXCEPTION 'atl@strinteg.test not found in profiles. Create the auth user first.';
  END IF;
END $$;

UPDATE profiles SET role = 'tl',  full_name = 'Test Team Leader'           WHERE email = 'tl@strinteg.test';
UPDATE profiles SET role = 'atl', full_name = 'Test Assistant Team Leader' WHERE email = 'atl@strinteg.test';

-- ---------------------------------------------------------------------------
-- 2. Seed the test bridge (real AssetWise data: 18-043-0549-03-237)
--    SH 121 SBML over Sister Grove Creek, Collin County, Dallas District
-- ---------------------------------------------------------------------------
INSERT INTO bridges (
  id, facility_carried, feature_intersected, district, county,
  latitude, longitude,
  total_length_ft, width_out_to_out_ft, width_curb_curb_ft, skew_deg, year_built,
  source_provenance
) VALUES (
  '180430054903237',
  'SH 121 SBML',
  'SISTER GROVE CREEK',
  '18',
  '043',
  33.333081,
  -96.48067,
  1272.0,
  40.0,
  37.9,
  0,
  2020,
  'assetwise'
) ON CONFLICT (id) DO NOTHING;

-- ---------------------------------------------------------------------------
-- 3. Create the test inspection (Mode A: Topside / Underside)
-- ---------------------------------------------------------------------------
WITH inspector_ids AS (
  SELECT
    (SELECT id FROM profiles WHERE email = 'tl@strinteg.test')  AS tl_id,
    (SELECT id FROM profiles WHERE email = 'atl@strinteg.test') AS atl_id
)
INSERT INTO inspections (
  bridge_id, inspection_date, tl_user_id, atl_user_id, crew_mode, status
)
SELECT
  '180430054903237',
  CURRENT_DATE,
  tl_id, atl_id,
  'topside_underside',
  'in_progress'
FROM inspector_ids
ON CONFLICT DO NOTHING;

-- ---------------------------------------------------------------------------
-- 4. Section assignments per Mode A
--    TL  owns: B.C.01 Deck, B.C.05 Railings, B.C.06 Railing Transitions
--    ATL owns: B.C.02 Superstructure, B.C.03 Substructure, B.C.04 Culvert,
--              B.C.07 Bearings, B.C.08 Joints, B.C.09 Channel,
--              B.C.10 Channel Protection, B.C.11 Scour
-- ---------------------------------------------------------------------------
WITH ctx AS (
  SELECT
    i.id AS inspection_id,
    (SELECT id FROM profiles WHERE email = 'tl@strinteg.test')  AS tl_id,
    (SELECT id FROM profiles WHERE email = 'atl@strinteg.test') AS atl_id
  FROM inspections i
  WHERE i.bridge_id = '180430054903237'
  ORDER BY i.created_at DESC LIMIT 1
)
INSERT INTO section_assignments (inspection_id, section_code, owner_user_id)
SELECT inspection_id, section_code, owner_user_id FROM (
  SELECT (SELECT inspection_id FROM ctx) AS inspection_id,
         section_code,
         CASE
           WHEN section_code IN ('B.C.01', 'B.C.05', 'B.C.06')
             THEN (SELECT tl_id  FROM ctx)
           ELSE (SELECT atl_id FROM ctx)
         END AS owner_user_id
  FROM (
    VALUES
      ('B.C.01'),  -- Deck
      ('B.C.02'),  -- Superstructure
      ('B.C.03'),  -- Substructure
      ('B.C.04'),  -- Culvert
      ('B.C.05'),  -- Railings
      ('B.C.06'),  -- Railing Transitions
      ('B.C.07'),  -- Bearings
      ('B.C.08'),  -- Joints
      ('B.C.09'),  -- Channel
      ('B.C.10'),  -- Channel Protection
      ('B.C.11')   -- Scour
  ) AS s(section_code)
) AS assignments
ON CONFLICT DO NOTHING;

-- ---------------------------------------------------------------------------
-- 5. Sanity check
-- ---------------------------------------------------------------------------
SELECT
  'Seed complete' AS status,
  (SELECT count(*) FROM bridges)             AS bridges,
  (SELECT count(*) FROM inspections)         AS inspections,
  (SELECT count(*) FROM section_assignments) AS section_assignments;
