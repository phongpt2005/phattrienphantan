# 19. Demo A1: Tắt hẳn một máy, mọi người vẫn làm việc

**Thông điệp:** mất trọn một máy mà người dùng vẫn làm việc, không mất dữ liệu đã lưu; máy quay lại thì hệ thống tự đưa mọi thứ về như cũ, không ai gõ lệnh.

**Tính chất phân tán thể hiện:** chịu lỗi (nhân bản, bầu bản chính theo đa số), trong suốt với người dùng, tự phục hồi (chép bù, trả bản chính về chỗ cũ, tự sửa đường đồng bộ).

**Thời lượng:** khoảng 10 phút (tắt máy 1 phút, chờ chuyển 20–40 giây, thao tác 2 phút, bật lại và chờ tự phục hồi 3–5 phút).

---

## 1. Phân vai

| Người | Ở đâu | Việc |
|---|---|---|
| Người trình bày | Máy 1 (máy chiếu) | Thao tác giao diện, nói |
| Người giữ máy 3 | Máy 3 | Tắt và bật máy khi được gọi |
| Người giữ máy 2-1 | Máy 2-1 | Để máy chạy, không thao tác nặng |
| Người kỹ thuật (có thể là người trình bày) | Máy 1 | Chạy 2 lệnh chuẩn bị trước giờ demo, xử lý nếu trục trặc |

## 2. Chuẩn bị (trước giờ demo 15 phút)

1. Bật cả 3 máy, mở Ubuntu trên từng máy.
2. **Đưa bản chính cả 4 CSDL về máy 3**, để khi tắt máy 3 người xem thấy cả 4 cùng chuyển:
   ```
   bash scripts/swarm/47-dua-chinh-ve-may.sh m3
   ```
   Lệnh này cũng đặt máy ưu tiên của bộ trả về (failback) là máy 3, nên sau demo bản chính tự quay về máy 3.
3. **Kiểm sẵn sàng**, phải thấy dòng cuối "SẴN SÀNG DEMO":
   ```
   bash scripts/swarm/45-san-sang-demo.sh
   ```
4. Máy 1 mở giao diện hệ thống trong **1 cửa sổ thường** (Ban Giám đốc) và **1 cửa sổ ẩn danh** (Nhân viên Phòng Kinh doanh). Đăng nhập bằng nút đăng nhập nhanh. Phiên có hạn 8 giờ; nếu bị đưa về màn đăng nhập với thông báo "Phiên đăng nhập đã hết hạn" thì đăng nhập lại.
5. Cửa sổ Ban Giám đốc mở **Theo dõi chuyển đổi**. Kiểm:
   - Dòng trên cùng: **"Hệ thống hoạt động bình thường"**.
   - Ba khung máy đều **13/13**.
   - Bảng "Ai đang giữ vai trò chính": 4 CSDL đều ở **Máy 3**.
   Nếu chưa đúng thì chờ 1–2 phút (bản sao đang chép bù), không bắt đầu.

## 3. Các bước trình bày

| Bước | Ai | Thao tác | Chỉ cho người xem | Câu nói gợi ý |
|---|---|---|---|---|
| 1 | Người trình bày | Chỉ bảng **"Vai trò theo máy"** | Cột Máy 3 có **CHÍNH** của cả 4 CSDL; cột Máy 1, Máy 2 là **Bản sao** | "Mỗi CSDL có một bản chính nhận ghi và hai bản sao chép liên tục ở hai máy kia. Hiện bản chính đều ở máy 3." |
| 2 | Người trình bày | Cửa sổ ẩn danh (Nhân viên Kinh doanh): tải lên một hồ sơ, đặt tên ví dụ "Hợp đồng trước sự cố" | Hồ sơ xuất hiện trong kho | "Đây là dữ liệu ghi trước khi có sự cố." |
| 3 | Người giữ máy 3 | **Tắt nguồn máy 3** (giữ nút nguồn hoặc rút điện) | | "Chúng tôi tắt hẳn máy 3, không báo trước cho hệ thống." |
| 4 | Mọi người | Nhìn **Theo dõi chuyển đổi** 20–40 giây (tự cập nhật mỗi 3 giây) | Cột Máy 3 chuyển **"Không trả lời"**, khung Máy 3 báo mất kết nối; ô **CHÍNH** của 4 CSDL nhảy sang Máy 1 hoặc Máy 2; dòng trên cùng đổi thành "Hệ thống vẫn hoạt động…" | "Hệ thống tự phát hiện máy mất, bầu bản sao lên làm chính. Phải được đa số đồng ý nên không bao giờ có hai bản chính." |
| 5 | Người trình bày | Cửa sổ ẩn danh: tải lên hồ sơ "Hợp đồng trong lúc sự cố", tra cứu, mở hồ sơ ở bước 2 | Mọi thao tác đều được; hồ sơ bước 2 vẫn còn | "Người dùng vẫn làm việc. Dữ liệu ghi trước sự cố không mất, vì mỗi lần ghi đã được bản sao ở máy khác xác nhận." |
| 6 | Người trình bày | Cửa sổ Ban Giám đốc: **Tra cứu toàn doanh nghiệp** một từ khóa | Dòng "Node HR … ms, ACC … ms, SALES … ms, MKT … ms" vẫn đủ | "Tìm kiếm toàn công ty vẫn chạy." |
| 7 | Người giữ máy 3 | **Bật lại máy 3**, mở Ubuntu | Sau 1–2 phút khung Máy 3 sống lại, các ô cột Máy 3 thành **Bản sao** (đang chép bù) | "Máy quay lại, tự nhận mình là bản sao và chép phần đã thay đổi." |
| 8 | Mọi người | Chờ thêm 1–2 phút, **không gõ lệnh** | Ô **CHÍNH** của 4 CSDL tự quay về **Máy 3**; dòng trên cùng về "bình thường" | "Hệ thống tự đưa mọi thứ về như cũ." |
| 9 | Người trình bày | Cửa sổ ẩn danh: tra cứu "Hợp đồng trong lúc sự cố" | Hồ sơ tạo lúc máy 3 tắt vẫn còn, tìm thấy | "Không mất gì trong suốt quá trình." |

## 4. Số đo để trả lời khi được hỏi

| Câu hỏi | Số đo (đủ 3 máy, Internet giữa 3 nhà) |
|---|---|
| Bao lâu thì có bản chính mới? | 18 giây (tắt máy 3, cả 4 CSDL) |
| Bao lâu thì tự trả về? | 100 giây sau khi máy 3 chép bù xong |
| Có mất dữ liệu không? | Tắt bản chính CSDL trung tâm giữa lúc ghi liên tục: gián đoạn 4,3–4,5 giây, mất 0 dòng đã xác nhận (2 lần đo, 159 và 190 lần ghi) |
| Nếu tắt 2 máy? | Còn 1 máy thì hệ thống cố ý ngừng ghi vì không đủ đa số, để không bao giờ có hai nơi cùng ghi rồi lệch dữ liệu |

## 5. Phần chạy ngầm sau khi bật lại (không cần thao tác)

Khi bản chính đổi máy, đường đồng bộ phòng → trung tâm (CDC) của một phòng có thể bị kẹt: bản chép "khe sao chép" trên máy mới lên làm chính trỏ vào nhật ký đã bị xóa. Đã gặp ngày 2026-12-01 với phòng Nhân sự: tài liệu mới không lên tìm kiếm toàn công ty khoảng 50 phút mà không ai biết.

Nay bộ canh connector tự phát hiện (khe không có ai đọc dù đã khởi động lại), tự sửa khe và tự phát lại tài liệu của phòng đó, trong khoảng **1,5 phút**. Sau bước 8, nếu tìm kiếm toàn công ty chưa thấy tài liệu vừa tạo ở một phòng thì **chờ 2 phút** rồi tìm lại.

## 6. Lưu ý

- **Không tắt máy 1** (máy chiếu, nơi mở giao diện).
- **Không tắt 2 máy cùng lúc.**
- **Máy 2-1 là máy yếu nhất.** Khi máy 3 tắt, máy 2-1 gánh nhiều bản chính: thao tác có thể chậm vài giây, có lần tải tệp quá 30 giây. Dùng tệp nhỏ khi demo bước 5.
- Nếu ngay trước demo khung Máy 2 có nhiều "Không trả lời" (máy 2-1 chập chờn), chờ màn hình về "bình thường" rồi mới tắt máy 3.
- Nhãn **"Dữ liệu cũ … giây, đang đọc lại"** trên màn theo dõi nghĩa là lượt đọc trạng thái vừa rồi chưa xong (thường do máy 2-1 chậm). Số liệu sẽ tự cập nhật ở lượt sau; không phải lỗi của cụm.
- Máy 3 bật lại sau 3 phút vẫn chưa vào: kiểm Ubuntu đã mở và có mạng. Vẫn không được thì chuyển cảnh khác, người kỹ thuật xử lý sau.

## 7. Sau buổi demo

Trả bản chính về bố trí theo phòng (trung tâm và Nhân sự ở máy 1, Kế toán ở máy 2-1, Kinh doanh ở máy 3):
```
bash scripts/swarm/47-dua-chinh-ve-may.sh phong
```
