# 17. Kịch bản demo cụm 3 máy (đầy đủ tính năng và sự cố)

**Trạng thái:** kịch bản và script đã viết. Các ca sự cố **chưa chạy trọn trên đủ 3 máy**, nên chưa có số đo RTO/RPO trên cụm; nhóm ghi số đo vào mục 9 sau buổi chạy. Phần tính năng nghiệp vụ (phần A) dùng cùng image và mã nguồn với bản một máy, nơi các bước này đã được kiểm (e2e 100/100, bảng điểm 21/21 ở `docs/14`).

**Thông điệp chính khi trình bày:** hệ thống quản lý tài liệu cho nhiều phòng ban, chạy phân tán trên 3 máy ở 3 nơi. **Mất trọn một máy bất kỳ, hệ thống vẫn ghi được, không mất dữ liệu đã xác nhận, tự hồi phục khi máy quay lại.** Mỗi khẳng định đều có một ca chứng minh bằng số đo, không dựa vào lời nói.

---

## Bài toán gốc và cảnh chứng minh (theo nghiệp vụ)

| Bài toán gốc | Cảnh | Ai làm gì (đúng quyền vai trò) | Lệnh tự động | Kết quả đo (2026-11-30) |
|---|---|---|---|---|
| **P1.** Nhiều người cùng tải tệp nặng làm hệ thống đơ, lag | Cao điểm cuối tháng | 30 nhân viên Kế toán (mỗi người một máy) cùng tải chứng từ **nội bộ phòng**; cùng lúc nhân viên HR làm việc | `55-kich-ban-nghiep-vu.sh tai-nang` | **Chưa đạt (2/5, đo 2026-11-30 trên đủ 3 máy):** 16/30 tệp xong, 14 tệp kết thúc bằng 500, 408 hoặc 400 sau nhiều lần tải lại; HR 0 lỗi nhưng p95 168 → 3.893 ms; **không tạo trùng** (mỗi người đúng 1 chứng từ). Các lượt "đạt" trước đó không còn giá trị: công cụ thử khi ấy gọi qua địa chỉ ảo nên vô tình kìm tốc độ tải. 30 người cùng đẩy 60 MB làm đầy đường Internet giữa các nhà (khoảng 2 MB/s): giao dịch CSDL, etcd, Redis cùng chậm theo. Đã sửa các lỗi lộ ra (xem dưới); nguyên nhân cụ thể của lỗi 500 còn lại **chưa xác định** |
| **P2.** Lỗi một chỗ kéo sập toàn hệ thống | Máy chủ phòng Kinh doanh sập | HR tạo hồ sơ; Kế toán xin quyền hồ sơ HR, trưởng phòng HR duyệt CHỈ XEM; tìm kiếm; Ban Giám đốc thấy cảnh báo | `55-kich-ban-nghiep-vu.sh phong-sap` | **9/9 đạt**: phòng khác không lỗi; tài liệu Toàn doanh nghiệp của SALES vẫn tìm thấy (nhãn dự phòng), tài liệu nội bộ SALES không lộ; tải tệp SALES báo 503 sau 67 ms; SALES tự phục vụ lại sau 5 s |
| **P2.** Điểm lỗi đơn lẻ | Mất trọn một máy | Tắt máy giữ bản chính; người dùng vẫn làm việc | `50-demo-su-co.sh may` (làm tay) | Bố trí theo phòng: tắt máy 3 chỉ SALES đổi bản chính. Bố trí `m3` (đo trước): bản chính 4 CSDL chuyển sau 18 s; failback trả về sau 100 s |
| **P3.** Khó mở rộng | Mở phòng Marketing | Ban Giám đốc quyết định; chạy script thêm phòng | `31-deploy-department.sh MKT "Phòng Marketing"` | Xem cảnh B3 bên dưới |
| **P4.** Tìm kiếm hợp nhất | Tìm hồ sơ liên phòng | Nhân viên tìm: thấy tài liệu phòng mình, tài liệu Toàn doanh nghiệp, tài liệu được chia sẻ; **không** thấy tài liệu nội bộ phòng khác (phải xin quyền) | `46-du-lieu-mau.sh` (phần kiểm) | Đạt |
| **P5.** Đồng bộ phòng ban và trung tâm | Trung tâm sập rồi đồng bộ bù | Ban Giám đốc ban hành thông báo Toàn doanh nghiệp; trung tâm sập: HR vẫn tạo hồ sơ, xin quyền liên phòng báo tạm ngừng | `55-kich-ban-nghiep-vu.sh trung-tam-sap` | **5/5 đạt** (đo lại 2026-11-30 bằng cách kiểm đúng danh sách kết quả): thông báo tới phòng khác sau 291–311 ms; trung tâm sập thì HR tạo 3/3 hồ sơ, xin quyền liên phòng trả **503 kèm thời gian thử lại** sau 63–123 ms; bật lại thì 3/3 hồ sơ đồng bộ bù sau 0,5–13 s, không mất sự kiện. Số 0,2–0,5 s báo trước đây đo bằng cách kiểm sai (luôn "thấy"), không dùng |
| **B1.** Đọc dữ liệu số lượng lớn | Ban Giám đốc ban hành quy chế, cả công ty cùng xem | 45 nhân viên của 3 phòng (mỗi người một container, địa chỉ riêng) cùng tìm kiếm, xem danh sách, mở tài liệu **phòng mình** trong 60 s; cùng lúc kiểm nhân viên Kế toán không thấy và không tải được hợp đồng nội bộ HR | `55-kich-ban-nghiep-vu.sh doc-dong-thoi` | **7/7 đạt** (đủ 3 máy, 2 lượt): 3.048–3.921 thao tác đọc trong 60 s, 0 lỗi; p95 tìm 509–598 ms, danh sách 898–910 ms, mở tệp 1.523–1.605 ms; nhân viên Kế toán không thấy, không tải được hợp đồng nội bộ HR trong lúc tải cao |
| **B2.** Khó mở rộng (theo chiều ngang) | Cao điểm đối soát phòng Kế toán | 36 nhân viên Kế toán cùng mở sổ chi tiết nội bộ phòng và xem danh sách; bộ tự co giãn (`48-co-gian-phong.sh`) thêm bản khi đông, bớt khi thưa | `55-kich-ban-nghiep-vu.sh co-gian` | **7/7 đạt** (đủ 3 máy): 36 nhân viên Kế toán, 9.436 thao tác trong 150 s, 0 lỗi; bộ co giãn 4 → 5 → 6 bản khi đông, hết tải thì 6 → 5 → 4 → 3 trong 190 s; không lúc nào dưới 1 bản mỗi máy; HR 0 lỗi, p95 420 ms. Dùng chứng từ nhỏ: cảnh này đo khả năng co giãn, không đo băng thông Internet |
| **B3.** Thêm phòng không gián đoạn | Mở phòng Marketing | Chạy script thêm phòng trong lúc nhân viên HR làm việc; kiểm Registry, đăng nhập 3 vai trò ở phòng mới, quy tắc phạm vi, tìm kiếm hợp nhất, không lộ tài liệu nội bộ | `55-kich-ban-nghiep-vu.sh mo-phong` | **8/8 đạt** (đủ 3 máy): phòng MKT sẵn sàng sau 32 s; HR 0 lỗi trên 48 thao tác lúc triển khai; không CSDL phòng cũ nào khởi động lại; đăng nhập 3 vai trò; nhân viên MKT đặt Toàn doanh nghiệp bị 403; tài liệu Toàn doanh nghiệp của MKT tìm thấy sau 231–374 ms; tài liệu nội bộ MKT không lộ. Phòng MKT giữ lại trên cụm |
| **B4.** Thu hồi quyền phải có hiệu lực ngay (DLP) | Kế toán xin hợp đồng HR để tính lương, rồi quyết toán | Nhân viên Kế toán xin quyền; trưởng phòng HR cấp CHỈ XEM, sau đó nâng XEM VÀ TẢI, rồi thu hồi; nhân viên HR thử thu hồi | `55-kich-ban-nghiep-vu.sh thu-hoi` | **9/9 đạt** (3 lượt): CHỈ XEM thì tải bị chặn (403); nhân viên không thu hồi được (403); tải được thì tệp khớp SHA-256; sau thu hồi, lần tải đầu tiên đã bị chặn (342–1.341 ms từ lúc bấm), tìm kiếm thôi hiện sau 0,56–1,6 s |

**Cách đo nhiều người dùng (B1, B2, P1):** mỗi "người" là một container riêng, gọi thẳng các bản gateway (`tasks.gateway`). Nếu gọi qua địa chỉ ảo `gateway:80`, Swarm đổi địa chỉ nguồn của mọi container trên một máy thành một địa chỉ chung, nên nginx áp giới hạn tốc độ của một người cho cả nhóm (đo được: khoảng 90% lượt tìm bị 429). Lượt P1 ở trên đo trước khi sửa điểm này. Kết quả của từng người được gửi về một hộp thu trong mạng cụm, vì `docker service logs` kéo nhật ký từ máy khác rất chậm và không tự kết thúc.

Quy tắc nghiệp vụ được kiểm trước khi chạy cảnh (`46-du-lieu-mau.sh`): trưởng phòng đặt phạm vi Toàn doanh nghiệp và nhân viên đặt phạm vi Mật đều bị từ chối (403); chỉ Ban Giám đốc tạo tài liệu Toàn doanh nghiệp.

## 0. Phân vai (3 người)

| Người | Ngồi ở | Việc |
|---|---|---|
| **Người điều khiển** | Máy 1 | Chạy lệnh, chia sẻ màn hình (giao diện, tab "Theo dõi chuyển đổi", Grafana, cửa sổ lệnh) |
| **Người trình bày** | Bất kỳ | Thuyết minh theo cột "Nói gì" ở mỗi bước, thao tác trên giao diện |
| **Người giữ máy 2, máy 3** | Máy 2, máy 3 | Tắt máy hoặc ngắt mạng khi được gọi ở phần C; bật lại khi được gọi |

Tài khoản demo (mật khẩu trong `.env`: `DEMO_STAFF_PASSWORD`, `DEMO_MANAGER_PASSWORD`, `DEMO_ADMIN_PASSWORD`):
- Nhân viên: `hr_staff`, `acc_staff`, `sales_staff`.
- Trưởng phòng: `hr_manager`, `acc_manager`.
- Ban Giám đốc: `admin`.

---

## 1. Chuẩn bị

### Cách nhanh (khuyên dùng)

Trên máy 1, trong thư mục `dms`:
1. `bash scripts/swarm/45-san-sang-demo.sh`: kiểm tra 3 máy, mạng, etcd, CSDL, kho tệp, cổng vào và đăng nhập; tự sửa service kẹt và cổng `127.0.0.1:8080`. Dòng cuối phải là **SẴN SÀNG DEMO**.
2. Lần đầu: `bash scripts/swarm/46-du-lieu-mau.sh` để tạo tài liệu mẫu ở 3 phòng (công khai và nội bộ, có tệp PDF để tìm trong nội dung). Chạy lại không tạo trùng.

**Bố trí bản chính (chốt ngày 2026-11-30): theo phòng.** Trung tâm và HR ghi ở máy 1, Kế toán ở máy 2, Kinh doanh ở máy 3. Mỗi CSDL vẫn có 3 bản (1 chính, 2 bản sao ở 2 máy còn lại); chỉ đổi máy nhận ghi. Tắt một máy thì chỉ các phòng ghi ở máy đó đổi bản chính, các phòng khác không gián đoạn. Đổi bố trí: `bash scripts/swarm/47-dua-chinh-ve-may.sh phong|m1|m2|m3` (đặt luôn cho failback). Muốn demo "tắt máy 3 thì cả 4 CSDL chuyển": chạy `47-dua-chinh-ve-may.sh m3` trước, xong demo chạy lại `phong`.

**Demo lặp lại không cần lệnh:** thành phần `failback` của cụm giữ bản chính mỗi CSDL ở máy ưu tiên của nó. Tắt một máy thì máy khác tự lên thay; bật lại, khi các bản sao ở đó đã chép bù và ổn định 60 giây, failback tự chuyển bản chính về máy ưu tiên (switchover có kiểm soát, không mất dữ liệu, mỗi CSDL gián đoạn vài giây). Nó cũng tự dựng lại bản sao đứng quá 2 phút sau khi đổi máy chính. Đo ngày 2026-11-30 (bố trí `m3`): tắt 4 node CSDL máy 3, cả 4 có bản chính mới sau 18 giây; bật lại, cả 4 về máy 3 sau 100 giây. Muốn giữ nguyên chỗ sau sự cố (dùng thật): `FAILBACK=off`.

**Tắt máy 1 (hoặc bất kỳ máy nào):** cả 3 máy là máy điều khiển cụm Swarm (manager), nên tắt một máy thì 2 máy còn lại vẫn đủ đa số để tự xếp lại container; failback cũng tự chuyển sang máy khác. Mọi máy đều có cổng giao diện `http://127.0.0.1:8080`: khi demo tắt máy 1, chiếu màn hình và thao tác từ trình duyệt của máy 3. Ở ba nơi khác nhau không có địa chỉ ảo chung, nên người dùng đang ở máy bị tắt phải mở giao diện ở máy khác (cửa vào chưa trong suốt; trong LAN có địa chỉ ảo thì trong suốt). Với bố trí theo phòng, tắt máy 1 thì trung tâm và HR đổi bản chính sang máy khác; muốn cả 4 CSDL cùng chuyển thì chạy `45-san-sang-demo.sh m1` trước.

Bảng dưới là các bước chi tiết, dùng khi một mục ở trên không đạt.

### Trước một ngày

| # | Việc | Lệnh (máy 1, trong thư mục `dms`) | Đạt khi |
|---|---|---|---|
| 1 | Ba máy và trạm chuyển tiếp đều bật | `tailscale status` | Thấy 3 máy và trạm, không dòng nào "offline" |
| 2 | Mạng giữa các máy đủ nhanh | `tailscale ping <tên máy 2>`, `tailscale ping <tên máy 3>` | Không còn `via DERP`, dưới 150 ms (dựng trạm: `docs/16b`) |
| 3 | Mọi service đủ bản | `docker service ls` | Cột REPLICAS đều đủ (vd `1/1`, `3/3`). Thiếu thì xem mục 8 |
| 4 | Kho tệp đã khởi tạo, mỗi phòng có bucket | `bash scripts/swarm/31-deploy-department.sh HR` (rồi ACC, SALES) | Bước 1 in tên bucket, không còn "CHƯA" |
| 5 | Máy chính CSDL đúng chỗ | `bash scripts/swarm/40-rebalance.sh` | Trung tâm và HR ở máy 1; ACC ở máy 2; SALES ở máy 3 |
| 6 | Có dữ liệu mẫu để tìm kiếm | Đăng nhập từng phòng, tải 3–5 tài liệu (có 1 PDF chứa "dieu khoan thanh toan": `infrastructure/scripts/fixtures/sample.pdf`) | Tìm `hop dong` ra kết quả nhiều phòng |
| 7 | Sao lưu đã khôi phục thử | `bash scripts/swarm/60-backup.sh` rồi `bash scripts/swarm/61-restore-test.sh` | `Tổng: ... 0 không đạt` |
| 8 | Chạy thử toàn bộ ca tự động một lần | `bash scripts/swarm/50-demo-su-co.sh tat-ca` | Ghi kết quả vào mục 9; ca nào KHÔNG ĐẠT thì sửa trước buổi demo |

### Trước 30 phút

1. Ba máy cắm sạc. Chế độ ngủ để **Never**, gập nắp để **Do nothing**. Không chạy việc nặng khác: không build image, không mở trò chơi.
2. Trạm chuyển tiếp đang chạy (bước 1–2 ở trên).
3. Máy 1 mở sẵn:
   - **Tab 1:** giao diện `http://<địa chỉ Tailscale máy 1>:8000`, đăng nhập `admin`, mở mục **Theo dõi chuyển đổi**.
   - **Tab 2 và 3:** cửa sổ ẩn danh, đăng nhập `hr_manager` và `acc_staff`.
   - **Tab 4:** Grafana, sau khi chạy `bash scripts/swarm/open-monitoring.sh` (đăng nhập `admin`, mật khẩu `GRAFANA_ADMIN_PASSWORD`), bảng **DMS - Chuyển đổi và phục hồi**.
   - **Tab 5:** Jaeger, cổng 16686 (cùng script trên).
   - **Một cửa sổ lệnh** ở thư mục `dms` trên máy 1.
4. Chạy `bash scripts/swarm/40-rebalance.sh --dry-run`: mọi dòng "đã đúng".

---

## 2. Phần A: tính năng nghiệp vụ (khoảng 12 phút)

Mục đích: cho thấy mọi điểm mạnh của bản một máy vẫn còn nguyên khi chạy phân tán.

### A1. Phân quyền 3 cấp và cô lập dữ liệu phòng ban (2 phút)

| Bước | Làm | Thấy | Nói gì |
|---|---|---|---|
| 1 | Tab `hr_manager`: tạo một tài liệu, phạm vi **BẢO MẬT PHÒNG BAN** | Tài liệu có nhãn bảo mật | Mỗi phòng có CSDL và kho tệp riêng; dữ liệu nằm ở cụm CSDL của phòng đó |
| 2 | Tab `acc_staff`: tìm tài liệu đó | Không thấy | Phòng khác không đọc được tài liệu bảo mật |
| 3 | Đăng nhập `hr_staff` | Không có nút **Chia sẻ**, không có tab **Duyệt** | 3 cấp: nhân viên, trưởng phòng, Ban Giám đốc; quyền lấy từ JWT đã ký, không từ tham số client |
| 4 | Cửa sổ lệnh: gọi API phòng ACC bằng token của HR (lấy token ở công cụ nhà phát triển của trình duyệt) | HTTP **403** | Node phòng ban chặn mọi lời gọi chéo phòng (DepartmentGuard) |

### A2. Tải tệp: phân loại, chống ghi trùng, toàn vẹn (2 phút)

| Bước | Làm | Thấy | Nói gì |
|---|---|---|---|
| 1 | `hr_manager` tải lên `sample.pdf`, chọn danh mục và phạm vi | Tài liệu có mã `#DOC-...`, mã băm SHA-256 trong ngăn chi tiết (trượt từ phải) | Tệp nằm trong kho tệp phân tán 3 máy; SHA-256 lưu lúc tải lên để kiểm toàn vẹn |
| 2 | Bấm tải lên lần nữa thật nhanh (hoặc mạng chập chờn) | Không sinh bản trùng | Mỗi lần tải lên gửi Idempotency-Key; máy chủ nhận ra lần gửi lại |
| 3 | `admin` tải lên với phạm vi **TOÀN DOANH NGHIỆP** | Được | Chỉ Ban Giám đốc tải được phạm vi toàn doanh nghiệp hoặc mật |

### A3. Xin quyền, duyệt, thu hồi, thông báo thời gian thực (3 phút)

| Bước | Làm | Thấy | Nói gì |
|---|---|---|---|
| 1 | Tab `acc_staff`: mở một tài liệu của HR (phạm vi cho phép xem tiêu đề), bấm **Xin quyền** | | Yêu cầu xin quyền đi tới trưởng phòng sở hữu tài liệu |
| 2 | Tab `hr_manager` | Chuông có huy hiệu đỏ ngay lập tức | Thông báo đi qua Redis tới đúng người, dù hai người nối vào hai bản dịch vụ khác nhau trên hai máy |
| 3 | `hr_manager` duyệt **CHỈ XEM** | `acc_staff` mở được, nút tải bị khóa, nhãn **CHỈ XEM - DLP** | Phân biệt quyền xem và quyền tải (DLP) |
| 4 | `hr_manager` đổi sang **ĐƯỢC TẢI VỀ** | `acc_staff` tải được; SHA-256 tệp tải về khớp bản gốc | |
| 5 | `hr_manager` **thu hồi** | `acc_staff` mất quyền ngay | Thu hồi có hiệu lực ngay trên mọi máy |

### A4. Tìm kiếm hợp nhất và tìm trong nội dung tệp (2 phút)

| Bước | Làm | Thấy | Nói gì |
|---|---|---|---|
| 1 | `hr_manager`, tab **Tra cứu**, gõ `hop dong` (không dấu) | Kết quả của nhiều phòng, mỗi phòng một màu | Tìm kiếm hỏi song song mọi node phòng ban (scatter-gather), có bộ nhớ đệm Redis |
| 2 | Gõ `dieu khoan thanh toan` | `sample.pdf` hiện với nhãn **KHỚP TRONG NỘI DUNG TỆP** | Bộ xử lý nội dung (3 bản, mỗi máy một bản) đọc tệp qua hàng đợi Kafka |
| 3 | Tab Jaeger: service `search-gateway`, mở trace mới nhất | Các thanh truy vấn từng phòng chạy song song | Nhìn thấy truy vấn phân tán bằng distributed tracing |

### A5. Nhật ký kiểm toán và thu thập thay đổi (1 phút)

| Bước | Làm | Thấy | Nói gì |
|---|---|---|---|
| 1 | `admin` mở trang kiểm toán, luồng thay đổi | Các thao tác vừa làm ở A1–A3 | Debezium đọc thay đổi từ CSDL từng phòng (CDC), không cần ứng dụng gửi thêm |
| 2 | Trưởng phòng gọi kiểm tra chuỗi kiểm toán (`/api/dept/hr/audit/verify`) | `"intact": true` | Bảng kiểm toán chỉ ghi, có chuỗi băm. Sửa một dòng thì kiểm tra báo hỏng (đã kiểm ở bộ kiểm thử bản một máy) |

### A6. Thêm phòng ban mới khi hệ thống đang chạy (2 phút)

| Bước | Làm | Thấy | Nói gì |
|---|---|---|---|
| 1 | `bash scripts/swarm/31-deploy-department.sh MKT "Phòng Marketing"` | Script tạo bucket, CSDL 3 node trên 3 máy, node phòng ban, connector CDC | Mở rộng ngang: phòng mới là một stack riêng |
| 2 | `docker service ls` | Các service của HR, ACC, SALES **không khởi động lại** (cột thời gian không đổi) | Không sửa, không dừng phòng cũ |
| 3 | Tải lại màn đăng nhập | Có **Phòng Marketing** | Danh sách phòng đọc từ Registry |

Gỡ sau demo (giữ dữ liệu trên ổ đĩa): `docker stack rm dms-mkt`.

---

## 3. Phần B: sự cố tự động, có số đo (khoảng 12 phút)

Mỗi ca: `bash scripts/swarm/50-demo-su-co.sh <ca>`. Script tự kiểm mạng và số máy, gây sự cố, đo, in **ĐẠT / KHÔNG ĐẠT** kèm số đo, rồi luôn bật lại thành phần đã tắt (kể cả khi bấm Ctrl+C). Trong lúc chạy, chỉ vào tab **Theo dõi chuyển đổi**.

| Ca | Nói trước khi chạy | Nhìn vào | Tiêu chí đạt | Nói sau khi chạy (đánh đổi) |
|---|---|---|---|---|
| `csdl-trung-tam` | "Tắt đột ngột máy chính CSDL trung tâm trong lúc có người đang ghi liên tục" | Vai CHÍNH chuyển sang máy khác; máy cũ quay lại làm bản sao | RTO ≤ 30 s; **mất 0 dòng đã xác nhận**; không có hai máy chính | Commit chờ 1 trong 2 bản sao xác nhận (quorum): mỗi lần ghi chậm thêm một lượt mạng, đổi lại không mất dữ liệu |
| `csdl-phong hr` | "Như trên nhưng với CSDL riêng của phòng HR" | Chỉ HR đổi máy chính | Như trên; phòng khác không bị ảnh hưởng | Mỗi phòng một cụm riêng: sự cố khoanh trong một phòng |
| `etcd` | "Mất 1 trong 3 nút đồng thuận" | etcd 2/3 | Máy chính CSDL không đổi, 0 lần ghi lỗi | Cần đa số (2/3): mất 2 nút thì CSDL giữ máy chính hiện tại (failsafe) nhưng không chuyển được nữa |
| `redis` | "Tắt bản chính Redis (thu hồi token, bộ nhớ đệm, thông báo)" | Bản chính Redis đổi | Có bản chính mới; hệ thống vẫn trả lời; bản cũ quay lại làm bản sao | Sentinel cần 2/3 đồng ý; chuyển mất khoảng 5–15 giây |
| `kafka` | "Mất 1 trong 3 broker" | Kafka 2/3 | Gửi 50 tin với `acks=all`, đọc lại đủ 50; CDC không FAILED | `min.insync.replicas=2`: mất 2 broker thì Kafka **cố ý từ chối ghi**, không nhận dữ liệu rồi làm mất |
| `debezium` | "Tắt worker đang chạy connector CDC" | Connector chuyển worker | RUNNING trên worker khác | Offset lưu ở Kafka nên không mất, không trùng sự kiện |
| `tim-kiem` | "Tắt một bản dịch vụ tìm kiếm; người trình bày vừa tìm vừa nói" | Số bản giảm rồi hồi phục | 0 lỗi, hoặc lỗi chỉ trong vài giây | Gateway thử bản khác ngay khi một bản không trả lời |
| `node-phong` | "Tắt một bản node của phòng HR" | Như trên | Như trên | Mỗi phòng có node ở cả 3 máy |
| `kho-tep` | "Tắt kho tệp trên một máy (2/6 ổ)" | Kho tệp 4/6 ổ | Đọc tệp cũ đúng SHA-256; ghi được tệp mới | Erasure code: chịu mất 1 máy; mất 2 máy thì chỉ đọc |

Chạy liền mọi ca: `50-demo-su-co.sh tat-ca` (khoảng 20 phút; nên chạy trước một ngày, ghi kết quả vào mục 9 để chiếu khi thiếu thời gian).

Khi một máy đang tắt, vẫn chạy được các ca chịu được thiếu máy: `MAY_TOI_THIEU=2 bash scripts/swarm/50-demo-su-co.sh <ca>` (csdl, redis, debezium, tim-kiem, node-phong). Các ca etcd, kafka, kho-tep luôn cần đủ 3 máy và script nói rõ lý do.

---

## 4. Phần C: sự cố thật trên máy (khoảng 8 phút, cao trào)

### C1. Tắt hẳn một máy (máy 2)

Với bố trí theo phòng, máy 2 giữ máy chính của phòng Kế toán (ACC); HR và trung tâm ở máy 1 không bị gián đoạn ghi. Đây là ca chứng minh "một máy phòng ban mất hẳn, phòng đó tự chuyển sang bản sao, các phòng khác không ảnh hưởng".

1. Người điều khiển chạy `bash scripts/swarm/50-demo-su-co.sh may`. Script in trạng thái cụm mỗi 5 giây.
2. **Người giữ máy 2 tắt nguồn máy** (hoặc rút mạng).
3. Trong khoảng 20–40 giây, trên tab **Theo dõi chuyển đổi**:
   - Máy 2 chuyển sang "mất liên lạc".
   - Máy chính ACC chuyển sang máy 1 hoặc máy 3; HR, SALES, trung tâm giữ nguyên.
   - etcd, Kafka, Redis còn 2/3; kho tệp còn 4/6 ổ.
4. **Người trình bày thao tác ngay trong lúc máy 2 tắt:** đăng nhập `acc_manager` (phòng vừa mất máy chính) rồi `hr_manager`, tạo tài liệu, tải một tệp lên, tìm kiếm, mở tài liệu cũ. Tất cả đều được.
5. Nói: "Một máy mất hẳn, gồm cả máy chính của phòng Kế toán, mà người dùng vẫn làm việc. Dữ liệu đã ghi trước đó không mất, vì mỗi lần ghi đã có bản sao ở máy khác xác nhận."
6. Bật lại máy 2, mở Ubuntu. Khoảng 1–2 phút sau, các thành phần trên máy 2 tự vào lại làm bản sao và chép bù.
7. Không cần lệnh: khi các bản sao ở máy 2 ổn định 60 giây, failback tự đưa máy chính ACC về máy 2 (switchover có kiểm soát, không mất dữ liệu). Ctrl+C để dừng theo dõi.

### C2. Đứt mạng một máy (chống chia đôi dữ liệu)

1. **Người giữ máy 3** chạy `sudo tailscale down` (máy vẫn chạy nhưng mất liên lạc với hai máy kia).
2. Thấy:
   - Máy 3 "mất liên lạc".
   - Máy chính SALES (đang ở máy 3) chuyển sang máy khác.
   - Phía máy 3, CSDL cũ của SALES **tự hạ vai, không nhận ghi** vì không còn liên lạc được với đa số etcd.
3. Nói: "Đây là bài toán split-brain. Bên thiểu số tự dừng ghi, nên không bao giờ có hai nơi cùng ghi rồi lệch dữ liệu."
4. Sau khoảng 60 giây, chạy `sudo tailscale up`. Máy 3 vào lại, bản cũ được tua lại theo máy chính mới (pg_rewind) và làm bản sao. Không có dòng nào bị ghi đè bằng dữ liệu cũ.

### C3. Cổng vào khi mất máy

- **Cùng mạng LAN** (có địa chỉ ảo `LAN_VIP`, `docs/16` mục 6): tắt máy đang giữ địa chỉ ảo → vài giây sau máy khác nhận địa chỉ, người dùng không đổi địa chỉ.
- **Ở ba nơi khác nhau** (qua Tailscale): không có địa chỉ ảo chung. Mỗi máy có cổng 8000 riêng. Khi một máy tắt, người dùng vào bằng địa chỉ của máy khác. Nói thẳng điều này với hội đồng: chuyển đổi cổng vào tự động cần chung mạng LAN hoặc một bộ cân bằng tải bên ngoài.

---

## 5. Phần D: dữ liệu an toàn (2 phút)

1. `bash scripts/swarm/60-backup.sh`: sao lưu mã hóa (AES-256) mọi CSDL và kho tệp, đọc từ máy chính hiện tại của từng cụm, nên chạy được cả khi một máy đã chết.
2. `bash scripts/swarm/61-restore-test.sh`: khôi phục vào CSDL tạm tách biệt, so số dòng từng bảng.
3. Nói: "Bản sao lưu chưa khôi phục thử thì coi như chưa có."

---

## 6. Trình tự gợi ý (khoảng 35 phút)

| Phút | Phần |
|---|---|
| 0–3 | Giới thiệu kiến trúc: 3 máy ở 3 nơi, trạm chuyển tiếp, mỗi thành phần 3 bản; tab **Theo dõi chuyển đổi** |
| 3–15 | Phần A (A1 → A6) |
| 15–27 | Phần B: `csdl-trung-tam`, `redis`, `kafka`, `tim-kiem` trực tiếp; các ca còn lại chiếu kết quả đã chạy trước (mục 9) |
| 27–33 | Phần C1 (tắt máy 2), nếu còn giờ thì C2 |
| 33–35 | Phần D, giới hạn đã biết (mục 10) |

---

## 7. Bảng tổng hợp: bài toán → cơ chế → bằng chứng

| Bài toán | Cơ chế | Bằng chứng trong buổi demo |
|---|---|---|
| Máy chính CSDL chết | Patroni 3 node, etcd 3 nút, commit theo quorum | B `csdl-*`, C1 |
| Bản sao CSDL chết hoặc trễ | Quorum chờ 1 trong 2 bản sao; bản trễ không được chọn làm máy chính (`maximum_lag_on_failover`) | C1 (bản sao ở máy tắt), `40-rebalance.sh` chỉ chọn bản đang streaming |
| Split-brain | Khóa có thời hạn trong etcd, bên thiểu số tự hạ vai, `failsafe_mode` | C2 |
| Bộ đồng thuận mất nút | etcd 3 nút, cần đa số | B `etcd` |
| Kafka mất broker | RF 3, `min.insync.replicas=2`, `acks=all`, rack theo máy | B `kafka` |
| CDC chết | 3 worker Debezium, offset ở Kafka, watchdog | B `debezium` |
| Redis chết | 3 Redis + 3 Sentinel, client tự theo Sentinel | B `redis` |
| Một bản dịch vụ chết | 3 bản mỗi dịch vụ, gateway thử bản khác | B `tim-kiem`, `node-phong` |
| Kho tệp mất máy, tệp hỏng | Erasure code 3 máy × 2 ổ, kiểm SHA-256 | B `kho-tep`, A2 |
| Cổng vào chết | Gateway trên mọi máy; địa chỉ ảo LAN | C3 |
| Mất trọn một máy | Tổng hợp các cơ chế trên | C1 |
| Ghi trùng khi thử lại | Idempotency-Key | A2 |
| Hai người cùng duyệt một yêu cầu | Compare-and-set ở CSDL | Bộ kiểm thử bản một máy (`approval-race-test.sh`) |
| Lộ quyền chéo phòng | JWT, DepartmentGuard | A1 |
| Thu hồi quyền | Thu hồi qua Redis, có hiệu lực ngay | A3, B `redis` |
| Mất dữ liệu, xóa nhầm | Sao lưu mã hóa ra ngoài máy, khôi phục thử | D |
| Mở rộng | Thêm phòng là thêm stack, không sửa phòng cũ | A6 |
| Quan sát được | Tab theo dõi chuyển đổi, Grafana, Jaeger, cảnh báo Prometheus | Suốt buổi |

---

## 8. Xử lý nhanh khi trục trặc trong buổi demo

| Hiện tượng | Làm ngay |
|---|---|
| Service đứng ở `0/1` dù máy đã vào lại cụm | `docker service update --force <tên service>` (Swarm đôi khi không tự xếp lại) |
| Trên một máy, dịch vụ không nối được CSDL hay etcd dù chúng đang chạy (lỗi địa chỉ ảo sau khi máy khởi động lại) | Trên máy đó: `sudo systemctl restart docker`, đợi 1–2 phút |
| Cụm ở máy 1 cứ chạy rồi sập | Tác vụ giữ Ubuntu đã dừng: mở Task Scheduler, chạy tác vụ "DMS - giu Ubuntu chay" |
| `tailscale ping` báo `via DERP` | Kiểm trạm chuyển tiếp còn chạy (`docs/16b` mục 4); máy bị đi vòng cần UDP ra Internet (tắt VPN) |
| Kho tệp báo 503 | Cần ít nhất 2 trên 3 máy MinIO nối được với nhau; xem log MinIO có `i/o timeout` tới máy nào |
| Đăng nhập lúc được lúc lỗi 500 | Thường do mạng giữa hai máy chậm hoặc đứt: `tailscale ping`, rồi hai dòng trên |
| Một ca B báo KHÔNG ĐẠT | Đọc dòng số đo, nói thật với hội đồng, chiếu kết quả lượt chạy trước ở mục 9 |

---

## 9. Kết quả (điền sau mỗi lượt chạy)

| Ngày | Số máy | Mạng | Ca | Kết quả | Số đo (RTO, dòng mất, thời gian chuyển) |
|---|---|---|---|---|---|
| 2026-11-30 | 3/3 | Nối thẳng (8–18 ms) | `csdl-trung-tam` | **4/4 ĐẠT** | RTO 4,5 s; 190 lần ghi đã xác nhận, mất 0 dòng; máy chính chuyển máy 1 → máy 3; máy 1 quay lại làm bản sao |
| 2026-11-30 | 3/3 | Nối thẳng | `40-rebalance.sh` | 2/3 chuyển được | ACC → máy 2 trong 3,2 s; SALES → máy 3 trong 7,2 s; HR bị từ chối vì bản đích chưa nằm trong nhóm xác nhận đồng bộ (cơ chế bảo vệ đúng) |

---

## 10. Giới hạn và rủi ro đã biết (nói thẳng với hội đồng)

| Giới hạn | Ảnh hưởng | Hướng xử lý |
|---|---|---|
| Ba máy ở ba nơi phải đi qua trạm chuyển tiếp | Mỗi lần ghi chậm thêm một lượt mạng (đo được 109–142 ms giữa máy 1 và máy 3); trạm tắt thì cụm chậm hẳn (trạm công cộng, đo được 449–631 ms) | Trạm riêng (`docs/16b`); mạng tốt nhất là chung LAN |
| Máy có mạng chặn UDP | Không dùng được trạm riêng, phải đi vòng trạm công cộng | Tắt VPN, đổi mạng (Wi-Fi điện thoại), hoặc ngồi chung LAN |
| Lỗi địa chỉ ảo của Docker sau khi máy khởi động lại (đã gặp trên 2 máy) | Dịch vụ trên máy đó không nối được dịch vụ khác | Khởi động lại Docker trên máy đó; về lâu dài chuyển dịch vụ quan trọng sang kiểu nối thẳng bằng DNS |
| Cổng vào không tự chuyển khi ở ba nơi | Người dùng phải đổi sang địa chỉ máy khác | Chung LAN có địa chỉ ảo; hoặc bộ cân bằng tải bên ngoài |
| Watchdog phần cứng cho Patroni đang tắt | Rào chắn ghi hai nơi dựa vào khóa etcd và failsafe | Có thể bật softdog trên máy Linux thật |
| Dữ liệu của bản một máy chưa chuyển sang cụm | Cụm chạy với dữ liệu mẫu | Cần một khoảng dừng để chuyển; chờ nhóm chốt |
| Chưa có ca đo tải nhiều người dùng trên cụm | Chưa có số đo thông lượng khi mất máy | Bổ sung sau |
| Image MinIO công khai đã ngừng phát hành | | Dùng bản đóng gói Chainguard (cùng mã nguồn), lưu ở kho nội bộ của cụm |
