-- ============================================================================
-- Add 'id' UUID column to section_assignments so PowerSync can sync it.
-- PowerSync requires every synced table to have an 'id' primary-key column.
-- The original composite PK (inspection_id, section_code) becomes a UNIQUE.
-- ============================================================================

ALTER TABLE section_assignments
  ADD COLUMN id uuid NOT NULL DEFAULT gen_random_uuid();

ALTER TABLE section_assignments
  DROP CONSTRAINT section_assignments_pkey;

ALTER TABLE section_assignments
  ADD PRIMARY KEY (id);

ALTER TABLE section_assignments
  ADD CONSTRAINT section_assignments_unique UNIQUE (inspection_id, section_code);
