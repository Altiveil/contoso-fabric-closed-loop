import { useCallback, useEffect, useMemo, useState } from 'react';

import { getRayfinClient } from './lib/rayfin-client';

type CaseRow = {
  caseId: string;
  incidentId: string;
  identityType: string;
  identityKey: string;
  customerId?: string | null;
  victimTier: string;
  errorCount: number;
  firstErrorAt?: string | Date | null;
  estimatedLossJpy: number;
  actionStatus: string;
  deliveryChannel?: string | null;
  couponCode?: string | null;
  operatorEmail?: string | null;
  operatorNote?: string | null;
};

const CASE_FIELDS = [
  'caseId',
  'incidentId',
  'identityType',
  'identityKey',
  'customerId',
  'victimTier',
  'errorCount',
  'firstErrorAt',
  'estimatedLossJpy',
  'actionStatus',
  'deliveryChannel',
  'couponCode',
  'operatorEmail',
  'operatorNote',
] as const;

const PAGE_SIZE = 15;

type Filter = 'PENDING' | 'DONE' | 'ALL';

const TIER_RANK: Record<string, number> = {
  TIER1_UNRECOVERED: 0,
  TIER2_INQUIRY: 1,
  TIER3_RECOVERED: 2,
};

const CSS = `
  .ops-btn-approve {
    background: #0b6e4f; color: #fff; border: 1px solid #0b6e4f;
    padding: 4px 14px; border-radius: 6px; font-size: 12px; font-weight: 600;
    cursor: pointer; transition: background 0.15s ease, transform 0.05s ease;
  }
  .ops-btn-approve:hover:not(:disabled) { background: #09573f; border-color: #09573f; }
  .ops-btn-approve:active:not(:disabled) { transform: scale(0.96); }
  .ops-btn-approve:disabled { background: #9db8b0; border-color: #9db8b0; cursor: wait; }
  .ops-tab {
    background: #fff; color: #333; border: 1px solid #bbb;
    padding: 5px 14px; border-radius: 999px; font-size: 12.5px;
    cursor: pointer; transition: all 0.15s ease;
  }
  .ops-tab:hover { border-color: #0b6e4f; color: #0b6e4f; }
  .ops-tab.active { background: #0b6e4f; border-color: #0b6e4f; color: #fff; font-weight: 700; }
  .ops-page-btn {
    background: #fff; border: 1px solid #bbb; border-radius: 6px;
    padding: 4px 12px; font-size: 12.5px; cursor: pointer; transition: all 0.15s ease;
  }
  .ops-page-btn:hover:not(:disabled) { border-color: #0b6e4f; color: #0b6e4f; }
  .ops-page-btn:disabled { opacity: 0.4; cursor: default; }
  .ops-table tbody tr { transition: background 0.1s ease; }
  .ops-table tbody tr:hover { background: #f2f7f4; }
  .ops-table thead th {
    position: sticky; top: 0; background: #fff; z-index: 1;
    text-align: left; border-bottom: 2px solid #ccc; padding: 6px 8px;
  }
  .ops-table td { padding: 4px 8px; }
  .ops-input {
    border: 1px solid #ccc; border-radius: 4px; padding: 3px 6px; font-size: 12.5px;
  }
  .ops-input:focus { outline: 2px solid #0b6e4f55; border-color: #0b6e4f; }
  .ops-badge-null {
    display: inline-block; background: #fff3e0; color: #b26a00;
    border: 1px solid #ffcc80; border-radius: 4px;
    padding: 0 5px; font-size: 11px; font-weight: 600; white-space: nowrap;
  }
`;

function formatDate(value: string | Date | null | undefined): string {
  if (!value) return '-';
  const d = value instanceof Date ? value : new Date(value);
  return Number.isNaN(d.getTime()) ? String(value) : d.toLocaleString('ja-JP');
}

async function resolveActor(client: unknown): Promise<string> {
  try {
    const c = client as {
      auth?: {
        getSession?: () =>
          | { user?: { email?: string; id?: string } }
          | Promise<{ user?: { email?: string; id?: string } }>;
      };
    };
    const session = await c.auth?.getSession?.();
    return session?.user?.email ?? session?.user?.id ?? 'comp-ops-app';
  } catch {
    return 'comp-ops-app';
  }
}

function App() {
  const [cases, setCases] = useState<CaseRow[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [message, setMessage] = useState<string | null>(null);
  const [warning, setWarning] = useState<string | null>(null);
  const [busyId, setBusyId] = useState<string | null>(null);
  const [filter, setFilter] = useState<Filter>('PENDING');
  const [page, setPage] = useState(0);
  const [inputs, setInputs] = useState<
    Record<string, { coupon: string; note: string }>
  >({});

  const load = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const client = await getRayfinClient();
      const entity = client.connectors.contoso_comp_db.CompensationActions;
      const all: CaseRow[] = [];
      let cursor: string | undefined;
      for (;;) {
        let query = entity
          .select([...CASE_FIELDS])
          .orderBy({ firstErrorAt: 'asc' })
          .orderBy({ caseId: 'asc' })
          .first(100);
        if (cursor) query = query.after(cursor);
        const result = await query.executePaginated();
        all.push(...(result.items as CaseRow[]));
        if (!result.hasNextPage || !result.endCursor) break;
        cursor = result.endCursor;
      }
      setCases(all);
    } catch (err) {
      setError(err instanceof Error ? err.message : String(err));
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void load();
  }, [load]);


  const approve = useCallback(
    async (row: CaseRow) => {
      const input = inputs[row.caseId] ?? { coupon: '', note: '' };
      setBusyId(row.caseId);
      setMessage(null);
      setWarning(null);
      try {
        const client = await getRayfinClient();
        const actor = await resolveActor(client);
        const fns = (
          client as unknown as {
            functions: {
              approveCompensation: {
                invoke: (input: object) => Promise<unknown>;
              };
            };
          }
        ).functions;
        const res = await fns.approveCompensation.invoke({
          caseId: row.caseId,
          couponCode: input.coupon,
          operatorNote: input.note,
          operatorEmail: actor === 'comp-ops-app' ? '' : actor,
          deliveryChannel:
            row.customerId == null && !row.deliveryChannel
              ? 'APP_BANNER_ON_NEXT_LAUNCH'
              : '',
        });
        const text = typeof res === 'string' ? res : JSON.stringify(res);
        if (text.startsWith('OK:')) {
          setMessage(`${text} (by ${actor})`);
        } else if (text.startsWith('SKIP:')) {
          setMessage(text);
        } else {
          setWarning(text);
        }
        await load();
      } catch (err) {
        setError(err instanceof Error ? err.message : String(err));
      } finally {
        setBusyId(null);
      }
    },
    [inputs, load],
  );

  const pendingCount = cases.filter((c) => c.actionStatus === 'PENDING').length;
  const processedCount = cases.length - pendingCount;

  const visible = useMemo(() => {
    const filtered =
      filter === 'ALL'
        ? [...cases]
        : filter === 'DONE'
          ? cases.filter((c) => c.actionStatus !== 'PENDING')
          : cases.filter((c) => c.actionStatus === filter);
    filtered.sort((a, b) => {
      const rankDiff =
        (TIER_RANK[a.victimTier] ?? 99) - (TIER_RANK[b.victimTier] ?? 99);
      if (rankDiff !== 0) return rankDiff;
      const ta = a.firstErrorAt ? new Date(a.firstErrorAt).getTime() : 0;
      const tb = b.firstErrorAt ? new Date(b.firstErrorAt).getTime() : 0;
      return ta - tb;
    });
    return filtered;
  }, [cases, filter]);
  const pageCount = Math.max(1, Math.ceil(visible.length / PAGE_SIZE));
  const pageRows = visible.slice(page * PAGE_SIZE, (page + 1) * PAGE_SIZE);

  const tabs: { key: Filter; label: string }[] = [
    { key: 'PENDING', label: `未処理 (${pendingCount})` },
    { key: 'DONE', label: `処理済み (${processedCount})` },
    { key: 'ALL', label: `全件 (${cases.length})` },
  ];

  return (
    <div style={{ maxWidth: 1100, margin: '0 auto', padding: '16px 24px' }}>
      <style>{CSS}</style>
      <h1 style={{ fontSize: 21, fontWeight: 700, margin: 0 }}>
        補償ケース運用 — INC-ANDROID-PAY-540
      </h1>
      <p style={{ color: '#555', margin: '4px 0 0' }}>
        contoso_comp_db / compensation_actions
      </p>

      <div style={{ display: 'flex', gap: 8, marginTop: 12 }}>
        {tabs.map((t) => (
          <button
            key={t.key}
            className={`ops-tab${filter === t.key ? ' active' : ''}`}
            onClick={() => {
              setFilter(t.key);
              setPage(0);
            }}
          >
            {t.label}
          </button>
        ))}
      </div>

      {error && (
        <div
          style={{
            background: '#fdecea',
            border: '1px solid #f5c2c0',
            padding: 12,
            borderRadius: 8,
            marginTop: 12,
            whiteSpace: 'pre-wrap',
          }}
        >
          エラー: {error}
        </div>
      )}
      {warning && (
        <div
          style={{
            background: '#fff8e1',
            border: '1px solid #ffe082',
            padding: 10,
            borderRadius: 8,
            marginTop: 12,
            whiteSpace: 'pre-wrap',
          }}
        >
          {warning}
        </div>
      )}
      {message && (
        <div
          style={{
            background: '#e8f5e9',
            border: '1px solid #a5d6a7',
            padding: 10,
            borderRadius: 8,
            marginTop: 12,
          }}
        >
          {message}
        </div>
      )}
      {loading && <p style={{ marginTop: 16 }}>読み込み中…</p>}

      {!loading && !error && (
        <>
          <div
            style={{
              maxHeight: 'calc(100vh - 260px)',
              overflowY: 'auto',
              marginTop: 12,
              border: '1px solid #e0e0e0',
              borderRadius: 8,
            }}
          >
            <table
              className="ops-table"
              style={{ width: '100%', borderCollapse: 'collapse', fontSize: 12.5 }}
            >
              <thead>
                <tr>
                  {['Tier', '顧客', 'エラー数', '初回エラー', '推定損失', '状態', 'クーポン', 'メモ', '操作'].map(
                    (h) => (
                      <th key={h}>{h}</th>
                    ),
                  )}
                </tr>
              </thead>
              <tbody>
                {pageRows.map((row) => {
                  const input = inputs[row.caseId] ?? { coupon: '', note: '' };
                  const isPending = row.actionStatus === 'PENDING';
                  return (
                    <tr key={row.caseId} style={{ borderBottom: '1px solid #eee' }}>
                      <td>{row.victimTier}</td>
                      <td>
                        {row.customerId ?? '-'}
                        {row.customerId == null && (
                          <>
                            {' '}
                            <span className="ops-badge-null">
                              ID未解決：アプリ内バナー限定
                            </span>
                          </>
                        )}
                      </td>
                      <td>{row.errorCount}</td>
                      <td>{formatDate(row.firstErrorAt)}</td>
                      <td style={{ textAlign: 'right' }}>
                        {Number(row.estimatedLossJpy).toLocaleString('ja-JP')} 円
                      </td>
                      <td style={{ fontWeight: isPending ? 700 : 400 }}>
                        {row.actionStatus}
                      </td>
                      <td>
                        {isPending ? (
                          <input
                            className="ops-input"
                            value={input.coupon}
                            placeholder="APOLOGY500"
                            onChange={(e) =>
                              setInputs((prev) => ({
                                ...prev,
                                [row.caseId]: { ...input, coupon: e.target.value },
                              }))
                            }
                            style={{ width: 96 }}
                          />
                        ) : (
                          (row.couponCode ?? '-')
                        )}
                      </td>
                      <td>
                        {isPending ? (
                          <input
                            className="ops-input"
                            value={input.note}
                            placeholder="対応メモ"
                            onChange={(e) =>
                              setInputs((prev) => ({
                                ...prev,
                                [row.caseId]: { ...input, note: e.target.value },
                              }))
                            }
                            style={{ width: 130 }}
                          />
                        ) : (
                          (row.operatorNote ?? '-')
                        )}
                      </td>
                      <td>
                        {isPending && (
                          <button
                            className="ops-btn-approve"
                            onClick={() => void approve(row)}
                            disabled={busyId === row.caseId}
                          >
                            {busyId === row.caseId ? '処理中…' : '承認'}
                          </button>
                        )}
                      </td>
                    </tr>
                  );
                })}
                {pageRows.length === 0 && (
                  <tr>
                    <td colSpan={9} style={{ textAlign: 'center', color: '#777', padding: 16 }}>
                      該当するケースはありません
                    </td>
                  </tr>
                )}
              </tbody>
            </table>
          </div>

          <div
            style={{
              display: 'flex',
              alignItems: 'center',
              gap: 10,
              marginTop: 10,
            }}
          >
            <button
              className="ops-page-btn"
              disabled={page <= 0}
              onClick={() => setPage((p) => Math.max(0, p - 1))}
            >
              ← 前へ
            </button>
            <span style={{ fontSize: 12.5, color: '#555' }}>
              {page + 1} / {pageCount} ページ（{visible.length} 件中{' '}
              {visible.length === 0 ? 0 : page * PAGE_SIZE + 1}〜
              {Math.min(visible.length, (page + 1) * PAGE_SIZE)} 件）
            </span>
            <button
              className="ops-page-btn"
              disabled={page >= pageCount - 1}
              onClick={() => setPage((p) => Math.min(pageCount - 1, p + 1))}
            >
              次へ →
            </button>
          </div>
        </>
      )}
    </div>
  );
}

export default App;
