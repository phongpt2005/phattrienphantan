# 18. Demo 4 cảnh tiêu biểu (thao tác trên giao diện)

Tài liệu này để **trình bày**, không đi vào kỹ thuật. Mỗi cảnh trả lời một bài toán nhóm đặt ra từ đầu và cho thấy một tính chất của hệ phân tán. Kịch bản đầy đủ và các ca kỹ thuật khác: `docs/17`.

| # | Cảnh | Bài toán gốc | Tính chất phân tán thể hiện |
|---|---|---|---|
| 1 | Tắt hẳn một máy, mọi người vẫn làm việc | Điểm lỗi đơn lẻ, sập toàn hệ thống | **Chịu lỗi, trong suốt, tự phục hồi** |
| 2 | Tìm một lần thấy tài liệu của mọi phòng, chỉ thấy phần được phép | Tìm kiếm hợp nhất | **Dữ liệu phân tán nhưng truy cập thống nhất, có kiểm soát** |
| 3 | Ban Giám đốc ban hành, cả công ty thấy ngay | Đồng bộ phòng ban và trung tâm | **Nhất quán, đồng bộ giữa các nút** |
| 4 | Phòng Marketing gia nhập mà không ai bị gián đoạn | Khó mở rộng | **Mở rộng theo chiều ngang** |

Thứ tự đề xuất: **3 → 2 → 4 → 1** (cảnh tắt máy để cuối vì là cao trào và cần chờ máy bật lại).

---

## Chuẩn bị (trước giờ demo khoảng 15 phút)

1. Bật cả 3 máy, mở Ubuntu trên từng máy. Người phụ trách kỹ thuật chạy kiểm tra sẵn sàng một lần và thấy **"SẴN SÀNG DEMO"** (`docs/17`, phần chuẩn bị nhanh). Đây là lệnh duy nhất, chạy trước giờ demo; lúc trình bày chỉ thao tác trên giao diện.
2. Máy chiếu (máy 1) mở giao diện hệ thống trong **1 cửa sổ thường và 1 cửa sổ ẩn danh** (hoặc hai trình duyệt khác nhau). Hai cửa sổ thường dùng chung một phiên đăng nhập: đăng nhập tài khoản thứ hai sẽ thay tài khoản thứ nhất. Nhấn **Ctrl+F5** một lần để chắc chắn đang dùng bản giao diện mới nhất.
3. Máy 3 cũng mở sẵn giao diện (dùng ở cảnh 1).
4. Tài khoản dùng: bấm nút đăng nhập nhanh ở màn đăng nhập ("Nhân viên Phòng …", "Trưởng Phòng …", "Ban Giám đốc điều hành").
5. Mở **Theo dõi chuyển đổi** bằng tài khoản Ban Giám đốc: dòng trên cùng phải là trạng thái bình thường và cả 3 máy đủ thành viên. Nếu một máy đang bật mà hiện nhiều thành phần "Không trả lời" thì báo người kỹ thuật trước khi bắt đầu (đã gặp: một bản dịch vụ tìm kiếm giữ kết nối cũ sau khi máy 2-1 chập chờn; khởi động lại bản đó là hết).

---

## Cảnh 3. Ban Giám đốc ban hành, cả công ty thấy ngay (khoảng 3 phút)

**Nói mở đầu:** "Mỗi phòng có máy chủ riêng, dữ liệu riêng. Vậy làm sao thông báo chung đến được mọi phòng? Hệ thống tự đồng bộ từ phòng lên trung tâm."

| Bước | Ai | Làm gì | Người xem thấy |
|---|---|---|---|
| 1 | Cửa sổ A: **Ban Giám đốc** (`admin`, phòng Nhân sự) | Kho hồ sơ phòng ban → Tải lên → đặt tên, ví dụ "Thông báo nghỉ Tết 2027", **Phạm vi: Toàn doanh nghiệp** → Tải lên | Tài liệu xuất hiện với nhãn TOÀN DOANH NGHIỆP |
| 2 | Cửa sổ B: **Nhân viên Kế toán** | Tra cứu toàn doanh nghiệp → gõ "nghỉ Tết" | Thấy ngay thông báo, ghi rõ của phòng Nhân sự, nhãn CHỈ XEM - DLP (phòng khác xem được, muốn tải về phải được cấp). Chỉ cho người xem dòng **Node HR … ms, ACC … ms, SALES … ms, MKT … ms**: một lần tìm đã hỏi song song máy chủ của cả 4 phòng |
| 3 | Cửa sổ B | Kho hồ sơ phòng ban → Tải lên | Ô phạm vi cố định "Nội bộ phòng ban (mặc định)": chỉ Ban Giám đốc được ban hành toàn công ty |

**Nói kết:** "Thông báo được tạo ở máy chủ phòng Nhân sự nhưng nhân viên Kế toán thấy gần như ngay lập tức. Đo thực tế khoảng 0,3 giây."

**Số đo đã có:** thông báo tới phòng khác sau 291–311 ms. Khi trung tâm sập, phòng vẫn làm việc; trung tâm bật lại thì phần tạo trong lúc sập được đồng bộ bù, không mất (đo bằng lệnh, xem `docs/17`).

---

## Cảnh 2. Tìm một lần, thấy tài liệu mọi phòng, nhưng chỉ phần được phép (khoảng 6 phút)

**Nói mở đầu:** "Tài liệu nằm rải ở máy chủ của từng phòng. Người dùng chỉ cần một ô tìm kiếm. Nhưng tài liệu nội bộ phòng khác thì phải xin, và phòng chủ quản quyết định."

| Bước | Ai | Làm gì | Người xem thấy |
|---|---|---|---|
| 1 | **Nhân viên Kế toán** | Tra cứu → gõ "quy chế làm việc" | Thấy thông báo Toàn doanh nghiệp của Ban Giám đốc |
| 2 | Nhân viên Kế toán | Tra cứu → gõ "hợp đồng lao động" | **0 kết quả**, màn hình giải thích: tài liệu phòng khác chỉ hiện khi công khai hoặc đã được chia sẻ. Thanh bên của nhân viên không có Trung tâm phê duyệt |
| 3 | **Trưởng phòng Kế toán** | Trung tâm phê duyệt → **Xin quyền tài liệu phòng khác** → ô "Tài liệu muốn xin xem" chọn "[HR] Hop dong lao dong 2026 - mau chuan" (danh sách có cả tài liệu nội bộ của phòng khác, chỉ hiện tên) → Mức quyền "Xem và tải tệp về máy" → lý do "tính lương tháng 12" → Gửi yêu cầu | Tab "Yêu cầu đã gửi": dòng mới **Chờ duyệt**. Kiểm lại đúng tên tài liệu trước khi gửi |
| 4 | **Trưởng phòng Nhân sự** | Trung tâm phê duyệt → tab "Yêu cầu đến" → ở dòng hợp đồng, cột Mức quyền cấp đổi sang **Chỉ xem (DLP)** → Duyệt | Trưởng phòng quyết định mức quyền, có thể thấp hơn mức được xin; tab "Đang chia sẻ" tăng lên 1 |
| 5 | Nhân viên Kế toán | Tra cứu lại "hợp đồng lao động" | Thấy hợp đồng, nhãn **ĐƯỢC CHIA SẺ** và **CHỈ XEM - DLP**, nút Tải về bị khóa |
| 6 | Trưởng phòng Nhân sự | Trung tâm phê duyệt → tab **Đang chia sẻ** → **Thu hồi** → đồng ý ở hộp xác nhận | "Đang chia sẻ" về 0 |
| 7 | Nhân viên Kế toán | Tra cứu lại | Hợp đồng biến mất khỏi kết quả ngay |

**Nói kết:** "Tìm kiếm đi qua máy chủ của mọi phòng nhưng người dùng chỉ thấy một danh sách. Quyền do phòng sở hữu tài liệu quyết định, thu hồi là có hiệu lực ngay."

**Số đo đã có:** sau khi thu hồi, lần tải tiếp theo đã bị chặn (dưới 1,4 s tính từ lúc bấm), tìm kiếm thôi hiện sau dưới 1,6 s. Khi 45 nhân viên của 3 phòng cùng tìm, mở tài liệu trong 1 phút: khoảng 3.000–3.900 thao tác, không lỗi, 95% lượt tìm xong dưới 0,6 s.

---

## Cảnh 4. Phòng Marketing gia nhập mà không ai bị gián đoạn (khoảng 3 phút)

**Nói mở đầu:** "Công ty mở phòng mới. Hệ thống tập trung thường phải dừng để nâng cấp. Ở đây thêm phòng là thêm một nút, các phòng khác không biết gì."

Phòng Marketing đã được thêm vào cụm trước buổi demo bằng một lệnh, đúng như khi công ty mở phòng thật. Đo lúc thêm: sẵn sàng sau 32 giây, nhân viên Nhân sự đang làm việc không gặp lỗi nào, không thành phần nào của phòng cũ bị khởi động lại.

| Bước | Ai | Làm gì | Người xem thấy |
|---|---|---|---|
| 1 | Màn đăng nhập | Mở danh sách phòng ban | Có **Phòng Marketing** cạnh các phòng cũ, không ai phải sửa danh sách |
| 2 | **Trưởng phòng Marketing** | Đăng nhập → tải lên "Kế hoạch chiến dịch quý 1", phạm vi Nội bộ phòng ban | Tạo thành công |
| 3 | **Ban Giám đốc** (chọn phòng Marketing khi đăng nhập) | Tải lên "Bộ nhận diện thương hiệu", phạm vi **Toàn doanh nghiệp** | |
| 4 | **Nhân viên Kế toán** | Tra cứu "nhận diện thương hiệu", rồi "kế hoạch chiến dịch" | Thấy tài liệu Toàn doanh nghiệp của phòng mới; **không** thấy tài liệu nội bộ của phòng mới |
| 5 | Ban Giám đốc | Giám sát hệ thống | Bảng các phòng có **Phòng Marketing: HOẠT ĐỘNG**, nhịp tim vài giây trước. (Tab Theo dõi chuyển đổi chưa có dòng cho phòng Marketing, nên không dùng tab đó ở cảnh này) |

**Nói kết:** "Phòng mới tự có trong đăng nhập, tìm kiếm, giám sát; áp đúng quy tắc phân quyền như các phòng cũ."

---

## Cảnh 1. Tắt hẳn một máy, mọi người vẫn làm việc (khoảng 8 phút, cao trào)

> **Hướng dẫn đầy đủ, cập nhật sau lần chạy thật ngày 2026-12-01: `docs/19-demo-A1-tat-mot-may.md`.** Phần dưới đây là bản tóm tắt cũ.

**Nói mở đầu:** "Hệ thống chạy trên 3 máy ở 3 nơi. Mỗi phòng ghi chính trên một máy và có bản sao ở hai máy kia. Giờ chúng tôi tắt hẳn máy 3, nơi phòng Kinh doanh đang ghi."

**Điều kiện:** cả 3 máy đang bật và đã "SẴN SÀNG DEMO"; Theo dõi chuyển đổi đang báo bình thường, đủ thành viên ở cả 3 máy. Không tắt máy 1 (máy chiếu). Máy 2-1 chạy máy ảo trên một máy yếu và từng chập chờn vài phút rồi tự hồi: nếu nó chập chờn ngay trước cảnh này, chờ màn hình báo bình thường trở lại rồi mới tắt máy 3.

| Bước | Ai | Làm gì | Người xem thấy |
|---|---|---|---|
| 1 | **Ban Giám đốc** (máy 1) | Mở **Theo dõi chuyển đổi** | Bảng "Vai trò theo máy": phòng Kinh doanh **CHÍNH** ở máy 3; mỗi phòng có bản sao ở máy khác |
| 2 | **Người giữ máy 3** | Tắt nguồn máy (hoặc rút mạng) | |
| 3 | Mọi người | Nhìn màn hình máy 1 trong 20–40 giây | Máy 3 chuyển sang mất liên lạc; **CHÍNH** của phòng Kinh doanh chuyển sang máy khác; Nhân sự, Kế toán không đổi |
| 4 | Người trình bày (máy 1) | Đăng nhập **Nhân viên Kinh doanh** → tạo một hồ sơ, tra cứu, mở tài liệu cũ | Mọi thao tác đều được, như chưa có gì xảy ra |
| 5 | Cùng lúc, cửa sổ khác | **Nhân viên Nhân sự** làm việc bình thường | Không bị ảnh hưởng |
| 6 | Người giữ máy 3 | Bật lại máy, mở Ubuntu | Sau 1–2 phút máy 3 vào lại, các bản trên máy 3 chép bù phần đã thay đổi |
| 7 | Mọi người | Chờ thêm khoảng 1–2 phút | Hệ thống **tự** trả CHÍNH của phòng Kinh doanh về máy 3, không ai gõ lệnh |

**Nói kết:** "Mất trọn một máy mà người dùng vẫn làm việc, không mất dữ liệu đã lưu, vì mỗi lần ghi đã có bản sao ở máy khác xác nhận. Máy quay lại thì hệ thống tự đưa mọi thứ về như cũ."

**Lưu ý khi trình bày:**
- Ai đang dùng giao diện trên chính máy 3 thì chuyển sang máy khác: ba máy ở ba nơi nên chưa có một địa chỉ chung (trong cùng mạng LAN thì có).
- Số đo đã có (bố trí mọi bản chính ở máy 3): tắt máy 3, cả 4 cơ sở dữ liệu có bản chính mới sau 18 giây; bật lại, tự trả về sau 100 giây. Với bố trí theo phòng hiện tại, tắt máy 3 chỉ phòng Kinh doanh đổi bản chính.

---

## Nếu trục trặc trong lúc demo

| Hiện tượng | Xử lý |
|---|---|
| Đăng nhập báo lỗi máy chủ | Kiểm 3 máy còn bật; nếu 2 máy cùng tắt thì cụm dừng có chủ đích (không đủ đa số), bật lại một máy |
| Cảnh 1: máy 3 bật lại nhưng không thấy vào lại sau 3 phút | Kiểm Ubuntu trên máy 3 đã mở và có mạng; vẫn không được thì chuyển sang cảnh khác, người kỹ thuật xử lý sau |
| Tìm kiếm chưa thấy tài liệu vừa tạo | Chờ 1–2 giây rồi tìm lại |
| Tải lên báo "máy chủ đang nhận nhiều tệp" | Giao diện tự tải lại sau 2 giây, không tạo bản trùng |

## Đã chạy thử trên giao diện thật (2026-12-01)

Cảnh 3, cảnh 2 (xin quyền, duyệt CHỈ XEM, thu hồi), màn đăng nhập và Giám sát hệ thống của cảnh 4, tab Theo dõi chuyển đổi của cảnh 1 đều đã bấm thử trên giao diện thật và chạy đúng như bảng trên. Việc tắt hẳn máy 3 ở cảnh 1 chưa chạy thử trong lượt này (cần người giữ máy 3), đã đo trước bằng kịch bản. Hai lỗi lộ ra khi chạy thử đã sửa: ô chọn tài liệu khi xin quyền luôn bật về tài liệu đầu tiên (giao diện); một bản dịch vụ tìm kiếm báo sai trạng thái máy 2-1 sau khi máy đó chập chờn (khởi động lại bản đó; sửa lâu dài còn để sau).

## Những gì không nên demo trực tiếp (nói bằng số đo)

- **Nhiều người cùng tải tệp nặng** (P1): trên Internet giữa 3 nhà, đường mạng là giới hạn; lần đo gần nhất chưa đạt (xem `docs/17`). Nếu được hỏi: hệ thống không tạo trùng và phòng khác không gặp lỗi, nhưng chậm đi.
- **Tự thêm bớt máy chủ khi đông** (B2): cần công cụ giả lập 36 người; đã đo đạt (3 → 6 → 3 bản, không lỗi). Có thể trình bày bằng kết quả đo.
