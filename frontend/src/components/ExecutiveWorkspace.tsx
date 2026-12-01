import React, { useState } from 'react';
import { useAuth } from '../context/AuthContext';
import { useDepartments } from '../context/DepartmentContext';
import { WorkspaceTab } from './WorkspaceTab';
import { CentralDeptView } from './CentralDeptView';
import { SELECT } from './ui';

/**
 * Kho hồ sơ cho Ban Giám đốc: chọn xem kho của phòng đang đăng nhập (đọc thẳng máy chủ phòng, như mọi người dùng của
 * phòng) hoặc kho của bất kỳ phòng nào THEO TRUNG TÂM (dữ liệu đã đồng bộ). Hai cách xem cố ý khác nhau khi trung tâm
 * tạm ngừng, và hội tụ lại khi trung tâm chạy lại (đồng bộ bù).
 */
export const ExecutiveWorkspace: React.FC = () => {
  const { user } = useAuth();
  const { departments } = useDepartments();
  const own = user?.departmentCode ?? '';
  const [view, setView] = useState<string>('OWN');
  const picked = departments.find((d) => d.code === view);

  return (
    <div className="flex flex-1 min-h-0 w-full flex-col">
      <div className="flex flex-wrap items-center gap-3 border-b border-slate-200 bg-card px-5 py-2.5">
        <label htmlFor="exec-view" className="text-sm font-medium text-slate-700">
          Kho đang xem
        </label>
        <select id="exec-view" value={view} onChange={(e) => setView(e.target.value)} className={`${SELECT} min-w-[18rem]`}>
          <option value="OWN">Phòng {own} (trực tiếp máy chủ phòng)</option>
          {departments.map((d) => (
            <option key={d.code} value={d.code}>
              {d.name} ({d.code}) theo trung tâm
            </option>
          ))}
        </select>
        <span className="text-xs text-slate-500">
          {view === 'OWN'
            ? 'Đọc thẳng máy chủ của phòng: vẫn chạy khi trung tâm tạm ngừng.'
            : 'Dữ liệu đã đồng bộ lên trung tâm: trung tâm tạm ngừng thì giữ lần đọc gần nhất, chạy lại thì tự bắt kịp.'}
        </span>
      </div>
      {view === 'OWN' ? <WorkspaceTab /> : <CentralDeptView code={view} name={picked?.name} />}
    </div>
  );
};
