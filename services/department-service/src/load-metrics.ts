import { monitorEventLoopDelay } from 'perf_hooks';
import type { NextFunction, Request, Response } from 'express';

/**
 * Số đo tải của MỘT bản node phòng ban, cho Prometheus (job dms-departments, tìm bản qua DNS dept-all) và bộ tự
 * co giãn backend (scripts/swarm/48-co-gian-phong.sh) đọc lại từ Prometheus.
 *   dms_dept_inflight_requests      số yêu cầu đang xử lý (tải lên tệp nặng giữ yêu cầu lâu, nên đây là tín hiệu chính)
 *   dms_dept_requests_total         tổng số yêu cầu đã nhận (đạo hàm = số yêu cầu mỗi giây)
 *   dms_dept_event_loop_lag_seconds độ trễ vòng lặp sự kiện p99 trong 10 giây gần nhất (CPU của bản đã bão hòa chưa)
 *   dms_dept_responses_5xx_total    số phản hồi lỗi máy chủ (vd CSDL mất bản chính): bộ co giãn không thêm bản khi lỗi ở phía sau
 *   dms_dept_background_inflight    yêu cầu nền của hệ thống đang xử lý (content-worker đọc tệp để lập chỉ mục):
 *                                   tách riêng, không tính là tải của người dùng nên bộ co giãn không thêm bản vì nó
 * Các số đo này được NỐI VÀO sau số đo sẵn có của MetricsModule (dms_http_*, bộ nhớ, CPU), không thay thế.
 * Chỉ trả cho lời gọi trực tiếp trong mạng nội bộ: yêu cầu đi qua gateway hoặc cổng HR (có X-Real-IP/X-Forwarded-For
 * do nginx đặt) nhận 404, nên người dùng không đọc được số đo qua /api/dept/<mã>/metrics.
 */
let inflight = 0;
let total = 0;
let errors5xx = 0;
let background = 0;
const lag = monitorEventLoopDelay({ resolution: 20 });
lag.enable();
let lagP99 = 0;
setInterval(() => {
  lagP99 = lag.percentile(99) / 1e9;
  lag.reset();
}, 10_000).unref();

// Việc nền: content-worker đọc tệp (purpose=index) và ghi nội dung đã trích (PUT /internal/documents/:id/content)
const isBackground = (req: Request) =>
  (req.path.startsWith('/internal/files/') && req.query.purpose === 'index') || /^\/internal\/documents\/\d+\/content$/.test(req.path);

export function loadMetricsMiddleware(dept: string, baseMetrics: () => Promise<string>) {
  const labels = `dept="${dept}"`;
  return async (req: Request, res: Response, next: NextFunction) => {
    if (req.path === '/metrics' && req.method === 'GET') {
      if (req.headers['x-real-ip'] || req.headers['x-forwarded-for']) {
        res.status(404).end();
        return;
      }
      let base = '';
      try {
        base = await baseMetrics();
      } catch {
        base = '';
      }
      res.type('text/plain; version=0.0.4; charset=utf-8').send(
        (base ? base.replace(/\n*$/, '\n') : '') +
        [
          '# TYPE dms_dept_inflight_requests gauge',
          `dms_dept_inflight_requests{${labels}} ${inflight}`,
          '# TYPE dms_dept_requests_total counter',
          `dms_dept_requests_total{${labels}} ${total}`,
          '# TYPE dms_dept_event_loop_lag_seconds gauge',
          `dms_dept_event_loop_lag_seconds{${labels}} ${lagP99.toFixed(4)}`,
          '# TYPE dms_dept_responses_5xx_total counter',
          `dms_dept_responses_5xx_total{${labels}} ${errors5xx}`,
          '# TYPE dms_dept_background_inflight gauge',
          `dms_dept_background_inflight{${labels}} ${background}`,
          '# TYPE dms_dept_uploads_in_progress gauge',
          `dms_dept_uploads_in_progress{${labels}} ${uploading}`,
          '# TYPE dms_dept_uploads_rejected_total counter',
          `dms_dept_uploads_rejected_total{${labels}} ${uploadRejected}`,
          '',
        ].join('\n'),
      );
      return;
    }
    if (req.path === '/health') return next(); // nhịp kiểm tra sức khỏe không tính là tải của người dùng
    const bg = isBackground(req);
    if (bg) background++;
    else {
      inflight++;
      total++;
    }
    let done = false;
    const end = () => {
      if (!done) {
        done = true;
        if (bg) background--;
        else {
          inflight--;
          // 503 do giới hạn tải lên là chủ động giảm tải, không phải lỗi ở phía sau: không tính
          if (res.statusCode >= 500 && !res.locals.uploadBusy) errors5xx++;
        }
      }
    };
    res.on('finish', end);
    res.on('close', end);
    next();
  };
}

/**
 * Giới hạn số lượt TẢI LÊN đang xử lý trên một bản node (mặc định 2, đổi bằng UPLOAD_MAX_CONCURRENT; trong LAN có thể tăng).
 * Tải lên đi qua kho tệp và CSDL đồng bộ trên mạng giữa các máy; quá nhiều lượt cùng lúc làm đầy đường mạng, rồi giao
 * dịch CSDL, etcd và các phòng khác cùng chậm theo (đo ngày 2026-11-30). Lượt vượt mức nhận ngay 503 + Retry-After:
 * người dùng tải lại với CÙNG khóa Idempotency-Key nên không tạo bản trùng. Thêm bản node (bộ tự co giãn) thì tăng sức chứa.
 */
let uploading = 0;
export let uploadRejected = 0;
const UPLOAD_MAX = Number(process.env.UPLOAD_MAX_CONCURRENT || 2);
const isUpload = (req: Request) => req.method === 'POST' && /^\/documents(\/\d+\/versions)?\/?$/.test(req.path);

export function uploadLimiter() {
  return (req: Request, res: Response, next: NextFunction) => {
    if (!isUpload(req)) return next();
    if (uploading >= UPLOAD_MAX) {
      uploadRejected++;
      res.locals.uploadBusy = true;
      res.setHeader('Retry-After', '2');
      res.status(503).json({
        statusCode: 503,
        errorCode: 'UPLOAD_BUSY',
        message: 'Máy chủ phòng ban đang nhận nhiều tệp cùng lúc. Hệ thống sẽ tự tải lại sau 2 giây, tệp không bị tạo trùng.',
      });
      return;
    }
    uploading++;
    let done = false;
    const end = () => {
      if (!done) {
        done = true;
        uploading--;
      }
    };
    res.on('finish', end);
    res.on('close', end);
    next();
  };
}
