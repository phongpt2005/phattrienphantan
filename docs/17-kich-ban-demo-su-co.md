# Kịch bản demo sự cố trên cụm 3 máy

**Trạng thái:** script đã viết và đã chạy được phần không cần đủ 3 máy. Các ca sự cố **chưa chạy trên đủ 3 máy**, nên chưa có số đo RTO/RPO trên cụm. Số đo sẽ được ghi vào mục 5 sau buổi chạy thật.

Mục tiêu (từ `13-de-xuat-trien-khai-3-may.md`): **mất trọn một máy bất kỳ, hệ thống vẫn ghi được, không mất dữ liệu đã xác nhận, tự hồi phục khi máy quay lại.** Mỗi ca dưới đây gây một sự cố thật rồi đo kết quả, không dựa vào lời khẳng định.

## 1. Điều kiện trước buổi demo

| # | Việc | Lệnh (chạy trên máy 1) | Đạt khi |
|---|---|---|---|
| 1 | Ba máy nối thẳng với nhau (cùng mạng LAN, Tailscale nối trực tiếp, hoặc qua trạm chuyển tiếp riêng theo `docs/16b`) | `tailscale ping <máy>` | Không có dòng "via DERP", thời gian dưới 150 ms. Nếu đi vòng qua máy chuyển tiếp thì CSDL đồng bộ, etcd và Kafka đều chậm theo, và số đo RTO không còn ý nghĩa (xem mục 6) |
| 2 | Ba máy đều là manager của Swarm | `docker node promote <máy 2> <máy 3>` | `docker node ls`: ba dòng Leader/Reachable. Nếu chỉ máy 1 là manager thì mất máy 1 làm Swarm không xếp lại được container (các cụm CSDL, Redis, Kafka vẫn tự chuyển vì không phụ thuộc Swarm) |
| 3 | Kho tệp đã khởi tạo, mỗi phòng có bucket | `bash scripts/swarm/31-deploy-department.sh HR` (lặp cho ACC, SALES) | Bước 1 in tên bucket, không còn "CHƯA". MinIO chỉ định dạng ổ lần đầu khi thấy đủ 3 máy |
| 4 | Máy chính của từng CSDL ở máy ưu tiên | `bash scripts/swarm/40-rebalance.sh` | Trung tâm ở máy 1, HR và ACC ở máy 2, SALES ở máy 3 |
| 5 | Có bản sao lưu đã khôi phục thử | `bash scripts/swarm/60-backup.sh` rồi `61-restore-test.sh` | Mọi bảng khớp số dòng |
| 6 | Mở màn hình theo dõi | Tab "Theo dõi chuyển đổi" (Ban Giám đốc) và Grafana "DMS - Chuyển đổi" (`open-monitoring.sh`) | Thấy đủ 3 máy, mỗi CSDL một máy chính |

## 2. Bảng tính chất, cơ chế và ca chứng minh

Ca tự động: `bash scripts/swarm/50-demo-su-co.sh <ca>`. Mỗi ca in ĐẠT / KHÔNG ĐẠT kèm số đo, và luôn bật lại thành phần đã tắt, kể cả khi lỗi.

| Bài toán | Cơ chế đã làm | Ca | Thấy trên màn hình | Tiêu chí đạt |
|---|---|---|---|---|
| Máy chính CSDL trung tâm chết | Patroni 3 node, etcd 3 nút, commit theo quorum (chờ 1 trong 2 bản sao) | `csdl-trung-tam` | Vai "chính" chuyển sang máy khác; máy cũ quay lại làm bản sao | RTO ≤ 30 giây; **không mất dòng nào đã xác nhận ghi** (đối chiếu từng dòng); không có hai máy chính |
| Máy chính CSDL của một phòng chết | Như trên, mỗi phòng một cụm riêng, có slot CDC | `csdl-phong hr` | Như trên, chỉ phòng đó đổi | Như trên; các phòng khác không bị ảnh hưởng |
| Bộ đồng thuận mất một nút | etcd 3 nút, còn đa số 2/3 | `etcd` | etcd 2/3, máy chính CSDL không đổi | 0 lần ghi lỗi |
| Hai máy chính cùng lúc (split-brain) | Khóa máy chính có thời hạn trong etcd; máy chính mất liên lạc với etcd tự hạ vai; `failsafe_mode` | `csdl-*` (bước máy cũ quay lại) và `may` (đứt mạng) | Máy cũ quay lại là bản sao | Không lúc nào có hai node trả lời là máy chính |
| Redis chết (thu hồi token, bộ nhớ đệm) | 3 Redis + 3 Sentinel, cần 2 Sentinel đồng ý | `redis` | Bản chính Redis đổi | Có bản chính mới; hệ thống vẫn trả lời; bản cũ quay lại làm bản sao |
| Kafka mất một broker | 3 broker, RF 3, `min.insync.replicas=2`, `acks=all`, rack theo máy | `kafka` | Kafka 2/3 | Gửi và đọc lại đủ 50/50 tin; connector CDC không FAILED |
| Debezium chết | 3 worker cùng nhóm, offset lưu ở Kafka, watchdog khởi động lại task FAILED | `debezium` | Connector chuyển worker | Connector RUNNING trên worker khác |
| Một bản dịch vụ chết (tìm kiếm, node phòng ban) | Mỗi dịch vụ 3 bản ở 3 máy; gateway thử bản khác khi lỗi (`proxy_next_upstream`) | `tim-kiem`, `node-phong` | Số bản giảm rồi hồi phục | Người dùng không thấy lỗi, hoặc lỗi chỉ trong vài giây |
| Kho tệp mất một máy | MinIO 3 máy × 2 ổ, erasure code | `kho-tep` | Kho tệp 4/6 ổ | Đọc tệp cũ đúng SHA-256; ghi được tệp mới |
| Cổng vào chết | Gateway trên cả 3 máy; địa chỉ ảo LAN (keepalived) chỉ nằm ở máy có gateway sống | `may` (tắt máy giữ địa chỉ) | Địa chỉ ảo chuyển máy | Client không đổi địa chỉ |
| **Mất trọn một máy** | Tổng hợp mọi cơ chế trên | `may` (làm tay: tắt nguồn hoặc `sudo tailscale down`) | Máy "mất liên lạc"; các thành phần chuyển sang 2 máy còn lại; bật lại thì tự vào làm bản sao | Hệ thống vẫn đăng nhập, tìm kiếm, tải tệp được |
| Mất dữ liệu, xóa nhầm | Sao lưu mã hóa ra ngoài máy, khôi phục thử vào CSDL tạm | `60-backup.sh`, `61-restore-test.sh` | | Số dòng từng bảng khớp manifest |

Các tính chất của bản một máy vẫn giữ trên cụm, vì cùng image và cùng mã nguồn: phân quyền 3 cấp, chia sẻ liên phòng qua phê duyệt, chống ghi trùng (khóa idempotency), thu hồi token, kiểm toàn vẹn SHA-256, CDC và tìm kiếm liên phòng, thêm phòng mới không sửa phòng cũ (`31-deploy-department.sh MKT "Phòng Marketing"`).

## 3. Trình tự demo gợi ý (khoảng 30 phút)

1. Hiện trạng: tab theo dõi, `ctool status` qua `40-rebalance.sh --dry-run`. Đăng nhập 3 vai, tải một tệp, tìm kiếm liên phòng.
2. `50-demo-su-co.sh csdl-trung-tam`: chỉ vào tab theo dõi lúc máy chính đổi, đọc dòng RTO và "mất dòng = 0".
3. `redis`, `kafka`, `debezium`: mỗi ca khoảng 1–2 phút.
4. `tim-kiem`: thao tác trên giao diện trong lúc ca chạy, người dùng không thấy lỗi.
5. Cao trào, ca `may`: tắt hẳn máy 2 (đang giữ máy chính HR, ACC). Vẫn đăng nhập, tìm kiếm, tải tệp được. Bật lại, chạy `40-rebalance.sh`.
6. Kết: `60-backup.sh` và `61-restore-test.sh`.

Muốn chạy tất cả ca tự động liền một lượt: `50-demo-su-co.sh tat-ca`, khoảng 20 phút.

## 4. Cách đo (để kết quả trung thực)

- **RTO:** một tiến trình ghi liên tục qua HAProxy của cụm CSDL, khoảng 3 lần mỗi giây, mỗi lần là một giao dịch đã commit. RTO là khoảng từ lần ghi lỗi đầu tiên tới lần ghi được trở lại. Nếu không có lần ghi nào lỗi thì ca không được tính là đạt về RTO.
- **RPO:** sau sự cố, đọc lại bảng trên máy chính mới và đối chiếu **từng dòng đã nhận xác nhận**. Mất từ một dòng trở lên là không đạt.
- **Sự cố mô phỏng:** tắt service của thành phần (`docker service scale ...=0`). Thành phần đó dừng hẳn như tiến trình chết, và Swarm không tự bật lại cho tới khi ca bật lại. Ca `may` mới là mất máy thật.

## 5. Kết quả

Chưa chạy trên đủ 3 máy. Ghi số đo vào đây sau buổi chạy, kèm ngày và kết quả từng ca.

## 6. Rủi ro và khoảng trống đã biết

| Rủi ro | Ảnh hưởng | Xử lý |
|---|---|---|
| Các máy đi vòng qua máy chuyển tiếp của Tailscale (NAT hai đầu không nối thẳng được) | Đo được trong lúc dựng cụm: khoảng 0,5 giây mỗi lượt đi về và vài chục KB/s; một nửa kết nối CSDL hết thời gian chờ | Trạm chuyển tiếp riêng (Peer Relay) trên máy chủ ảo, xem `docs/16b-tram-chuyen-tiep.md`; hoặc demo trên cùng mạng LAN. `50-demo-su-co.sh` tự kiểm và từ chối chạy khi mạng đi vòng hoặc chậm hơn 150 ms |
| MinIO lần đầu cần đủ 3 máy để định dạng ổ | Chưa có kho tệp khi thiếu máy lúc dựng | Phòng ban vẫn chạy (bỏ qua bucket), chạy lại `31-deploy-department.sh` khi đủ máy. Sau khi đã định dạng, mất 1 máy vẫn đọc ghi được |
| Chỉ máy 1 là manager khi dựng qua Internet | Mất máy 1 thì Swarm không xếp lại container | Promote máy 2, 3 khi cùng LAN (mục 1, bước 2) |
| Image MinIO công khai đã ngừng phát hành | Không kéo được bản chính thức | Dùng bản đóng gói Chainguard (cùng mã nguồn), build lại và lưu trong kho nội bộ của cụm (`dms/minio:1.0`) |
| Watchdog phần cứng cho Patroni đang tắt | Rào chắn ghi hai nơi chỉ dựa vào khóa etcd và failsafe | Giữ như bản một máy; có thể bật softdog trên máy Linux thật |
| Dữ liệu của bản một máy chưa chuyển sang cụm | Cụm đang chạy với dữ liệu mới khởi tạo | Cần một khoảng thời gian dừng cụm để đọc dữ liệu cũ. Chờ nhóm chốt |
| Tải nhiều người dùng chưa có ca riêng trên cụm | Chưa có số đo thông lượng khi mất một máy | Bổ sung sau khi có số đo cơ bản |
