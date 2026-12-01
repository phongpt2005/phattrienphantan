# 24. Tổng hợp demo A1–A5: cách xử lý, bản chất thành phần, lệnh, đầu vào và đầu ra

Tài liệu này gom năm cảnh demo về **một chỗ**, ghi rõ với mỗi cảnh: sự cố gì, hệ thống xử lý thế nào, thành phần nào đóng vai trò gì, lệnh nào chạy, đầu vào và đầu ra quan sát được, và số đo đã có. Các hướng dẫn trình bày chi tiết nằm ở `docs/19` đến `docs/23`; tài liệu này là bản đối chiếu.

**Cách đọc:** mỗi cảnh có năm phần: (1) bài toán và kết quả mong đợi; (2) bản chất các thành phần liên quan; (3) lệnh và đầu vào; (4) đầu ra cần thấy; (5) số đo và cách xử lý khi trục trặc.

---

## 0. Bản đồ thành phần (dùng chung cho cả năm cảnh)

| Thành phần | Bản chất | Vai trò trong demo |
|---|---|---|
| **Cụm 3 máy (Docker Swarm)** | 3 máy điều khiển cụm (manager), mỗi máy một nhãn `m1`, `m2`, `m3` | Chịu lỗi một máy: cụm còn đa số thì tự xếp lại dịch vụ |
| **Patroni + etcd** (CSDL) | Mỗi CSDL có 3 bản: 1 **CHÍNH** nhận ghi, 2 **bản sao** chép đồng bộ. etcd bầu bản chính, cần đa số 2/3 | Khi bản chính chết, bản sao đồng bộ được bầu lên; không có hai bản chính cùng lúc |
| **Bố trí theo phòng** | Trung tâm và HR ở máy 1, ACC ở máy 2-1, SALES ở máy 3 (mặc định). Bản chính có thể dồn về máy 3 để demo A1 | Quyết định máy nào "mất" thì phòng nào đổi bản chính |
| **Bộ trả về (failback)** | Dịch vụ `dms_failback` đưa bản chính về máy ưu tiên khi máy đó sống lại và ổn định 60 s | Sau demo tự quay về bố trí cũ, không cần lệnh |
| **Máy chủ phòng (dept-*)** | Mỗi phòng 3 bản, mỗi máy một bản; phòng tự trị, ghi vào CSDL của chính nó | Phòng vẫn làm việc khi trung tâm hay phòng khác sập |
| **Trung tâm (central)** | CSDL chỉ mục chung: nhận sự kiện đồng bộ từ các phòng để tìm kiếm toàn công ty và báo cáo | Chỉ cần cho những việc liên phòng; sập thì các phòng vẫn chạy |
| **CDC (Debezium + Kafka)** | Đọc nhật ký thay đổi của CSDL phòng, đẩy lên Kafka, trung tâm tiêu thụ | Đường đồng bộ phòng → trung tâm. Có thể kẹt sau khi đổi bản chính |
| **Bộ canh connector (watchdog)** | Dịch vụ theo dõi đường CDC; tự khởi động lại task lỗi, tự sửa khe sao chép hỏng và phát lại tài liệu | Tự phục hồi đường đồng bộ sau sự cố, không cần người |
| **Registry** | Danh bạ phòng: phòng nào đang sống, nút nào phục vụ | Quyết định phòng có xuất hiện trong đăng nhập, tìm kiếm, giám sát |
| **Search gateway** | Tìm kiếm hợp nhất: hỏi song song các phòng, dùng chỉ mục trung tâm khi phòng không trả lời (có nhãn dự phòng) | Tìm kiếm không dừng khi một phòng sập |
| **Gateway (nginx)** | Cửa vào duy nhất (cổng 8000), giới hạn tốc độ, định tuyến tới phòng | Người dùng chỉ biết một địa chỉ |
| **Bộ tự co giãn backend** | Thêm bản máy chủ phòng khi đông, bớt khi thưa, tối thiểu 1 bản mỗi máy | Không dùng trong năm cảnh này, nhưng là nền của cảnh thêm phòng |
| **Giao diện** | Màn Theo dõi chuyển đổi, Giám sát hệ thống, Kho hồ sơ, Trung tâm phê duyệt, Tra cứu toàn doanh nghiệp | Nơi người xem quan sát |

---

## A1. Tắt hẳn một máy, mọi người vẫn làm việc

**Bài toán:** điểm lỗi đơn lẻ; một máy hỏng không được kéo sập cả hệ thống.

**Bản chất đã dùng:** nhân bản đồng bộ + bầu bản chính theo đa số. Mỗi CSDL có bản chính trên một máy; khi máy đó mất, các bản sao trên máy khác được bầu lên làm bản chính; khi máy cũ sống lại thì chép bù và (theo bố trí) được trả bản chính về sau.

**Kịch bản:** đưa cả 4 bản chính về máy 3, tắt máy 3, quan sát bản chính chuyển sang máy 1 hoặc 2-1, người dùng vẫn tạo và xem hồ sơ, bật lại máy 3 thì tự về chỗ cũ.

**Lệnh và đầu vào:**

| Bước | Lệnh hoặc thao tác | Đầu vào |
|---|---|---|
| Chuẩn bị 1 | `bash scripts/swarm/47-dua-chinh-ve-may.sh m3` | Không |
| Chuẩn bị 2 | `bash scripts/swarm/45-san-sang-demo.sh` | Không |
| Trình bày | Tắt nguồn máy 3 (thao tác vật lý) | Người giữ máy 3 |
| Trình bày | Tải lên hồ sơ bằng tài khoản phòng Kinh doanh, tra cứu, mở hồ sơ cũ | Tài khoản `sales_staff` |
| Trình bày | Bật lại máy 3 | Thao tác vật lý |
| Sau demo | `bash scripts/swarm/47-dua-chinh-ve-may.sh phong` | Không |

**Đầu ra cần thấy:**
- Màn Theo dõi chuyển đổi: cột Máy 3 chuyển "Không trả lời"; ô CHÍNH của 4 CSDL nhảy sang máy 1 hoặc máy 2-1.
- Thao tác của người dùng vẫn thành công trong lúc máy 3 tắt.
- Sau khi bật lại, các ô cột Máy 3 thành "Bản sao", rồi CHÍNH quay về máy 3 sau 1–2 phút.

**Số đo đã có:** bản chính chuyển sau **18 s**; tự trả về sau **100 s**; ghi được trong lúc chuyển (A2).

**Xử lý khi trục trặc:**
- Máy 3 bật lại mà không vào cụm sau 3 phút: kiểm Ubuntu đã mở và có mạng.
- Đường đồng bộ phòng bị kẹt sau khi đổi máy: watchdog tự sửa trong khoảng 1,5 phút; nếu tìm kiếm toàn công ty chưa thấy hồ sơ mới thì chờ thêm 2 phút.
- Máy 2-1 là máy yếu nhất: khi gánh nhiều bản chính, thao tác có thể chậm vài giây; dùng tệp nhỏ.

---

## A2. Tắt đột ngột bản chính CSDL trung tâm giữa lúc đang ghi

**Bài toán:** không mất dữ liệu khi một máy chủ dữ liệu chết đột ngột.

**Bản chất đã dùng:** một lần ghi chỉ được báo "đã lưu" khi một bản sao đồng bộ khác đã nhận. Bản chính chết thì bản sao đó đã có đủ mọi dòng đã báo lưu, nên khi được bầu làm bản chính, không dòng nào mất.

**Kịch bản:** một tiến trình ghi liên tục vào CSDL trung tâm (75 s); giữa chừng bản chính bị giết; đo thời gian không ghi được (RTO) và số dòng đã báo lưu mà mất (RPO); cuối cùng máy cũ quay lại làm bản sao.

**Lệnh và đầu vào:**

| Bước | Lệnh | Đầu vào |
|---|---|---|
| Chuẩn bị | `bash scripts/swarm/45-san-sang-demo.sh` | Không |
| Trình bày | `bash scripts/swarm/50-demo-su-co.sh csdl-trung-tam` | Không (lệnh tự làm mọi bước) |
| Biến thể | `bash scripts/swarm/50-demo-su-co.sh csdl-phong hr` | Tên phòng |

**Đầu ra cần thấy (theo thứ tự):**
- Dòng đếm mỗi 2 giây: `giây N: đã ghi xong X lần (+8), lỗi 0`.
- `đã tắt dms_central-pg-3 lúc …`.
- Vài dòng `(+0) … <- đang chờ máy chính mới`, số lỗi tăng 1–3.
- `ghi lại được lúc …`, rồi số đếm tăng đều trở lại.
- `KẾT QUẢ scope=central ghi_được=… lỗi=… RTO=…s mất_dòng_đã_xác_nhận=0`.
- `ĐẠT RPO = 0` và `ĐẠT RTO … (<= 30s)`; cuối cùng `Tổng: 4 đạt, 0 không đạt`.

**Ý nghĩa các con số:**
- `ghi_được`: số lần ghi đã được xác nhận.
- `lỗi`: ghi **chưa** được xác nhận, người dùng biết là chưa lưu và có thể thử lại. Không phải dữ liệu mất.
- `RTO`: thời gian không ghi được.
- `mất_dòng_đã_xác_nhận` (RPO): số lần đã báo lưu nhưng không còn sau khi chuyển. Phải bằng 0.

**Số đo đã có:**

| Lần | Ghi được | Lỗi | RTO | Mất dòng |
|---|---|---|---|---|
| 2026-11-30 | 190 | — | 4,5 s | 0 |
| 2026-12-01 05:34 | 159 | 5 | 4,3 s | 0 |
| 2026-12-01 07:06 | 186 | 3 | 6,7 s | 0 |

**Xử lý khi trục trặc:** nhấn Ctrl+C giữa chừng vẫn an toàn; kịch bản luôn bật lại thành phần đã tắt. Không chạy ngay sau A1 khi máy vừa bật lại chưa chép bù xong.

---

## A3. Một phòng sập, các phòng khác vẫn làm việc

**Bài toán:** giải pháp "server riêng từng phòng": một server phòng lỗi thì hệ thống vẫn chạy, không ảnh hưởng phòng khác.

**Bản chất đã dùng:** mỗi phòng là một tập dịch vụ độc lập. Khi phòng Kinh doanh sập, Registry đánh dấu "ngừng phục vụ"; tìm kiếm chuyển sang chỉ mục trung tâm và gắn nhãn dữ liệu dự phòng; tài liệu nội bộ của phòng sập không bị lộ; phòng Nhân sự và Kế toán vẫn tạo hồ sơ và xin quyền.

**Lệnh và đầu vào:**

| Bước | Lệnh | Đầu vào |
|---|---|---|
| Chuẩn bị 1 | `bash scripts/swarm/45-san-sang-demo.sh` | Không |
| Chuẩn bị 2 | `bash scripts/swarm/46-du-lieu-mau.sh` (một lần) | Không |
| Trình bày (thủ công) | `docker service scale -d dms-sales_dept-sales-1=0 dms-sales_dept-sales-2=0 dms-sales_dept-sales-3=0` | Không |
| Trình bày | Phiên Nhân sự tạo hồ sơ; phiên Kế toán tra cứu, xin quyền; trưởng phòng Nhân sự duyệt | Tài khoản `hr_staff`, `acc_staff`, `hr_manager` |
| Khôi phục | `docker service scale -d dms-sales_dept-sales-1=1 dms-sales_dept-sales-2=1 dms-sales_dept-sales-3=1` | Không |
| Phương án tự động | `bash scripts/swarm/55-kich-ban-nghiep-vu.sh phong-sap` | Không (tự tắt, kiểm, bật lại) |

**Đầu ra cần thấy:**
- Ban Giám đốc: phòng Kinh doanh ở trạng thái "ngừng phục vụ" trên Registry.
- Phòng Nhân sự tạo hồ sơ được (HTTP 201).
- Tra cứu toàn doanh nghiệp có kết quả kèm nhãn dự phòng; tài liệu nội bộ Kinh doanh không hiện.
- Tải tệp của Kinh doanh báo 503 rõ ràng, không treo.
- Sau khi bật lại, phòng Kinh doanh tự đăng ký lại, phục vụ sau khoảng 5–15 s.

**Kết quả đo:** 9/9 (lượt 2026-12-01 tự động: 9/9; tải tệp của Kinh doanh báo 503 sau 142–474 ms; phục vụ lại sau 5–15 s).

**Xử lý khi trục trặc:** nếu phòng Kinh doanh không tự đăng ký lại, chạy `bash scripts/swarm/45-san-sang-demo.sh` để ép xếp lại dịch vụ.

---

## A4. Trung tâm sập, các phòng vẫn tự làm việc; bật lại thì đồng bộ bù

**Bài toán:** đồng bộ dữ liệu giữa phòng ban và trung tâm; tự trị khi trung tâm không có.

**Bản chất đã dùng:** phòng tự trị: mọi thao tác trong phòng chỉ cần CSDL của phòng. Mỗi thay đổi được đẩy lên trung tâm qua CDC (Debezium → Kafka). Khi trung tâm sập, các sự kiện đợi trong Kafka và nhật ký; khi trung tâm sống lại, tiêu thụ bù. Việc cần trung tâm (xin quyền liên phòng) báo 503 có thời gian thử lại.

**Kịch bản:** Ban Giám đốc ban hành thông báo toàn công ty và đo thời gian tới phòng khác; tắt trung tâm; HR tạo 3 hồ sơ; kiểm HR vẫn xem và tạo được, xin quyền báo tạm ngừng; bật trung tâm; kiểm 3 hồ sơ đã lên trung tâm.

**Lệnh và đầu vào:**

| Bước | Lệnh | Đầu vào |
|---|---|---|
| Chuẩn bị | `bash scripts/swarm/45-san-sang-demo.sh` | Không |
| Trình bày (thủ công) | `docker service scale -d dms_central-pg-1=0 dms_central-pg-2=0 dms_central-pg-3=0` | Không |
| Khôi phục | `docker service scale -d dms_central-pg-1=1 dms_central-pg-2=1 dms_central-pg-3=1` | Không |
| Phương án tự động | `bash scripts/swarm/55-kich-ban-nghiep-vu.sh trung-tam-sap` | Không |

**Đầu ra cần thấy:**
- Ban Giám đốc đăng nhập phòng Nhân sự, chọn "Phòng Nhân sự (HR) theo trung tâm" trong ô Kho đang xem.
- Khi trung tâm tắt: màn theo trung tâm hiện dải vàng "CSDL trung tâm tạm ngừng từ …", giữ số cũ; nhân viên HR vẫn thấy hồ sơ mới ở kho của phòng.
- Khi trung tâm bật lại: màn theo trung tâm có hồ sơ mới sau khoảng 5 s.
- Màn Giám sát hệ thống trả 200 suốt lúc trung tâm tắt (kiểm 20/20 lần).

**Số đo đã có:**

| Thời điểm | Kết quả |
|---|---|
| Đồng bộ 3 hồ sơ sau khi bật lại | 0,7 s (lượt 2026-12-01 09:57) |
| Thông báo từ phòng tới Kế toán | 0,5 s |
| Xin quyền khi trung tâm tắt | 503 sau 102–133 ms |
| Kết quả tổng | 5/5 |
| Hai vai trò trước sự cố | 17 = 17 hồ sơ |

**Xử lý khi trục trặc:**
- **Không ngắt lượt A4 giữa chừng.** Lượt bị ngắt làm CSDL trung tâm để tắt (0/0), mọi phần cần trung tâm hỏng; phải bật lại thủ công.
- Bật lại sau 1 phút mà chưa có bản chính trung tâm: chạy `45-san-sang-demo.sh`.
- Đường CDC của một phòng kẹt sau khi đổi bản chính: watchdog tự sửa; xem mục 5 của `docs/19`.

**Hai chỗ hiện số tài liệu (dễ nhầm):** Kho hồ sơ phòng ban đọc thẳng máy chủ phòng nên tăng ngay khi trung tâm chết; kho theo trung tâm (cho Ban Giám đốc) chỉ tăng sau khi trung tâm bật lại. Đây là chủ ý của thiết kế, không phải lỗi.

---

## A5. Mở phòng ban mới thành một node thật, không ai bị gián đoạn

**Bài toán:** khó mở rộng; thêm phòng không được gián đoạn các phòng đang chạy.

**Bản chất đã dùng:** mỗi phòng là một stack độc lập: CSDL 3 bản, máy chủ phòng 3 bản, kho tệp riêng, đường CDC riêng. Phòng mới tự đăng ký vào Registry; Ban Giám đốc và tìm kiếm tự thấy phòng mới; danh sách cụm giám sát lấy từ danh bạ nên không cần sửa cấu hình (từ bản ngày 2026-12-01).

**Lệnh và đầu vào:**

| Bước | Lệnh | Đầu vào |
|---|---|---|
| Chuẩn bị | `bash scripts/swarm/45-san-sang-demo.sh` | Không |
| Chuẩn bị | `bash scripts/swarm/48-co-gian-phong.sh trang-thai` | Không |
| Trình bày | `SEED_DEMO_USERS=true bash scripts/swarm/31-deploy-department.sh PC "Phòng Pháp chế"` | Mã phòng `PC` và tên phòng |
| Trình bày (song song) | Phiên Nhân sự tải lên, tra cứu | Tài khoản `hr_staff` |
| Phương án tự động | `bash scripts/swarm/55-kich-ban-nghiep-vu.sh mo-phong` | Không (dùng phòng `MKT` mặc định) |

**Đầu ra cần thấy:**
- Lệnh in 5 bước: `1. Kho tệp …`, `2. Deploy stack dms-pc`, `3. Chờ CSDL của phòng có máy chính`, `4. Chờ node phòng ban trả lời`, `5. Đăng ký connector Debezium (CDC)`; cuối cùng `OK phòng PC đã chạy trên cụm`.
- Chuông thông báo: "Phòng ban mới tham gia hệ thống".
- Đăng nhập được phòng mới bằng `pc_staff`, `pc_manager`, `admin`; Ban Giám đốc thấy phòng ở màn Giám sát và Theo dõi chuyển đổi.
- Nhân viên phòng cũ làm việc suốt lúc mở, không lỗi.

**Kết quả đo:** sẵn sàng sau 1–32 s; nhân viên HR làm việc suốt lúc mở phòng mới không lỗi; không CSDL nào của phòng cũ khởi động lại; 8/8.

**Lưu ý:** lệnh `31-deploy-department.sh` chỉ chạy **một lần** cho mỗi phòng. Chạy lại khi phòng đã có thì không tạo mới (kịch bản tự kiểm "đã có trên cụm").

---

## 7. Điều cần làm trước mỗi buổi demo (dùng chung)

| Việc | Lệnh | Kết quả đúng |
|---|---|---|
| Kiểm cụm | `bash scripts/swarm/45-san-sang-demo.sh` | "SẴN SÀNG DEMO" |
| Đưa bản chính về máy 3 (nếu demo A1) | `bash scripts/swarm/47-dua-chinh-ve-may.sh m3` | Mọi ô CHÍNH ở cột Máy 3 |
| Trả bản chính về bố trí theo phòng (sau demo) | `bash scripts/swarm/47-dua-chinh-ve-may.sh phong` | Trung tâm, HR ở máy 1; ACC ở máy 2-1; SALES ở máy 3 |
| Đăng nhập lại khi báo "Phiên đã hết hạn" | Đăng xuất rồi đăng nhập | Vào được giao diện |

**Lưu ý chung:**
- Không tắt máy 1 (máy chiếu, nơi mở giao diện); không tắt hai máy cùng lúc.
- Máy 2-1 là máy yếu nhất, khi gánh nhiều bản chính có thể chậm; dùng tệp nhỏ.
- Nhãn "Dữ liệu cũ … giây" trên Theo dõi chuyển đổi là lượt đọc trạng thái chưa xong, sẽ tự cập nhật.
- Để kịch bản chạy hết, không đóng cửa sổ lệnh giữa chừng.

## 8. Kiểm chứng

- Các số đo trong tài liệu này đến từ những lần chạy thật ngày 2026-11-30 và 2026-12-01 trên đủ 3 máy; chi tiết trong `docs/12-nhat-ky-tien-trinh.md` mục 21–24.
- Các sửa đổi chưa được kiểm trong một lượt tắt máy 3 thật có giám sát: nhánh tự sửa của watchdog CDC **chưa được kích hoạt thật**.
