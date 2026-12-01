import { Pool } from 'pg';

export interface PatroniGroup {
  label: string;
  members: string[];
}

/**
 * Danh sách cụm Patroni để theo dõi = cấu hình (PATRONI_CLUSTERS) + mọi phòng trong danh bạ chưa có trong cấu hình.
 * Phòng mới mở bằng script thêm phòng (vd Marketing) tự có mặt ở màn Giám sát và Theo dõi chuyển đổi, không phải sửa
 * cấu hình. Chỉ bật khi PATRONI_AUTO_DEPTS=true (cụm 3 máy: CSDL phòng đặt tên <mã>-pg-1..3). Danh bạ đọc từ CSDL trung
 * tâm, lưu 30 giây; trung tâm không đọc được thì giữ danh sách đã có (không làm mất dòng nào trên màn hình).
 */
export class DeptClusterList {
  private codes: Array<{ code: string; name: string }> = [];
  private at = 0;

  constructor(
    private readonly pool: Pool,
    private readonly base: PatroniGroup[],
  ) {}

  async list(): Promise<PatroniGroup[]> {
    if (process.env.PATRONI_AUTO_DEPTS !== 'true') return this.base;
    if (Date.now() - this.at > 30_000) {
      try {
        const r = await this.pool.query(
          `SELECT dept_code, dept_name FROM department WHERE lifecycle <> 'RETIRED' ORDER BY department_id`,
        );
        this.codes = r.rows.map((x: any) => ({ code: String(x.dept_code), name: String(x.dept_name) }));
        this.at = Date.now();
      } catch {
        /* trung tâm không đọc được: giữ danh sách cũ */
      }
    }
    const out = [...this.base];
    for (const { code } of this.codes) {
      const lc = code.toLowerCase();
      if (out.some((g) => g.members.some((m) => m.startsWith(`${lc}-pg-`)))) continue;
      out.push({ label: `Phòng ${code}`, members: [1, 2, 3].map((n) => `${lc}-pg-${n}:8008`) });
    }
    return out;
  }
}
