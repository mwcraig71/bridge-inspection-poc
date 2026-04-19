import {
  AbstractPowerSyncDatabase,
  PowerSyncBackendConnector,
  UpdateType,
} from '@powersync/react-native';
import { supabase } from './supabase';

/**
 * SupabaseConnector — bridges PowerSync (local SQLite) and Supabase (remote PG).
 *   fetchCredentials(): gives PowerSync the JWT + instance URL so it can establish a
 *     sync connection scoped to the current user.
 *   uploadData(): runs whenever there are pending local writes. Ships them to Supabase
 *     via REST so they get written to Postgres (and then stream back to all clients).
 */
export class SupabaseConnector implements PowerSyncBackendConnector {
  async fetchCredentials() {
    const { data: { session }, error } = await supabase.auth.getSession();

    if (error) {
      console.error('Supabase getSession error:', error);
      throw error;
    }
    if (!session) {
      throw new Error('No Supabase session — user is not logged in');
    }

    return {
      endpoint: process.env.EXPO_PUBLIC_POWERSYNC_URL!,
      token: session.access_token,
      expiresAt: session.expires_at ? new Date(session.expires_at * 1000) : undefined,
    };
  }

  async uploadData(database: AbstractPowerSyncDatabase) {
    const transaction = await database.getNextCrudTransaction();
    if (!transaction) return;

    try {
      for (const op of transaction.crud) {
        const table = supabase.from(op.table);

        switch (op.op) {
          case UpdateType.PUT: {
            const row = { ...op.opData, id: op.id };
            const { error } = await table.upsert(row);
            if (error) throw error;
            break;
          }
          case UpdateType.PATCH: {
            if (!op.opData) break;
            const { error } = await table.update(op.opData).eq('id', op.id);
            if (error) throw error;
            break;
          }
          case UpdateType.DELETE: {
            const { error } = await table.delete().eq('id', op.id);
            if (error) throw error;
            break;
          }
        }
      }
      await transaction.complete();
    } catch (error) {
      console.error('PowerSync upload error:', error);
      throw error;
    }
  }
}
