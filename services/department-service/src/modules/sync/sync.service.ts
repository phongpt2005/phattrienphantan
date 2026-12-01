import { Injectable } from '@nestjs/common';
import { Prisma, PrismaClient, ResilientDatabaseService } from '@dms/database';
import { requireEnv } from '@dms/common';
import { RegistryClientService } from '../registry/registry-client.service';

/** Ngưỡng: quá khoảng này không có liên lạc thành công với trung tâm thì coi là OFFLINE. */
const OFFLINE_AFTER_MS = 30000;

export interface SyncStatus {
  department: string;
  mode: 'ONLINE' | 'OFFLINE';
  centralReachable: boolean;
  lastCentralOkAt: string | null;
  offlineForSeconds: number | null;
  outbox: {
    rowsTotal: number;
    rowsLast15m: number;
    /** Dung lượng WAL chưa được Debezium đọc (chờ gửi lên trung tâm). Đo bằng replication slot. */
    backlogBytes: number | null;
    slotActive: boolean | null;
    /**
     * Slot hỏng: đoạn WAL mà slot cần (restart_lsn) không còn trên máy chính. Xảy ra khi bản chép slot trên bản sao đã cũ
     * rồi bản sao đó lên làm chính (Debezium báo "requested WAL segment ... has already been removed" và kẹt mãi).
     * Watchdog connector dùng cờ này để tự sửa (tạm dừng connector, bỏ slot cho Patroni tạo lại, phát lại tài liệu).
     */
    slotBroken: boolean | null;
  };
  checkedAt: string;
}

@Injectable()
export class SyncService {
  constructor(
    private readonly prisma: PrismaClient,
    private readonly registry: RegistryClientService,
  ) {}

  /** Thăm dò trực tiếp trung tâm (không tin hoàn toàn vào ký ức), tối đa 2 giây. */
  private async probeCentral(): Promise<boolean> {
    const url = process.env.REGISTRY_URL;
    if (!url) return false;
    try {
      const res = await fetch(`${url}/health`, { signal: AbortSignal.timeout(2000) });
      return res.ok;
    } catch {
      return false;
    }
  }

  async status(): Promise<SyncStatus> {
    const now = Date.now();
    const reachable = await this.probeCentral();
    if (reachable) this.registry.lastCentralOkAt = now;
    const last = this.registry.lastCentralOkAt;
    const offline = !reachable || last === null || now - last > OFFLINE_AFTER_MS;

    const counts = await this.prisma.$queryRaw<Array<{ total: bigint; recent: bigint }>>(Prisma.sql`
      SELECT COUNT(*)::bigint AS total,
             COUNT(*) FILTER (WHERE occurred_at > NOW() - INTERVAL '15 minutes')::bigint AS recent
        FROM outbox`);
    let backlogBytes: number | null = null;
    let slotActive: boolean | null = null;
    let slotBroken: boolean | null = null;
    try {
      const slot = await this.prisma.$queryRaw<Array<{ active: boolean; backlog: bigint; broken: boolean | null }>>(Prisma.sql`
        SELECT s.active,
               pg_wal_lsn_diff(pg_current_wal_lsn(), s.confirmed_flush_lsn)::bigint AS backlog,
               -- So phần số đoạn (bỏ 8 ký tự timeline) của đoạn WAL slot cần với đoạn cũ nhất còn trong pg_wal
               (s.wal_status = 'lost'
                OR substr(pg_walfile_name(s.restart_lsn), 9) <
                   (SELECT min(substr(w.name, 9)) FROM pg_ls_waldir() w WHERE w.name ~ '^[0-9A-F]{24}$')) AS broken
          FROM pg_replication_slots s
         WHERE s.slot_type = 'logical' AND s.slot_name LIKE 'dbz%outbox'
         LIMIT 1`);
      if (slot.length) {
        backlogBytes = Number(slot[0].backlog);
        slotActive = slot[0].active;
        slotBroken = slot[0].broken;
      }
    } catch {
      /* không đọc được slot: để null, không đoán */
    }

    return {
      department: requireEnv('DEPT_CODE'),
      mode: offline ? 'OFFLINE' : 'ONLINE',
      centralReachable: reachable,
      lastCentralOkAt: last ? new Date(last).toISOString() : null,
      offlineForSeconds: offline && last ? Math.round((now - last) / 1000) : null,
      outbox: {
        rowsTotal: Number(counts[0]?.total ?? 0),
        rowsLast15m: Number(counts[0]?.recent ?? 0),
        backlogBytes,
        slotActive,
        slotBroken,
      },
      checkedAt: new Date(now).toISOString(),
    };
  }
}
