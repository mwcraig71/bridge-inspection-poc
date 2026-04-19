import 'react-native-get-random-values';
import React, { useEffect, useState } from 'react';
import {
  ActivityIndicator,
  Alert,
  FlatList,
  SafeAreaView,
  StyleSheet,
  Text,
  TextInput,
  TouchableOpacity,
  View,
} from 'react-native';
import type { Session } from '@supabase/supabase-js';
import { supabase } from './lib/supabase';
import { powersync, connectPowerSync, disconnectPowerSync } from './lib/powersync';

type BridgeRow = {
  id: string;
  id_display: string;
  facility_carried: string | null;
  feature_intersected: string | null;
  district: string | null;
  county: string | null;
};

export default function App() {
  const [bootLoading, setBootLoading] = useState(true);
  const [session, setSession] = useState<Session | null>(null);
  const [email, setEmail] = useState('tl@strinteg.test');
  const [password, setPassword] = useState('');
  const [busy, setBusy] = useState(false);
  const [bridges, setBridges] = useState<BridgeRow[]>([]);
  const [syncStatus, setSyncStatus] = useState<string>('Disconnected');

  // Boot: open PowerSync local DB and hydrate session
  useEffect(() => {
    (async () => {
      try {
        await powersync.init();
        const { data: { session } } = await supabase.auth.getSession();
        setSession(session);
        if (session) await bootConnected();
      } catch (err: any) {
        console.error('Boot error:', err);
        Alert.alert('Boot error', err.message ?? String(err));
      } finally {
        setBootLoading(false);
      }
    })();

    const { data: { subscription } } = supabase.auth.onAuthStateChange(async (_event, s) => {
      setSession(s);
      if (s) {
        await bootConnected();
      } else {
        await disconnectPowerSync();
        setSyncStatus('Disconnected');
        setBridges([]);
      }
    });
    return () => subscription.unsubscribe();
  }, []);

  async function bootConnected() {
    try {
      await connectPowerSync();
      setSyncStatus('Connected');

      // Reactive watch: whenever the local bridges table changes, update state
      powersync.watch(
        'SELECT id, id_display, facility_carried, feature_intersected, district, county FROM bridges ORDER BY id',
        [],
        {
          onResult: (result) => {
            const rows: BridgeRow[] = [];
            const length = result.rows?.length ?? 0;
            for (let i = 0; i < length; i++) {
              rows.push(result.rows!.item(i) as BridgeRow);
            }
            setBridges(rows);
          },
        }
      );
    } catch (err: any) {
      console.error('Connect error:', err);
      setSyncStatus(`Error: ${err.message ?? err}`);
    }
  }

  async function handleLogin() {
    setBusy(true);
    const { error } = await supabase.auth.signInWithPassword({ email, password });
    setBusy(false);
    if (error) Alert.alert('Login failed', error.message);
  }

  async function handleLogout() {
    setBusy(true);
    await disconnectPowerSync();
    await supabase.auth.signOut();
    setBusy(false);
  }

  if (bootLoading) {
    return (
      <SafeAreaView style={[styles.container, styles.center]}>
        <ActivityIndicator size="large" />
        <Text style={styles.subtitle}>Initializing local database…</Text>
      </SafeAreaView>
    );
  }

  if (!session) {
    return (
      <SafeAreaView style={styles.container}>
        <View style={styles.center}>
          <Text style={styles.title}>Bridge Inspection PoC</Text>
          <Text style={styles.subtitle}>Sign in to continue</Text>
          <TextInput
            style={styles.input}
            placeholder="Email"
            value={email}
            onChangeText={setEmail}
            autoCapitalize="none"
            keyboardType="email-address"
            autoCorrect={false}
          />
          <TextInput
            style={styles.input}
            placeholder="Password"
            value={password}
            onChangeText={setPassword}
            secureTextEntry
          />
          <TouchableOpacity
            style={[styles.button, busy && { opacity: 0.6 }]}
            onPress={handleLogin}
            disabled={busy}
          >
            <Text style={styles.buttonText}>{busy ? 'Signing in…' : 'Sign in'}</Text>
          </TouchableOpacity>
          <Text style={styles.hint}>
            Test users: tl@strinteg.test / atl@strinteg.test
          </Text>
        </View>
      </SafeAreaView>
    );
  }

  return (
    <SafeAreaView style={styles.container}>
      <View style={styles.header}>
        <View style={{ flex: 1 }}>
          <Text style={styles.title}>Assigned Bridges</Text>
          <Text style={styles.subtitle}>
            {session.user.email} · Sync: {syncStatus}
          </Text>
        </View>
        <TouchableOpacity onPress={handleLogout} disabled={busy}>
          <Text style={styles.link}>Log out</Text>
        </TouchableOpacity>
      </View>

      <FlatList
        data={bridges}
        keyExtractor={(item) => item.id}
        renderItem={({ item }) => (
          <View style={styles.card}>
            <Text style={styles.cardTitle}>{item.id_display}</Text>
            <Text style={styles.cardSubtitle}>
              {item.facility_carried}
              {item.feature_intersected ? ` over ${item.feature_intersected}` : ''}
            </Text>
            <Text style={styles.meta}>
              District {item.district ?? '—'} · County {item.county ?? '—'}
            </Text>
          </View>
        )}
        ListEmptyComponent={
          <View style={styles.empty}>
            <Text style={styles.subtitle}>
              No bridges yet. If this persists after 10 seconds, check:
            </Text>
            <Text style={styles.hint}>• PowerSync Health tab in the dashboard</Text>
            <Text style={styles.hint}>• .env.local has the right URL + keys</Text>
            <Text style={styles.hint}>• The logged-in user is assigned to an inspection</Text>
          </View>
        }
      />
    </SafeAreaView>
  );
}

const styles = StyleSheet.create({
  container: { flex: 1, padding: 20, backgroundColor: '#fff' },
  center: { flex: 1, justifyContent: 'center' },
  title: { fontSize: 24, fontWeight: 'bold', color: '#1F3A5F' },
  subtitle: { fontSize: 14, color: '#666', marginTop: 4 },
  hint: { fontSize: 12, color: '#999', marginTop: 8 },
  input: {
    borderWidth: 1,
    borderColor: '#ccc',
    padding: 12,
    borderRadius: 8,
    marginTop: 12,
    fontSize: 16,
  },
  button: {
    backgroundColor: '#1F3A5F',
    padding: 14,
    borderRadius: 8,
    marginTop: 16,
    alignItems: 'center',
  },
  buttonText: { color: '#fff', fontWeight: 'bold', fontSize: 16 },
  header: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    marginBottom: 16,
  },
  card: {
    borderWidth: 1,
    borderColor: '#e5e7eb',
    padding: 14,
    borderRadius: 8,
    marginBottom: 10,
    backgroundColor: '#f9fafb',
  },
  cardTitle: { fontSize: 16, fontWeight: 'bold', color: '#1F3A5F', marginBottom: 4 },
  cardSubtitle: { fontSize: 14, color: '#333' },
  meta: { fontSize: 12, color: '#666', marginTop: 6 },
  empty: { padding: 20 },
  link: { color: '#1F3A5F', fontWeight: '600' },
});
