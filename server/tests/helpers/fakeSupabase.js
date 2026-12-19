// Faux client Supabase en mémoire : couvre le sous-ensemble de l'API utilisé par
// SupabaseStore pour la config admin, les codes OTP et les essais par appareil.
export function createFakeSupabase() {
  const tables = {};
  const rowsOf = (name) => (tables[name] ||= []);

  function query(table) {
    const filters = [];
    let order = null;
    let limit = null;
    let op = { kind: 'select' };
    let wantSelect = false;

    const apply = () => {
      let rows = rowsOf(table).filter((r) => filters.every((f) => f(r)));
      if (order) {
        rows = [...rows].sort((a, b) => (a[order.col] > b[order.col] ? 1 : -1) * (order.asc ? 1 : -1));
      }
      if (limit !== null) rows = rows.slice(0, limit);
      return rows;
    };

    const run = () => {
      if (op.kind === 'insert') {
        const list = (Array.isArray(op.values) ? op.values : [op.values]).map((v) => ({
          id: v.id ?? `${table}-${rowsOf(table).length + 1}`,
          attempts: 0,
          used_at: null,
          created_at: new Date(Date.now() + rowsOf(table).length).toISOString(),
          ...v,
        }));
        rowsOf(table).push(...list);
        return list;
      }
      if (op.kind === 'upsert') {
        const key = op.onConflict;
        const out = [];
        for (const v of Array.isArray(op.values) ? op.values : [op.values]) {
          const existing = rowsOf(table).find((r) => r[key] === v[key]);
          if (existing) {
            if (!op.ignoreDuplicates) Object.assign(existing, v);
          } else {
            rowsOf(table).push({ created_at: new Date().toISOString(), ...v });
          }
          out.push(v);
        }
        return out;
      }
      if (op.kind === 'update') {
        const rows = apply();
        rows.forEach((r) => Object.assign(r, op.values));
        return rows;
      }
      if (op.kind === 'delete') {
        const rows = apply();
        tables[table] = rowsOf(table).filter((r) => !rows.includes(r));
        return rows;
      }
      return apply();
    };

    const builder = {
      select() { wantSelect = true; return builder; },
      insert(values) { op = { kind: 'insert', values }; return builder; },
      upsert(values, opts = {}) { op = { kind: 'upsert', values, ...opts }; return builder; },
      update(values) { op = { kind: 'update', values }; return builder; },
      delete() { op = { kind: 'delete' }; return builder; },
      eq(col, val) { filters.push((r) => r[col] === val); return builder; },
      neq(col, val) { filters.push((r) => r[col] !== val); return builder; },
      is(col, val) { filters.push((r) => (r[col] ?? null) === val); return builder; },
      in(col, vals) { filters.push((r) => vals.includes(r[col])); return builder; },
      order(col, { ascending = true } = {}) { order = { col, asc: ascending }; return builder; },
      limit(n) { limit = n; return builder; },
      maybeSingle() { const rows = run(); return Promise.resolve({ data: rows[0] ?? null, error: null }); },
      single() {
        const rows = run();
        return Promise.resolve(rows.length ? { data: rows[0], error: null } : { data: null, error: { message: 'no rows' } });
      },
      then(resolve, reject) {
        try {
          const rows = run();
          resolve({ data: wantSelect || op.kind === 'select' ? rows : null, error: null });
        } catch (e) {
          reject(e);
        }
      },
    };
    return builder;
  }

  return { from: query, tables };
}
