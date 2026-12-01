import React, { useCallback, useEffect, useRef, useState } from 'react';
import { CloudOff, DatabaseZap, FileCheck2, FilePen, Files, RefreshCw } from 'lucide-react';
import { searchApi } from '../services/api';
import { CentralDeptDocuments } from '../types';
import { AccessPill, Button, DocStatusPill, EmptyState, Kpi, LoadingRows, Panel, Pill, ROW, Td, Th } from './ui';

const POLL_MS = 5000;
const fmt = (s?: string | null) => (s ? new Date(s).toLocaleString('vi-VN') : '—');

/**
 * Kho tài liệu của một phòng THEO CSDL TRUNG TÂM, cho Ban Giám đốc. Không đọc máy chủ của phòng: đây là dữ liệu đã
 * đồng bộ lên trung tâm. Trung tâm sập thì giữ lần đọc gần nhất và báo rõ; nhân viên phòng (đọc thẳng máy chủ phòng)
 * vẫn thấy tài liệu mới, còn màn này chưa thấy. Trung tâm bật lại thì đồng bộ bù và màn này tự bắt kịp (đọc lại mỗi 5 s).
 */
export const CentralDeptView: React.FC<{ code: string; name?: string }> = ({ code, name }) => {
  const [data, setData] = useState<CentralDeptDocuments | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [downSince, setDownSince] = useState<string | null>(null);
  const [loading, setLoading] = useState(true);
  const seq = useRef(0);

  const load = useCallback(async () => {
    const id = ++seq.current;
    try {
      const d = await searchApi.getCentralDeptDocuments(code);
      if (id !== seq.current) return;
      setData(d);
      setError(null);
      setDownSince(null);
    } catch (e: any) {
      if (id !== seq.current) return;
      setError(e?.response?.data?.message || e?.message || 'Không đọc được CSDL trung tâm');
      setDownSince((prev) => prev ?? new Date().toISOString());
    } finally {
      if (id === seq.current) setLoading(false);
    }
  }, [code]);

  useEffect(() => {
    setData(null);
    setError(null);
    setDownSince(null);
    setLoading(true);
    void load();
    const t = setInterval(() => void load(), POLL_MS);
    return () => clearInterval(t);
  }, [load]);

  return (
    <div className="flex-1 min-h-0 overflow-y-auto p-6 space-y-5">
      <div className="flex items-start justify-between gap-4">
        <div>
          <h2 className="text-lg font-semibold text-slate-900">Kho {name || `phòng ${code}`} theo trung tâm</h2>
          <p className="mt-1 text-sm text-slate-500 max-w-3xl">
            Dữ liệu đã đồng bộ từ máy chủ của phòng lên CSDL trung tâm. Nhân viên phòng làm việc trên máy chủ của phòng; khi
            trung tâm tạm ngừng, tài liệu mới vẫn được tạo ở phòng nhưng chỉ hiện ở đây sau khi trung tâm chạy lại và đồng bộ bù.
          </p>
        </div>
        <Button size="sm" icon={RefreshCw} onClick={() => void load()}>
          Làm mới
        </Button>
      </div>

      {error && (
        <div role="alert" className="flex items-start gap-2.5 rounded-xl border border-amber-200 bg-amber-50 px-4 py-3 text-sm text-amber-900">
          <CloudOff className="w-4 h-4 mt-0.5 shrink-0" />
          <div>
            <div className="font-medium">CSDL trung tâm tạm ngừng từ {fmt(downSince)}</div>
            <div className="mt-0.5">
              {error}
              {data && <> Đang hiển thị lần đọc gần nhất (<span className="font-mono">{fmt(data.readAt)}</span>). Tự đọc lại mỗi 5 giây.</>}
            </div>
          </div>
        </div>
      )}

      {loading && !data ? (
        <LoadingRows label="Đang đọc CSDL trung tâm..." />
      ) : !data ? (
        <EmptyState title="Chưa đọc được dữ liệu của phòng từ trung tâm" hint="Màn này tự đọc lại khi trung tâm chạy." />
      ) : (
        <>
          <div className="grid grid-cols-2 xl:grid-cols-4 gap-4">
            <Kpi label="Tài liệu trên trung tâm" value={data.summary.total} icon={Files} />
            <Kpi label="Đã ban hành" value={data.summary.published} icon={FileCheck2} />
            <Kpi label="Bản nháp" value={data.summary.drafts} icon={FilePen} />
            <Kpi
              label="Đồng bộ gần nhất"
              value={<span className="font-mono text-base">{fmt(data.summary.lastSyncedAt)}</span>}
              icon={DatabaseZap}
              tone={error ? 'warning' : 'default'}
            />
          </div>

          <Panel
            title={`Tài liệu của ${data.department.name} trên trung tâm`}
            note={
              <span className="inline-flex items-center gap-2">
                <Pill tone={error ? 'warning' : 'success'}>{error ? 'Trung tâm tạm ngừng' : 'Đang đồng bộ'}</Pill>
                <span className="font-mono text-xs text-slate-500">đọc lúc {fmt(data.readAt)}</span>
              </span>
            }
          >
            {data.documents.length === 0 ? (
              <EmptyState title="Phòng chưa có tài liệu nào trên trung tâm" />
            ) : (
              <div className="overflow-x-auto">
                <table className="w-full text-left">
                  <thead>
                    <tr className="border-b border-slate-200 bg-slate-50">
                      <Th>Mã hồ sơ</Th>
                      <Th>Tên tài liệu</Th>
                      <Th>Phạm vi</Th>
                      <Th>Trạng thái</Th>
                      <Th>Người tạo</Th>
                      <Th>Đồng bộ lúc</Th>
                    </tr>
                  </thead>
                  <tbody>
                    {data.documents.map((d) => (
                      <tr key={String(d.central_doc_id)} className={ROW}>
                        <Td className="font-mono text-xs text-slate-600">#DOC-{String(d.source_doc_id)}</Td>
                        <Td className="font-medium text-slate-900">{d.title}</Td>
                        <Td>
                          <AccessPill level={d.access_level} />
                        </Td>
                        <Td>
                          <DocStatusPill status={d.status} />
                        </Td>
                        <Td className="text-slate-600">{d.owner_name || '—'}</Td>
                        <Td className="font-mono text-xs text-slate-600">{fmt(d.synced_at)}</Td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            )}
          </Panel>
        </>
      )}
    </div>
  );
};
