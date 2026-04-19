import { column, Schema, Table } from '@powersync/react-native';

/**
 * PowerSync local schema — mirrors the tables we sync from Supabase.
 * The `id` column is the primary key and is implicit; don't declare it.
 * Types must align with Supabase column types where practical.
 */

const bridges = new Table({
  id_display: column.text,
  facility_carried: column.text,
  feature_intersected: column.text,
  district: column.text,
  county: column.text,
  latitude: column.real,
  longitude: column.real,
  total_length_ft: column.real,
  width_out_to_out_ft: column.real,
  width_curb_curb_ft: column.real,
  skew_deg: column.integer,
  year_built: column.integer,
  source_provenance: column.text,
  created_at: column.text,
  updated_at: column.text,
});

const profiles = new Table({
  email: column.text,
  full_name: column.text,
  role: column.text,
  ncbi_id: column.text,
  created_at: column.text,
  updated_at: column.text,
});

const inspections = new Table({
  bridge_id: column.text,
  inspection_date: column.text,
  tl_user_id: column.text,
  atl_user_id: column.text,
  crew_mode: column.text,
  status: column.text,
  created_at: column.text,
  updated_at: column.text,
});

const section_assignments = new Table({
  inspection_id: column.text,
  section_code: column.text,
  owner_user_id: column.text,
});

const component_ratings = new Table({
  inspection_id: column.text,
  section_code: column.text,
  rating_nbi: column.text,
  comment: column.text,
  updated_by: column.text,
  updated_at: column.text,
});

const defects = new Table({
  inspection_id: column.text,
  section_code: column.text,
  defect_type: column.text,
  severity: column.integer,
  size_value: column.real,
  size_unit: column.text,
  length_ft: column.real,
  location_text: column.text,
  description: column.text,
  created_by: column.text,
  created_at: column.text,
  updated_at: column.text,
});

const photos = new Table({
  inspection_id: column.text,
  storage_path: column.text,
  inspector_category: column.text,
  include_in_marketing: column.integer,
  description: column.text,
  gps_latitude: column.real,
  gps_longitude: column.real,
  gps_accuracy_m: column.real,
  defect_id: column.text,
  captured_by: column.text,
  captured_at: column.text,
  upload_status: column.text,
});

const audit_log = new Table({
  table_name: column.text,
  row_id: column.text,
  field_name: column.text,
  old_value: column.text,
  new_value: column.text,
  actor_id: column.text,
  action: column.text,
  device_id: column.text,
  occurred_at: column.text,
});

export const AppSchema = new Schema({
  bridges,
  profiles,
  inspections,
  section_assignments,
  component_ratings,
  defects,
  photos,
  audit_log,
});

export type Database = (typeof AppSchema)['types'];
