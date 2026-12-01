import { BadRequestException, Injectable, Logger, NotFoundException, ServiceUnavailableException } from '@nestjs/common';
import { Pool } from 'pg';

@Injectable()
export class ExecutiveService {
  private readonly logger = new Logger(ExecutiveService.name);

  constructor(private readonly pool: Pool) {}

  /**
   * Bảng điều khiển tổng quan dành cho Ban Giám Đốc (Executive Dashboard)
   */
  async getDashboard() {
    // 1. Tổng số tài liệu đang hoạt động toàn doanh nghiệp
    const totalDocsResult = await this.pool.query(
      `SELECT COUNT(*) AS total_documents FROM search_document WHERE status != 'DELETED';`,
    );

    // 2. Thống kê tài liệu và dung lượng/lần đồng bộ theo từng phòng ban
    const deptStatsResult = await this.pool.query(`
      SELECT 
        dept.department_id,
        dept.dept_code,
        dept.dept_name,
        dept.lifecycle,
        COUNT(d.central_doc_id) AS active_documents,
        MAX(d.synced_at) AS last_synced_at
      FROM department dept
      LEFT JOIN search_document d ON dept.department_id = d.department_id AND d.status != 'DELETED'
      WHERE dept.lifecycle <> 'RETIRED'
      GROUP BY dept.department_id, dept.dept_code, dept.dept_name, dept.lifecycle
      ORDER BY dept.department_id ASC;
    `);

    // 3. Thống kê theo trạng thái văn bản (DRAFT, PUBLISHED, ARCHIVED, DELETED)
    const statusStatsResult = await this.pool.query(`
      SELECT status, COUNT(*) AS count 
      FROM search_document 
      GROUP BY status 
      ORDER BY count DESC;
    `);

    // 4. Thống kê chia sẻ liên phòng ban (Cross-department Sharing)
    const shareStatsResult = await this.pool.query(`
      SELECT 
        COUNT(*) AS total_shares_created,
        COUNT(*) FILTER (WHERE NOT revoked AND (exp IS NULL OR exp > NOW())) AS active_shares,
        COUNT(*) FILTER (WHERE revoked OR (exp IS NOT NULL AND exp <= NOW())) AS expired_or_revoked_shares
      FROM (
        SELECT COALESCE((sh->>'revoked')::boolean, FALSE) AS revoked, (sh->>'expiresAt')::timestamptz AS exp
          FROM search_document d CROSS JOIN LATERAL jsonb_array_elements(d.shares) sh
         WHERE d.status <> 'DELETED'
      ) x;
    `);

    // 5. Tình trạng sức khỏe đường ống đồng bộ CDC (Debezium + Kafka Sync Health)
    const syncHealthResult = await this.pool.query(`
      SELECT 
        COUNT(*) AS total_cdc_events,
        COUNT(*) FILTER (WHERE process_status = 'DONE') AS successful_events,
        COUNT(*) FILTER (WHERE process_status IN ('FAILED', 'DLQ')) AS failed_events,
        COUNT(*) FILTER (WHERE process_status = 'SKIPPED') AS skipped_events,
        MAX(received_at) AS last_event_time
      FROM sync_event_log;
    `);

    return {
      overview: {
        totalActiveDocuments: parseInt(totalDocsResult.rows[0]?.total_documents || '0', 10),
        systemHealth: 'OPERATIONAL',
        generatedAt: new Date().toISOString(),
      },
      departments: deptStatsResult.rows,
      documentStatusBreakdown: statusStatsResult.rows,
      crossDepartmentSharing: shareStatsResult.rows[0] || {
        total_shares_created: 0,
        active_shares: 0,
        expired_or_revoked_shares: 0,
      },
      cdcPipelineHealth: syncHealthResult.rows[0] || {
        total_cdc_events: 0,
        successful_events: 0,
        failed_events: 0,
        last_event_time: null,
      },
    };
  }

  /**
   * Dòng sự kiện kiểm toán thời gian thực toàn doanh nghiệp (Centralized Audit Stream)
   */
  async getAuditStream(limit = 20) {
    const sql = `
      SELECT 
        l.event_id,
        dept.dept_code,
        dept.dept_name,
        l.source_doc_id,
        l.event_type,
        l.received_at,
        l.process_status,
        COALESCE(l.payload->>'title', 'Tài liệu #' || l.source_doc_id) AS document_title,
        COALESCE(l.payload->>'status', 'UNKNOWN') AS document_status,
        COALESCE(l.payload->>'ownerName', l.payload->>'owner_name', 'System') AS actor
      FROM sync_event_log l
      LEFT JOIN department dept ON l.department_id = dept.department_id
      ORDER BY l.received_at DESC
      LIMIT $1;
    `;
    const res = await this.pool.query(sql, [limit]);
    return {
      total: res.rows.length,
      events: res.rows,
    };
  }

  /**
   * Báo cáo phân tích chuyên sâu cho lãnh đạo (Analytics)
   */
  async getAnalytics() {
    const fileTypes = await this.pool.query(`
      SELECT mime_type, COUNT(*) AS count
      FROM search_document
      WHERE status != 'DELETED' AND mime_type IS NOT NULL
      GROUP BY mime_type
      ORDER BY count DESC;
    `);

    const topShared = await this.pool.query(`
      SELECT
        d.central_doc_id,
        d.title,
        dept.dept_code                       AS shared_by_dept,
        sh->>'sharedWith'                    AS shared_with_dept,
        sh->>'permission'                    AS permission,
        (sh->>'createdAt')::timestamptz      AS created_at,
        (sh->>'expiresAt')::timestamptz      AS expires_at
      FROM search_document d
      JOIN department dept ON dept.department_id = d.department_id
      CROSS JOIN LATERAL jsonb_array_elements(d.shares) sh
      WHERE d.status <> 'DELETED'
        AND NOT COALESCE((sh->>'revoked')::boolean, FALSE)
        AND (sh->>'expiresAt' IS NULL OR (sh->>'expiresAt')::timestamptz > NOW())
      ORDER BY created_at DESC
      LIMIT 10;
    `);

    return {
      fileTypeDistribution: fileTypes.rows,
      activeSharedDocuments: topShared.rows,
    };
  }

  /**
   * Kho tài liệu của một phòng THEO TRUNG TÂM (bảng chỉ mục search_document), cho Ban Giám đốc xem phòng bất kỳ.
   * Cố ý KHÔNG đọc máy chủ của phòng: đây là dữ liệu đã đồng bộ lên trung tâm. Trung tâm sập thì báo 503 rõ ràng (giao
   * diện giữ lần đọc gần nhất), khác với màn của nhân viên phòng (đọc thẳng máy chủ phòng nên vẫn thấy tài liệu mới);
   * trung tâm bật lại thì đồng bộ bù và màn này tự bắt kịp. Đây là điều A4 cho người xem thấy.
   */
  async getDepartmentDocuments(code: string, limit = 200) {
    const dept = String(code || '').toUpperCase();
    if (!/^[A-Z][A-Z0-9_]{0,19}$/.test(dept)) throw new BadRequestException('Mã phòng không hợp lệ');
    const n = Math.min(Math.max(Number(limit) || 200, 1), 500);
    try {
      const head = await this.pool.query(
        `SELECT d.dept_code, d.dept_name,
                COUNT(s.central_doc_id) FILTER (WHERE s.status <> 'DELETED')::int AS total,
                COUNT(s.central_doc_id) FILTER (WHERE s.status = 'PUBLISHED')::int AS published,
                COUNT(s.central_doc_id) FILTER (WHERE s.status = 'DRAFT')::int AS drafts,
                MAX(s.synced_at) AS last_synced_at
           FROM department d LEFT JOIN search_document s ON s.department_id = d.department_id
          WHERE d.dept_code = $1
          GROUP BY d.department_id`,
        [dept],
      );
      if (!head.rows.length) throw new NotFoundException(`Không có phòng ${dept}`);
      const rows = await this.pool.query(
        `SELECT s.central_doc_id, s.source_doc_id, s.title, s.access_level, s.status, s.owner_name, s.file_name,
                s.mime_type, s.version_no, s.created_at, s.synced_at
           FROM search_document s JOIN department d ON d.department_id = s.department_id
          WHERE d.dept_code = $1 AND s.status <> 'DELETED'
          ORDER BY s.created_at DESC NULLS LAST, s.central_doc_id DESC
          LIMIT $2`,
        [dept, n],
      );
      const h = head.rows[0];
      return {
        source: 'central',
        department: { code: h.dept_code, name: h.dept_name },
        summary: { total: h.total, published: h.published, drafts: h.drafts, lastSyncedAt: h.last_synced_at },
        documents: rows.rows,
        readAt: new Date().toISOString(),
      };
    } catch (err: any) {
      if (err instanceof NotFoundException || err instanceof BadRequestException) throw err;
      this.logger.warn(`Kho phòng ${dept} theo trung tâm: ${err?.message ?? err}`);
      throw new ServiceUnavailableException({
        statusCode: 503,
        errorCode: 'CENTRAL_UNAVAILABLE',
        message: 'CSDL trung tâm tạm ngừng: chưa đọc được dữ liệu đã đồng bộ của phòng. Nhân viên các phòng vẫn làm việc trên máy chủ của phòng; trung tâm chạy lại thì số liệu ở đây tự bắt kịp.',
      });
    }
  }
}
