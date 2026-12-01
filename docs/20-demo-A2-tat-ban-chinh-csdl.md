# 20. Demo A2: Tắt đột ngột bản chính CSDL trung tâm giữa lúc đang ghi, không mất dữ liệu

**Thông điệp:** bản chính cơ sở dữ liệu chết đúng lúc đang có người ghi liên tục; hệ thống tự bầu bản chính mới trong vài giây và **không mất một dòng nào đã báo ghi thành công**. Máy cũ quay lại thì tự làm bản sao, không bao giờ có hai bản chính.

**Tính chất phân tán thể hiện:** nhân bản đồng bộ (mỗi lần ghi phải được một bản sao ở máy khác xác nhận), bầu bản chính theo đa số, chống chia đôi dữ liệu, tự phục hồi.

**Khác A1 ở chỗ:** A1 cho thấy *người dùng vẫn làm việc* khi mất máy; A2 **chứng minh bằng con số** là không mất dữ liệu: màn hình đếm từng lần ghi được xác nhận và đối chiếu ở cuối.

**Thời lượng:** khoảng 4 phút (ghi 75 giây, chờ máy cũ quay lại làm bản sao tối đa 2 phút).

**Là sự cố thật:** tiến trình CSDL bản chính bị dừng hẳn (không phải mô phỏng); tiến trình ghi là một giao dịch thật vào CSDL trung tâm mỗi lần, chạy trong cụm.

---

## 1. Phân vai

| Người | Ở đâu | Việc |
|---|---|---|
| Người chạy lệnh | Máy 1 | Chạy 1 lệnh, chiếu cửa sổ lệnh |
| Người trình bày | Máy 1 (trình duyệt) | Chỉ màn Theo dõi chuyển đổi, nói |
| Người giữ máy 2-1, máy 3 | Tại máy | Để máy chạy, không cần thao tác |

## 2. Chuẩn bị (trước 5 phút)

1. Cả 3 máy đang bật. Chạy kiểm sẵn sàng, phải thấy "SẴN SÀNG DEMO":
   ```
   bash scripts/swarm/45-san-sang-demo.sh
   ```
2. Máy 1 chia màn hình thành hai nửa:
   - **Trái:** cửa sổ lệnh (Ubuntu), đã vào thư mục dự án trên máy ảo.
   - **Phải:** trình duyệt, Ban Giám đốc, tab **Theo dõi chuyển đổi**. Dòng trên cùng phải là "Hệ thống hoạt động bình thường".
3. Xem trong bảng "Ai đang giữ vai trò chính" CSDL Trung tâm đang ở máy nào (theo bố trí demo hiện tại: Máy 3). Đây là bản sẽ bị tắt.

## 3. Lệnh duy nhất

```
bash scripts/swarm/50-demo-su-co.sh csdl-trung-tam
```

Lệnh tự làm toàn bộ: bắt đầu ghi, tắt bản chính, đo, bật lại bản cũ, kiểm bản cũ quay về làm bản sao. Không cần thao tác gì thêm.

## 4. Diễn tiến và lời nói

| Thời điểm | Cửa sổ lệnh in | Màn Theo dõi chuyển đổi | Câu nói gợi ý |
|---|---|---|---|
| Bắt đầu | Dòng trạng thái: `central-pg-3:CHÍNH/running`, hai bản còn lại `sao-quorum/streaming` | CSDL Trung tâm: CHÍNH ở Máy 3, Bản sao ở Máy 1, Máy 2 | "Trung tâm có 3 bản ở 3 máy. Bản sao được đánh dấu *quorum* nghĩa là mỗi lần ghi phải chờ ít nhất một bản sao xác nhận." |
| Giây 0–10 | `đang ghi liên tục vào CSDL central (75s)`; mỗi 2 giây một dòng `giây N: đã ghi xong X lần (+k), lỗi 0` | Không đổi | "Có một tiến trình đang ghi liên tục, mỗi lần là một giao dịch đã commit. Chúng tôi đếm từng lần." |
| Giây 10 | `đã tắt dms_central-pg-3 lúc …` | | "Giờ tắt đột ngột bản chính, không báo trước." |
| Giây 10–15 | Vài dòng `(+0) … <- đang chờ máy chính mới`, số lỗi tăng vài lần | Ô Máy 3 của CSDL Trung tâm chuyển **Không trả lời**; ô **CHÍNH** nhảy sang Máy 1 hoặc Máy 2 | "Có vài giây không ghi được: đó là lúc các máy còn lại bầu bản chính mới, cần đa số đồng ý." |
| Giây ~15 | `ghi lại được lúc …`, `ĐẠT máy chính mới: central-pg-X (cũ: central-pg-3)`; các dòng tiếp theo `(+k)` tăng đều | Dòng trên cùng: "Hệ thống vẫn hoạt động…" | "Bản sao đã lên làm chính, ghi tiếp bình thường." |
| Giây 75 | `KẾT QUẢ scope=central ghi_được=… lỗi=… RTO=…s mất_dòng_đã_xác_nhận=0`; `ĐẠT RPO = 0`; `ĐẠT RTO …s (<= 30s)` | | **Chỉ vào `mất_dòng_đã_xác_nhận=0`:** "Mọi lần đã báo ghi thành công đều còn. Lần nào lỗi là lần chưa được xác nhận, người dùng thấy lỗi và gửi lại, không có chuyện báo thành công rồi mất." |
| Sau đó | `đã bật lại dms_central-pg-3`, rồi `ĐẠT central-pg-3 quay lại làm bản sao, đang streaming (không có hai máy chính)`; cuối cùng `Tổng: 4 đạt, 0 không đạt` | Ô Máy 3 thành **Bản sao** | "Bản chính cũ quay lại, phát hiện mình đã bị thay nên tự tua lại và làm bản sao. Không bao giờ có hai bản chính cùng nhận ghi." |
| 1–2 phút sau (không cần chờ khi trình bày) | | Ô **CHÍNH** tự quay về Máy 3 (bộ trả về, chuyển có kiểm soát, gián đoạn vài giây) | "Khi máy cũ ổn định, hệ thống tự trả bản chính về vị trí ưu tiên." |

## 5. Ý nghĩa các con số (để trả lời khi hỏi)

| Số | Nghĩa | Đã đo |
|---|---|---|
| **RTO** | Khoảng không ghi được, từ lúc bản chính chết tới lúc ghi lại được | 4,3 s và 4,5 s (2 lần, đủ 3 máy); ngưỡng đặt ra 30 s |
| **RPO / mất dòng đã xác nhận** | Số lần đã báo "ghi xong" nhưng sau đó không còn trong CSDL | 0 (159 và 190 lần ghi) |
| **lỗi** | Số lần ghi bị từ chối trong lúc bầu (người dùng thấy lỗi, gửi lại) | 5 lần trong khoảng 4 s |

Vì sao không mất: mỗi giao dịch chỉ được báo thành công khi **một bản sao ở máy khác** đã nhận đủ dữ liệu (sao chép đồng bộ theo đa số). Bản sao được bầu lên luôn là bản đã nhận đủ.

Vì sao không có hai bản chính: muốn làm bản chính phải giữ "khóa" trong bộ đồng thuận etcd (3 nút, cần 2 đồng ý). Bản cũ quay lại không có khóa nên chỉ được làm bản sao.

## 6. Có thể làm thêm trong lúc lệnh đang chạy (tùy chọn)

Cửa sổ ẩn danh, **Nhân viên Phòng Nhân sự** tải lên một hồ sơ đúng lúc bản chính trung tâm vừa bị tắt: vẫn thành công, vì mỗi phòng có CSDL riêng. Nói: "Sự cố ở trung tâm không làm phòng ban ngừng việc." Các thao tác cần trung tâm (xin quyền liên phòng) có thể báo "trung tâm tạm ngừng, thử lại sau" trong vài giây đó, đúng thiết kế.

## 7. Biến thể

- **Cùng ca cho CSDL riêng của một phòng:** `bash scripts/swarm/50-demo-su-co.sh csdl-phong hr` (hoặc `acc`, `sales`). Chỉ phòng đó đổi bản chính; phòng khác không bị ảnh hưởng. Sau ca này, nếu tìm kiếm toàn công ty chưa thấy tài liệu mới của phòng đó, chờ 2 phút: bộ canh connector tự sửa đường đồng bộ (xem `docs/19` mục 5).

## 8. Nếu trục trặc

| Hiện tượng | Xử lý |
|---|---|
| Lệnh in "Ca này cần ít nhất 3 máy" | Một máy đang tắt hoặc mất mạng: bật lại, chạy lại kiểm sẵn sàng |
| Lệnh in "Mạng giữa các máy đi vòng qua trạm công cộng" | Kiểm trạm chuyển tiếp (`docs/16b`); số đo RTO sẽ sai nếu chạy |
| `KHÔNG ĐẠT … chưa quay lại làm bản sao sau 120 giây` | Không ảnh hưởng dữ liệu; bộ trả về tự dựng lại bản sao đứng sau 2 phút. Chạy lại kiểm sẵn sàng sau 3 phút |
| Màn theo dõi hiện nhãn "Dữ liệu cũ … giây" | Lượt đọc trạng thái chưa xong (thường do máy 2-1 chậm), tự cập nhật ở lượt sau |
| Ctrl+C giữa chừng | Lệnh tự bật lại thành phần đã tắt; chạy lại kiểm sẵn sàng |
