# 21. Demo A3: Máy chủ phòng Kinh doanh sập, các phòng khác vẫn làm việc

**Thông điệp:** đúng giải pháp nhóm đặt ra từ đầu, "chia riêng server từng phòng: một server phòng lỗi thì hệ thống vẫn chạy, không ảnh hưởng phòng khác". Toàn bộ máy chủ phòng Kinh doanh ngừng hẳn; Nhân sự và Kế toán vẫn tạo hồ sơ, xin quyền, duyệt; tìm kiếm vẫn chạy và nói rõ phần nào là dữ liệu dự phòng; tài liệu nội bộ của phòng sập không bị lộ. Bật lại thì phòng Kinh doanh tự gia nhập lại.

**Tính chất phân tán thể hiện:** cô lập lỗi (mỗi phòng một nút độc lập), suy giảm có kiểm soát (dùng chỉ mục trung tâm thay cho nút đã sập, có nhãn), nút tự đăng ký lại.

**Là sự cố thật:** cả 3 bản máy chủ (backend) của phòng Kinh doanh ở 3 máy bị dừng hẳn; không có bản nào trả lời. CSDL của phòng vẫn giữ nguyên dữ liệu.

**Thời lượng:** khoảng 6 phút.

---

## 1. Phân vai

| Người | Ở đâu | Việc |
|---|---|---|
| Người kỹ thuật | Máy 1, cửa sổ lệnh | Chạy lệnh tắt và bật phòng Kinh doanh |
| Người trình bày | Máy 1, trình duyệt | Thao tác giao diện, nói |

Máy 1 mở 3 phiên đăng nhập (mỗi phiên một trình duyệt hoặc một cửa sổ ẩn danh riêng, vì các cửa sổ thường dùng chung một phiên):
- **A:** Ban Giám đốc, tab **Giám sát hệ thống**.
- **B:** Nhân viên Phòng Nhân sự.
- **C:** Trưởng Phòng Kế toán (để xin quyền), sau đó đổi sang Trưởng Phòng Nhân sự (để duyệt).

## 2. Chuẩn bị

1. Cả 3 máy bật, chạy kiểm sẵn sàng và thấy "SẴN SÀNG DEMO":
   ```
   bash scripts/swarm/45-san-sang-demo.sh
   ```
2. Tài liệu mẫu đã có (tạo một lần bằng `bash scripts/swarm/46-du-lieu-mau.sh`):
   - "Chinh sach ban hang toan cong ty" của phòng Kinh doanh, phạm vi Toàn doanh nghiệp.
   - "Bang gia san pham 2026" của phòng Kinh doanh, nội bộ phòng.
   - "Hop dong lao dong 2026 - mau chuan" của phòng Nhân sự, nội bộ phòng.
3. Phiên A, tab **Giám sát hệ thống**: phòng Kinh doanh (SALES) đang **HOẠT ĐỘNG**.

## 3. Các bước

| Bước | Ai | Thao tác | Người xem thấy | Câu nói gợi ý |
|---|---|---|---|---|
| 1 | Người trình bày | Phiên A: chỉ bảng các phòng | 4 phòng đều HOẠT ĐỘNG | "Mỗi phòng là một máy chủ riêng, mỗi máy chủ có 3 bản ở 3 máy." |
| 2 | Người kỹ thuật | **Tắt máy chủ phòng Kinh doanh** (lệnh ở mục 4) | | "Giờ tắt toàn bộ máy chủ phòng Kinh doanh, cả 3 bản." |
| 3 | Mọi người | Phiên A, chờ vài giây | Chuông thông báo bật lên **"Node phòng ban đã dừng"**, nội dung "Phòng SALES: … Tìm kiếm chuyển sang chỉ mục trung tâm cho phòng này"; dòng SALES đổi sang **ĐÃ DỪNG** (hoặc **MẤT KẾT NỐI** sau 30 giây nếu dừng đột ngột) | "Ban Giám đốc biết ngay phòng nào gặp sự cố." |
| 4 | Người trình bày | Phiên B (Nhân viên Nhân sự): tải lên một hồ sơ mới | Tạo thành công | "Phòng Nhân sự làm việc bình thường, không biết gì về sự cố bên Kinh doanh." |
| 5 | Người trình bày | Phiên C (Trưởng phòng Kế toán): Trung tâm phê duyệt → Xin quyền tài liệu phòng khác → chọn hợp đồng lao động của HR → Gửi | Gửi được | "Nghiệp vụ liên phòng giữa Kế toán và Nhân sự vẫn chạy." |
| 6 | Người trình bày | Phiên C đổi sang Trưởng phòng Nhân sự → Yêu cầu đến → Chỉ xem (DLP) → Duyệt | Duyệt được | |
| 7 | Người trình bày | Phiên B: Tra cứu toàn doanh nghiệp, gõ "chính sách bán hàng" | Vẫn thấy "Chinh sach ban hang toan cong ty"; dòng Node hiện **SALES DỰ PHÒNG** | "Phòng Kinh doanh sập nhưng tài liệu công khai của họ vẫn tìm được, lấy từ chỉ mục trung tâm. Hệ thống ghi rõ đây là dữ liệu dự phòng, không giả vờ là đầy đủ." |
| 8 | Người trình bày | Phiên B: tra cứu "bảng giá sản phẩm" | **Không** thấy bảng giá nội bộ của Kinh doanh | "Phòng sập không làm lộ tài liệu nội bộ của phòng đó." |
| 9 | Người trình bày | (Tùy chọn) Cửa sổ khác: đăng nhập Nhân viên Phòng Kinh doanh | Báo lỗi đăng nhập: máy chủ phòng này đang ngừng | "Chỉ người dùng của phòng sập bị ảnh hưởng." |
| 10 | Người kỹ thuật | **Bật lại máy chủ phòng Kinh doanh** (mục 4) | Sau 5–15 giây: thông báo **"Node phòng ban đã phục hồi"**; SALES về **HOẠT ĐỘNG**; tìm lại "chính sách bán hàng" thì dòng Node hiện SALES bình thường (có số ms) | "Bật lại là phòng tự gia nhập, không cấu hình gì thêm." |
| 11 | Người trình bày | Trưởng phòng Nhân sự: tab Đang chia sẻ → Thu hồi quyền vừa cấp ở bước 6 | | Dọn lại sau demo |

## 4. Lệnh tắt và bật (máy 1, trong Ubuntu, thư mục dự án)

Tắt cả 3 bản máy chủ phòng Kinh doanh:
```
docker service scale -d dms-sales_dept-sales-1=0 dms-sales_dept-sales-2=0 dms-sales_dept-sales-3=0
```
Bật lại (mỗi máy 1 bản như bình thường; bộ tự co giãn sẽ thêm bản nếu đông):
```
docker service scale -d dms-sales_dept-sales-1=1 dms-sales_dept-sales-2=1 dms-sales_dept-sales-3=1
```
Bộ tự co giãn không đụng tới phòng đang có bản bị đặt về 0, nên không tự bật lại giữa chừng.

## 5. Phương án tự động (kiểm trước giờ demo hoặc dự phòng)

```
bash scripts/swarm/55-kich-ban-nghiep-vu.sh phong-sap
```
Lệnh tự tắt phòng Kinh doanh, kiểm 9 mục (Registry báo ngừng, HR tạo hồ sơ, Kế toán xin quyền, HR duyệt, tìm kiếm dự phòng có nhãn, không lộ tài liệu nội bộ, tải tệp của phòng sập báo lỗi rõ ràng không treo, phòng tự phục vụ lại), rồi bật lại và dọn dữ liệu thử.

**Đã đo (đủ 3 máy):** 9/9 đạt nhiều lần; tải tệp của phòng sập báo lỗi rõ ràng (HTTP 503) sau 67–474 ms thay vì treo; phòng Kinh doanh phục vụ trở lại 5–15 giây sau khi bật.

## 6. Ý nghĩa để trả lời khi hỏi

- **Vì sao phòng khác không bị ảnh hưởng?** Mỗi phòng có máy chủ và CSDL riêng; Nhân sự và Kế toán không gọi tới máy chủ Kinh doanh khi làm việc của mình. Nghiệp vụ liên phòng (xin quyền, duyệt) đi qua trung tâm và máy chủ của chính phòng sở hữu tài liệu.
- **Vì sao vẫn tìm được tài liệu của phòng sập?** Tài liệu công khai được đồng bộ lên chỉ mục trung tâm. Khi một phòng không trả lời, tìm kiếm lấy phần của phòng đó từ chỉ mục và gắn nhãn dự phòng (có thể cũ vài giây).
- **Vì sao không lộ tài liệu nội bộ?** Chỉ mục trung tâm chỉ trả tài liệu công khai hoặc đã chia sẻ cho phòng người hỏi; tài liệu nội bộ chỉ máy chủ của chính phòng đó trả, mà máy chủ đó đang ngừng.
- **Tải tệp của phòng sập thì sao?** Báo lỗi rõ ràng ngay (dưới 0,5 giây), không treo; tệp nằm trong kho tệp chung nhưng chỉ máy chủ của phòng sở hữu mới được mở, sau khi kiểm quyền.

## 7. Nếu trục trặc

| Hiện tượng | Xử lý |
|---|---|
| Không thấy thông báo "Node phòng ban đã dừng" | Phiên A phải là Ban Giám đốc; chờ tối đa 30 giây (mất nhịp tim). Xem tab Giám sát hệ thống |
| Bật lại sau 1 phút vẫn chưa HOẠT ĐỘNG | Kiểm `docker service ls --filter name=dms-sales_dept` đủ 1/1 mỗi dòng; chạy kiểm sẵn sàng |
| Giao diện báo "Phiên đăng nhập đã hết hạn" | Đăng nhập lại (phiên có hạn 8 giờ) |
