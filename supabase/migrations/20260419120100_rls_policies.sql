-- ============================================================================
-- Row-Level Security Policies
-- Enforces: section ownership = exclusive edit rights; cross-inspection isolation
-- ============================================================================

-- Enable RLS on every table
ALTER TABLE profiles             ENABLE ROW LEVEL SECURITY;
ALTER TABLE bridges              ENABLE ROW LEVEL SECURITY;
ALTER TABLE inspections          ENABLE ROW LEVEL SECURITY;
ALTER TABLE section_assignments  ENABLE ROW LEVEL SECURITY;
ALTER TABLE component_ratings    ENABLE ROW LEVEL SECURITY;
ALTER TABLE defects              ENABLE ROW LEVEL SECURITY;
ALTER TABLE photos               ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit_log            ENABLE ROW LEVEL SECURITY;

-- ---------------------------------------------------------------------------
-- profiles
-- ---------------------------------------------------------------------------
-- A user can read + update their own profile
CREATE POLICY profiles_select_own ON profiles
  FOR SELECT TO authenticated
  USING (id = auth.uid());

CREATE POLICY profiles_update_own ON profiles
  FOR UPDATE TO authenticated
  USING (id = auth.uid());

-- A user can read profiles of crewmates on their inspections
-- (so the UI can show who the other inspector is)
CREATE POLICY profiles_select_coworkers ON profiles
  FOR SELECT TO authenticated
  USING (
    id IN (
      SELECT tl_user_id FROM inspections WHERE tl_user_id = auth.uid() OR atl_user_id = auth.uid()
      UNION
      SELECT atl_user_id FROM inspections WHERE tl_user_id = auth.uid() OR atl_user_id = auth.uid()
    )
  );

-- ---------------------------------------------------------------------------
-- bridges (PoC: org-wide read; writes only via service role)
-- ---------------------------------------------------------------------------
CREATE POLICY bridges_select_all ON bridges
  FOR SELECT TO authenticated
  USING (true);

-- ---------------------------------------------------------------------------
-- inspections — read by TL/ATL; TL can update status; inserts via service role for PoC
-- ---------------------------------------------------------------------------
CREATE POLICY inspections_select_assigned ON inspections
  FOR SELECT TO authenticated
  USING (tl_user_id = auth.uid() OR atl_user_id = auth.uid());

CREATE POLICY inspections_update_tl ON inspections
  FOR UPDATE TO authenticated
  USING (tl_user_id = auth.uid())
  WITH CHECK (tl_user_id = auth.uid());

-- ---------------------------------------------------------------------------
-- section_assignments — read by assigned crew; write only by TL
-- ---------------------------------------------------------------------------
CREATE POLICY section_assignments_select ON section_assignments
  FOR SELECT TO authenticated
  USING (is_assigned_to_inspection(inspection_id, auth.uid()));

CREATE POLICY section_assignments_manage_tl ON section_assignments
  FOR ALL TO authenticated
  USING (EXISTS (
    SELECT 1 FROM inspections
    WHERE id = inspection_id AND tl_user_id = auth.uid()
  ))
  WITH CHECK (EXISTS (
    SELECT 1 FROM inspections
    WHERE id = inspection_id AND tl_user_id = auth.uid()
  ));

-- ---------------------------------------------------------------------------
-- component_ratings — read by assigned; write ONLY by section owner
-- This is the core of the "no conflict by design" rule from Work Modes
-- ---------------------------------------------------------------------------
CREATE POLICY component_ratings_select ON component_ratings
  FOR SELECT TO authenticated
  USING (is_assigned_to_inspection(inspection_id, auth.uid()));

CREATE POLICY component_ratings_insert_owner ON component_ratings
  FOR INSERT TO authenticated
  WITH CHECK (owns_section(inspection_id, section_code, auth.uid()));

CREATE POLICY component_ratings_update_owner ON component_ratings
  FOR UPDATE TO authenticated
  USING (owns_section(inspection_id, section_code, auth.uid()))
  WITH CHECK (owns_section(inspection_id, section_code, auth.uid()));

CREATE POLICY component_ratings_delete_owner ON component_ratings
  FOR DELETE TO authenticated
  USING (owns_section(inspection_id, section_code, auth.uid()));

-- ---------------------------------------------------------------------------
-- defects — same pattern as component_ratings
-- ---------------------------------------------------------------------------
CREATE POLICY defects_select ON defects
  FOR SELECT TO authenticated
  USING (is_assigned_to_inspection(inspection_id, auth.uid()));

CREATE POLICY defects_insert_owner ON defects
  FOR INSERT TO authenticated
  WITH CHECK (owns_section(inspection_id, section_code, auth.uid()));

CREATE POLICY defects_update_owner ON defects
  FOR UPDATE TO authenticated
  USING (owns_section(inspection_id, section_code, auth.uid()))
  WITH CHECK (owns_section(inspection_id, section_code, auth.uid()));

CREATE POLICY defects_delete_owner ON defects
  FOR DELETE TO authenticated
  USING (owns_section(inspection_id, section_code, auth.uid()));

-- ---------------------------------------------------------------------------
-- photos — any assigned crew can insert; update/delete only by capturer
-- ---------------------------------------------------------------------------
CREATE POLICY photos_select ON photos
  FOR SELECT TO authenticated
  USING (is_assigned_to_inspection(inspection_id, auth.uid()));

CREATE POLICY photos_insert ON photos
  FOR INSERT TO authenticated
  WITH CHECK (
    captured_by = auth.uid()
    AND is_assigned_to_inspection(inspection_id, auth.uid())
  );

CREATE POLICY photos_update_own ON photos
  FOR UPDATE TO authenticated
  USING (captured_by = auth.uid())
  WITH CHECK (captured_by = auth.uid());

CREATE POLICY photos_delete_own ON photos
  FOR DELETE TO authenticated
  USING (captured_by = auth.uid());

-- ---------------------------------------------------------------------------
-- audit_log — insert-only by actor; read for assigned crew
-- ---------------------------------------------------------------------------
CREATE POLICY audit_insert_self ON audit_log
  FOR INSERT TO authenticated
  WITH CHECK (actor_id = auth.uid());

CREATE POLICY audit_select_all ON audit_log
  FOR SELECT TO authenticated
  USING (true);  -- PoC simplification; tighten in production

-- ============================================================================
-- End of RLS policies
-- ============================================================================
