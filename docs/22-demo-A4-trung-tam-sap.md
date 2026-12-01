# 22. Demo A4: Trung tâm sập, các phòng vẫn tự làm việc; bật lại thì tự đồng bộ bù, không mất gì

**Thông điệp:** bài toán "đồng bộ dữ liệu giữa phòng ban và trung tâm". Mỗi phòng tự trị: CSDL trung tâm ngừng hẳn thì các phòng vẫn tạo, xem, tìm tài liệu của mình. Việc cần trung tâm (gửi và duyệt đơn xin quyền liên phòng) báo rõ "tạm ngừng, thử lại sau", không treo; quyền đã được cấp vẫn dùng được vì sổ chia sẻ nằm ở node của phòng sở hữu tài liệu. Trung tâm bật lại thì mọi thay đổi phát sinh trong lúc sập **tự đổ về trung tâm**, không sót sự kiện nào.

**Tính chất phân tán thể hiện:** tự trị của từng nút, nhất quán sau cùng (eventual consistency) qua hàng đợi sự kiện (CDC: Debezium và Kafka), suy giảm có kiểm soát.

**Là sự cố thật:** cả 3 bản CSDL trung tâm (ở 3 máy) bị dừng hẳn.

**Thời lượng:** khoảng 6 phút.

---

## 1. Phân vai và màn hình

| Người | Ở đâu | Việc |
|---|---|---|
| Người kỹ thuật | Máy 1, cửa sổ lệnh | Tắt và bật CSDL trung tâm |
| Người trình bày | Máy 1, trình duyệt | Thao tác giao diện, nói |

Phiên đăng nhập (mỗi phiên một trình duyệt hoặc cửa sổ ẩn danh riêng):
- **A:** Ban Giám đốc, tab **Giám sát hệ thống** (bảng các phòng, cột **Tài liệu**) và tab **Theo dõi chuyển đổi**.
- **B:** Trưởng Phòng Nhân sự.
- **C:** Trưởng Phòng Kế toán.

## 2. Chuẩn bị

1. Cả 3 máy bật, chạy kiểm sẵn sàng và thấy "SẴN SÀNG DEMO":
   ```
   bash scripts/swarm/45-san-sang-demo.sh
   ```
2. Phiên A, tab **Giám sát hệ thống**: **ghi lại số ở cột Tài liệu của phòng Nhân sự (HR)**. Đây là số tài liệu HR mà trung tâm đang biết.

## 2b. Hai chỗ hiện số tài liệu (dễ nhầm)

| Chỗ | Đọc từ đâu | Khi trung tâm tắt |
|---|---|---|
| **Kho hồ sơ phòng ban** của Trưởng phòng Nhân sự (ô "Tài liệu của phòng") | CSDL của chính phòng | **Tăng ngay** khi tạo hồ sơ: phòng tự trị |
| Cột **Tài liệu** ở **Giám sát hệ thống** (Ban Giám đốc) | Chỉ mục trung tâm | Trống trong lúc trung tâm tắt; **chỉ tăng sau khi đồng bộ bù** |

Cảnh A4 chứng minh ở chỗ: sau khi bật trung tâm, số ở Giám sát **bằng** số ở Kho hồ sơ phòng.

## 3. Các bước

| Bước | Ai | Thao tác | Người xem thấy | Câu nói gợi ý |
|---|---|---|---|---|
| 1 | Người trình bày | Phiên A: chỉ cột **Tài liệu** của HR | Ví dụ 60 | "Mỗi phòng có CSDL riêng. Mỗi thay đổi ở phòng được đẩy lên trung tâm qua hàng đợi sự kiện, để tìm kiếm toàn công ty và Ban Giám đốc tổng hợp." |
| 2 | Người kỹ thuật | **Tắt CSDL trung tâm** (lệnh ở mục 4) | Phiên A, tab Theo dõi chuyển đổi: dòng **CSDL Trung tâm** cả 3 máy "Không trả lời", không có bản chính | "Giờ tắt cả 3 bản CSDL trung tâm ở 3 máy. Trung tâm sập hoàn toàn." |
| 3 | Người trình bày | Phiên B (Trưởng phòng Nhân sự): tải lên 3 hồ sơ, ví dụ "Quyết định tuyển dụng 01", "02", "03" | Cả 3 tạo thành công, hiện trong kho của phòng | "Phòng Nhân sự vẫn làm việc bình thường. Phòng tự trị, không cần trung tâm để lưu hồ sơ của mình." |
| 4 | Người trình bày | Phiên B: xem danh sách, mở một hồ sơ cũ | Được | |
| 5 | Người trình bày | Phiên C (Trưởng phòng Kế toán): Trung tâm phê duyệt → **Xin quyền tài liệu phòng khác** | Báo ngay lỗi rõ ràng: **trung tâm đang tạm ngừng, thử lại sau** (không treo) | "Đơn xin quyền liên phòng được quản lý ở trung tâm nên báo tạm ngừng ngay, nói rõ lý do, không để người dùng chờ vô hạn. Còn quyền đã được cấp thì vẫn dùng được, vì sổ chia sẻ nằm ở máy chủ của phòng sở hữu tài liệu." |
| 6 | Người kỹ thuật | **Bật lại CSDL trung tâm** (mục 4) | Sau 10–30 giây: tab Theo dõi chuyển đổi có lại bản chính trung tâm | "Bật lại trung tâm." |
| 7 | Mọi người | Phiên A, tab **Giám sát hệ thống**, chờ vài giây rồi bấm Làm mới | Cột **Tài liệu** của HR **tăng thêm 3** so với số ghi ở chuẩn bị | "3 hồ sơ tạo lúc trung tâm sập đã tự đổ về. Sự kiện được giữ trong hàng đợi trong lúc trung tâm vắng mặt, không mất cái nào, không ai phải nhập lại." |
| 8 | Người trình bày | Phiên C: gửi lại yêu cầu xin quyền | Lần này gửi được | "Mọi chức năng đã trở lại." |
| 9 | Người trình bày | Phiên B: xóa 3 hồ sơ thử | | Dọn lại sau demo |

## 4. Lệnh tắt và bật (máy 1, trong Ubuntu, thư mục dự án)

Tắt cả 3 bản CSDL trung tâm:
```
docker service scale -d dms_central-pg-1=0 dms_central-pg-2=0 dms_central-pg-3=0
```
Bật lại:
```
docker service scale -d dms_central-pg-1=1 dms_central-pg-2=1 dms_central-pg-3=1
```
Sau khi bật, các bản tự bầu lại bản chính; bộ trả về (failback) đưa bản chính về máy ưu tiên khi ổn định. Có thể một bản sao cần dựng lại; bộ trả về tự làm sau 2 phút.

## 5. Phương án tự động (kiểm trước giờ demo hoặc dự phòng)

```
bash scripts/swarm/55-kich-ban-nghiep-vu.sh trung-tam-sap
```
Lệnh tự làm: Ban Giám đốc ban hành một thông báo và đo thời gian tới phòng khác; tắt trung tâm; HR tạo 3 hồ sơ; kiểm HR vẫn xem được; kiểm xin quyền trả 503 nhanh; bật lại; đo thời gian 3 hồ sơ đồng bộ bù lên trung tâm; dọn dữ liệu thử.

**Đã đo (đủ 3 máy, 2026-11-30 và 2026-12-01):** 5/5 đạt; thông báo tới phòng khác sau 0,3–1 giây; xin quyền khi trung tâm sập trả 503 kèm thời gian thử lại sau 33–273 ms; đồng bộ bù 3/3 hồ sơ sau 0,5–13 giây kể từ khi trung tâm có bản chính trở lại.

## 6. Ý nghĩa để trả lời khi hỏi

- **Vì sao phòng vẫn làm việc khi trung tâm sập?** Hồ sơ và **sổ chia sẻ** (quyền đang có hiệu lực) lưu ở CSDL của chính phòng sở hữu tài liệu; node tự kiểm quyền mỗi lần xem hoặc tải, và trưởng phòng vẫn thu hồi được. Trung tâm giữ chỉ mục tìm kiếm dự phòng, **đơn xin quyền** (gửi, chờ duyệt, lịch sử duyệt) và số liệu tổng hợp. Khi duyệt, trung tâm ghi quyền vào sổ chia sẻ của node chủ tài liệu.
- **Đã được cấp quyền từ trước thì sao?** Vẫn xem và tải bình thường lúc trung tâm sập; chỉ việc gửi đơn mới và duyệt đơn đang chờ là tạm ngừng.
- **Vì sao không mất thay đổi?** Mỗi thay đổi được ghi vào bảng "outbox" của phòng **trong cùng giao dịch** với hồ sơ. Debezium đọc nhật ký CSDL của phòng và đẩy vào Kafka (3 nút, cần 2 xác nhận). Trung tâm sập thì sự kiện nằm chờ trong Kafka; trung tâm bật lại thì bộ chiếu đọc tiếp từ vị trí đã ghi nhận, áp dụng đúng một lần.
- **Tìm kiếm khi trung tâm sập thì sao?** Vẫn chạy: tìm kiếm hỏi thẳng máy chủ từng phòng; chỉ phần dự phòng khi một phòng sập là cần trung tâm.
- **Tab Giám sát hệ thống khi trung tâm sập?** Số liệu của tab này đọc từ trung tâm nên có thể trống hoặc báo lỗi trong lúc sập; đó là đúng, không phải hệ thống ngừng.

## 7. Nếu trục trặc

| Hiện tượng | Xử lý |
|---|---|
| Bật lại sau 1 phút vẫn chưa có bản chính trung tâm | Chạy `bash scripts/swarm/45-san-sang-demo.sh`; bộ trả về tự dựng lại bản sao đứng sau 2 phút |
| Giám sát hệ thống chỉ hiện một phòng hoặc trống ngay sau khi bật trung tâm | Trung tâm vừa lên, chưa đọc xong: bấm Làm mới sau 10–20 giây |
| Cột Tài liệu chưa tăng sau 1 phút | Chờ thêm 2 phút: nếu đường đồng bộ của phòng bị kẹt, bộ canh connector tự sửa và phát lại tài liệu (xem `docs/19` mục 5). Có thể kiểm bằng phương án tự động ở mục 5 |
| Giao diện báo "Phiên đăng nhập đã hết hạn" | Đăng nhập lại (phiên có hạn 8 giờ) |

## Phụ lục: cho người xem thấy hai vai trò thấy khác nhau rồi hội tụ (thêm ngày 2026-12-01)

Ban Giám đốc có ô **"Kho đang xem"** ở đầu Kho hồ sơ:
- **Phòng HR (trực tiếp máy chủ phòng):** đọc thẳng máy chủ của phòng, như nhân viên phòng.
- **Phòng … theo trung tâm:** đọc CSDL trung tâm, tức dữ liệu đã đồng bộ.

Cách dùng trong A4:
1. Trước khi tắt trung tâm: cửa sổ ẩn danh đăng nhập **Nhân viên Phòng Nhân sự** (Kho hồ sơ); cửa sổ Ban Giám đốc chọn **"Phòng Nhân sự (HR) theo trung tâm"**. Hai bên cùng số tài liệu.
2. Trung tâm tắt, trưởng phòng hoặc nhân viên HR tạo hồ sơ mới: **nhân viên HR thấy ngay**; màn Ban Giám đốc hiện dải vàng **"CSDL trung tâm tạm ngừng từ …"** và giữ số cũ.
3. Trung tâm bật lại: trong vài giây màn Ban Giám đốc **tự có hồ sơ mới** (tự đọc lại mỗi 5 giây), số tài liệu hai bên bằng nhau.

Câu nói: "Phòng tự trị nên vẫn làm việc; trung tâm chỉ thấy khi đã đồng bộ. Trung tâm sống lại thì tự đồng bộ bù, hai bên hội tụ, không mất gì."

Đo ngày 2026-12-01: trước sự cố 17 = 17; trung tâm tắt thì màn Ban Giám đốc trả "tạm ngừng" trong khi nhân viên HR thấy hồ sơ mới; bật lại thì màn Ban Giám đốc có hồ sơ mới sau 5 giây.
