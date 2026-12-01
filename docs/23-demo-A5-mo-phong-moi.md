# 23. Demo A5: Mở phòng ban mới thành một node thật, không ai bị gián đoạn

**Thông điệp:** bài toán "khó mở rộng" và giải pháp của nhóm "khi thêm một phòng mới chỉ cần thêm một node vào luồng, không gián đoạn các phòng khác". Ngay trong buổi demo, hệ thống dựng một phòng mới **thật**: CSDL riêng 3 bản ở 3 máy, 3 bản máy chủ, kho tệp riêng, đường đồng bộ riêng. Phòng mới tự có mặt ở màn đăng nhập, tìm kiếm toàn công ty và giám sát; theo đúng quy tắc phân quyền như phòng cũ. Trong lúc đó nhân viên các phòng cũ làm việc bình thường.

**Tính chất phân tán thể hiện:** mở rộng theo chiều ngang, tự đăng ký (service discovery qua Registry), tách biệt dữ liệu theo phòng.

**Là thao tác thật:** không phải màn hình dựng sẵn. Kết thúc có thể liệt kê từng thành phần vừa được tạo trên 3 máy.

**Thời lượng:** khoảng 6 phút (dựng phòng 1–2 phút).

Ví dụ dùng phòng **Pháp chế**, mã **PC**. Mỗi lần demo dùng một mã chưa có (phòng Marketing, mã MKT, đã được dựng trước đó).

---

## 1. Phân vai

| Người | Ở đâu | Việc |
|---|---|---|
| Người kỹ thuật | Máy 1, cửa sổ lệnh | Chạy lệnh mở phòng |
| Người trình bày | Máy 1, trình duyệt | Thao tác giao diện, nói |

Phiên đăng nhập (mỗi phiên một trình duyệt hoặc cửa sổ ẩn danh riêng):
- **A:** Ban Giám đốc, tab **Giám sát hệ thống**.
- **B:** Nhân viên Phòng Nhân sự (làm việc trong lúc mở phòng).
- **C:** dùng sau khi phòng mới sẵn sàng.

## 2. Chuẩn bị

1. Cả 3 máy bật; chạy kiểm sẵn sàng và thấy "SẴN SÀNG DEMO":
   ```
   bash scripts/swarm/45-san-sang-demo.sh
   ```
2. Kiểm bộ nhớ trống (mỗi phòng mới dùng khoảng 0,5–1 GB mỗi máy):
   ```
   bash scripts/swarm/48-co-gian-phong.sh trang-thai
   ```
   Dòng đầu "Máy: m1 … trống X MB": mỗi máy nên còn trên 1,5 GB.
3. Chọn mã phòng chưa có (chữ thường không dấu, ví dụ `PC`). Màn đăng nhập hiện danh sách phòng đang có.

## 3. Lệnh mở phòng (máy 1, trong Ubuntu, thư mục dự án)

```
SEED_DEMO_USERS=true bash scripts/swarm/31-deploy-department.sh PC "Phòng Pháp chế"
```

Lệnh in lần lượt 5 bước, mỗi bước là một việc thật:

| Bước in ra | Việc thật |
|---|---|
| `1. Kho tệp: bucket pc-documents và tài khoản riêng của phòng` | Tạo vùng lưu tệp riêng và tài khoản chỉ thấy vùng của phòng mình |
| `2. Deploy stack dms-pc` | Tạo CSDL 3 bản (mỗi máy một bản), 3 bản máy chủ phòng (mỗi máy một bản) |
| `3. Chờ CSDL của phòng có máy chính` | CSDL tự khởi tạo, áp cấu trúc bảng, bầu bản chính |
| `4. Chờ node phòng ban trả lời` | Máy chủ phòng chạy, tự đăng ký vào Registry |
| `5. Đăng ký connector Debezium (CDC)` | Mở đường đồng bộ phòng → trung tâm |

Lệnh tự sinh mật khẩu ngẫu nhiên cho CSDL và kho tệp của phòng mới (lưu ở tệp riêng, không vào git). `SEED_DEMO_USERS=true` tạo sẵn 3 tài khoản thử nghiệm của phòng: nhân viên, trưởng phòng, Ban Giám đốc.

## 4. Các bước trình bày

| Bước | Ai | Thao tác | Người xem thấy | Câu nói gợi ý |
|---|---|---|---|---|
| 1 | Người trình bày | Phiên A: chỉ bảng các phòng | 4 phòng: Nhân sự, Kế toán, Kinh doanh, Marketing | "Công ty quyết định mở phòng Pháp chế." |
| 2 | Người kỹ thuật | Chạy lệnh ở mục 3 | Cửa sổ lệnh in từng bước 1→5 | "Thêm phòng là thêm một node: CSDL riêng, máy chủ riêng, kho tệp riêng, trải trên cả 3 máy." |
| 3 | Người trình bày | **Trong lúc lệnh chạy**, phiên B (Nhân viên Nhân sự): tải lên một hồ sơ, tra cứu | Mọi thao tác đều được | "Các phòng cũ không bị dừng, không bị khởi động lại." |
| 4 | Mọi người | Phiên A khi lệnh in `OK phòng PC đã chạy trên cụm` | Chuông thông báo: **"Phòng ban mới tham gia hệ thống"**; bảng các phòng có thêm **Phòng Pháp chế: HOẠT ĐỘNG** | "Phòng mới tự báo danh, không ai sửa cấu hình phòng nào." |
| 5 | Người trình bày | Mở màn đăng nhập (cửa sổ C) | Danh sách phòng có **Phòng Pháp chế** | |
| 6 | Người trình bày | Cửa sổ C: đăng nhập **Trưởng Phòng Pháp chế** → tải lên "Hợp đồng mẫu pháp chế", phạm vi Nội bộ phòng ban | Tạo thành công | "Phòng mới làm việc được ngay." |
| 7 | Người trình bày | Cửa sổ C: đăng nhập **Nhân viên Phòng Pháp chế** → Tải lên | Ô phạm vi chỉ có "Nội bộ phòng ban" | "Phòng mới theo đúng quy tắc vai trò như phòng cũ." |
| 8 | Người trình bày | Cửa sổ C: đăng nhập **Ban Giám đốc** (chọn phòng Pháp chế) → tải lên "Quy định tuân thủ 2027", phạm vi **Toàn doanh nghiệp** | Tạo thành công | |
| 9 | Người trình bày | Phiên B (Nhân viên Nhân sự): tra cứu "tuân thủ", rồi "hợp đồng mẫu pháp chế" | Thấy "Quy định tuân thủ 2027" (dòng Node có thêm **PC … ms**); **không** thấy hợp đồng nội bộ của Pháp chế | "Tìm kiếm toàn công ty tự có phòng mới; tài liệu nội bộ của phòng mới không lộ." |
| 10 | Người kỹ thuật | (Tùy chọn, chứng minh là node thật) chạy `docker service ls --filter name=dms-pc` | 3 dòng CSDL `pc-pg-1/2/3`, 3 dòng máy chủ `dept-pc-1/2/3`, mỗi dòng `1/1` | "Đây là các thành phần thật vừa được tạo, mỗi máy một bản." |

## 5. Phương án tự động (kiểm trước giờ demo)

```
MA_PHONG=PC TEN_PHONG="Phòng Pháp chế" bash scripts/swarm/55-kich-ban-nghiep-vu.sh mo-phong
```
Lệnh dựng phòng (nếu chưa có), đo trong lúc đó nhân viên HR có gặp lỗi không, kiểm không CSDL nào của phòng cũ bị khởi động lại, kiểm đăng nhập 3 vai trò, quy tắc phạm vi, tìm kiếm toàn công ty và không lộ tài liệu nội bộ, rồi dọn tài liệu thử. Phòng mới được giữ lại. Lưu ý: chạy phương án tự động với một mã thì lần demo sau phải dùng mã khác, hoặc trình bày phòng đó như phòng đã có.

**Đã đo (đủ 3 máy, phòng Marketing):** 8/8 đạt; phòng mới sẵn sàng sau 32 giây; nhân viên HR làm việc suốt lúc dựng, 0 lỗi trên 48 thao tác; không CSDL nào của phòng cũ bị khởi động lại; tài liệu Toàn doanh nghiệp của phòng mới tìm thấy sau 0,2–2,4 giây.

## 6. Ý nghĩa để trả lời khi hỏi

- **Vì sao không phải sửa phòng cũ?** Mỗi phòng là một nhóm dịch vụ riêng dùng chung một bản thiết kế; cổng vào định tuyến theo mã phòng (`/api/dept/<mã>/…`); tìm kiếm lấy danh sách phòng từ Registry mỗi lần. Phòng mới đăng ký là tự có mặt.
- **Dữ liệu tách thế nào?** CSDL riêng (3 bản), vùng tệp riêng với tài khoản riêng chỉ thấy vùng của mình, đường đồng bộ riêng.
- **Có giới hạn số phòng không?** Giới hạn ở tài nguyên máy. Mỗi phòng cần khoảng 0,5–1 GB mỗi máy; cụm hiện tại còn chỗ cho khoảng 1–2 phòng nữa. Thêm phòng nhiều hơn thì thêm máy.
- **Phòng mới có chịu lỗi như phòng cũ không?** Có: 3 bản CSDL ở 3 máy, 3 bản máy chủ, được bộ tự co giãn quản lý như các phòng khác.

## 7. Hạn chế, nói thẳng nếu được hỏi

- Mở phòng hiện chạy bằng **một lệnh của người kỹ thuật**, chưa có nút trên giao diện của Ban Giám đốc (đã đề xuất làm sau).
- Tab **Theo dõi chuyển đổi** chưa có dòng cho phòng mới; dùng tab **Giám sát hệ thống**.
- **Gỡ hẳn một phòng** (xóa CSDL, vùng tệp, đường đồng bộ, mục trong Registry) chưa có lệnh tự động; phòng tạo trong demo nên giữ lại.

## 8. Nếu trục trặc

| Hiện tượng | Xử lý |
|---|---|
| Lệnh in `CHƯA kho tệp chưa sẵn sàng` | Kho tệp đang lỗi: phòng vẫn chạy nhưng tải tệp lên chưa được; chạy lại đúng lệnh khi kho tệp sẵn sàng (lệnh làm lại được, không tạo trùng) |
| Bước 3 chờ quá 3 phút | Kiểm máy nào thiếu bộ nhớ (`48-co-gian-phong.sh trang-thai`); chạy kiểm sẵn sàng |
| Màn đăng nhập chưa có phòng mới | Tải lại trang (danh sách đọc từ Registry khi mở trang) |
| Giao diện báo quá giới hạn tốc độ (429) | Đóng bớt cửa sổ trên máy 1, đợi vài giây rồi tải lại |
