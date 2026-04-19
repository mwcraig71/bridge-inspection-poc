import { PowerSyncDatabase } from '@powersync/react-native';
import { AppSchema } from './AppSchema';
import { SupabaseConnector } from './SupabaseConnector';

/**
 * Singleton PowerSync database for the app.
 * call init() once on app startup, then connect(connector) after the user signs in.
 */
export const powersync = new PowerSyncDatabase({
  schema: AppSchema,
  database: {
    dbFilename: 'bridges.db',
  },
});

let connected = false;

export async function connectPowerSync() {
  if (connected) return;
  await powersync.connect(new SupabaseConnector());
  connected = true;
}

export async function disconnectPowerSync() {
  if (!connected) return;
  await powersync.disconnect();
  connected = false;
}
