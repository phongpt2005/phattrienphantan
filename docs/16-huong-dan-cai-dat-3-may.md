# Hướng dẫn cài đặt cụm 3 máy (cho cả nhóm)

Ba máy của ba thành viên được nối thành **một cụm Docker Swarm**. Mỗi thành phần của hệ thống có 3 bản, mỗi máy giữ một bản, nên tắt hẳn một máy bất kỳ thì hệ thống vẫn chạy.

- **Đang làm việc ở xa nhau:** ba máy nối qua **Tailscale** (mạng riêng ảo, miễn phí).
- **Lúc demo ngồi chung một Wi-Fi:** thêm một **địa chỉ ảo trên LAN**, client chỉ cần nhớ địa chỉ đó.

Quy ước trong tài liệu:
- **Máy 1** là máy của người dựng cụm (giữ mã nguồn và build image).
- **Máy 2, Máy 3** là máy của hai bạn còn lại.

---

## 0. Yêu cầu mỗi máy

| Hạng mục | Tối thiểu | Nên có |
|---|---|---|
| RAM cấp cho máy ảo | 6 GB | 8 GB |
| Ổ trống cho máy ảo | 30 GB | 40 GB |
| CPU cấp cho máy ảo | 2 luồng | 4 luồng |
| Mạng | Có Internet (để cài và kéo image) | |

Kiểm nhanh trên Windows (mở PowerShell, dán lệnh, gửi kết quả cho người dựng cụm):

```powershell
$o=Get-CimInstance Win32_OperatingSystem; $c=Get-CimInstance Win32_Processor; "$($o.Caption) | RAM $([math]::Round($o.TotalVisibleMemorySize/1MB)) GB | CPU $($c.NumberOfLogicalProcessors) luồng | ổ trống $([math]::Round((Get-PSDrive C).Free/1GB)) GB"
```

---

## 1. Cài máy ảo Ubuntu (cả 3 người)

Docker Swarm cần Linux để nối nhiều máy ổn định (Docker Desktop trên Windows chạy Docker sau NAT, không nối cụm được). Mỗi người cài một máy ảo Ubuntu.

1. Tải và cài **VirtualBox**: https://www.virtualbox.org/wiki/Downloads (bản Windows hosts).
2. Tải **Ubuntu Server 24.04 LTS** (tệp `.iso`): https://ubuntu.com/download/server
3. Trong VirtualBox, bấm **New**:
   - Name `dms-may-1` (người 2 đặt `dms-may-2`, người 3 đặt `dms-may-3`), chọn tệp iso vừa tải, tích **Skip Unattended Installation**.
   - RAM 8192 MB (tối thiểu 6144), CPU 4 (tối thiểu 2), ổ 40 GB.
4. Trước khi bật máy ảo: **Settings → Network → Adapter 1 → Attached to: Bridged Adapter**, chọn card Wi-Fi hoặc card mạng đang dùng. Chế độ này cho máy ảo một địa chỉ thật trong mạng LAN, cần cho buổi demo.
5. Bật máy ảo, cài Ubuntu theo mặc định:
   - Đặt tên máy `dms-may-1`, `dms-may-2` hoặc `dms-may-3`.
   - Tạo tài khoản, và **tích chọn Install OpenSSH server**.
6. Cài xong, đăng nhập, rồi cài git và tải mã nguồn:

```bash
sudo apt update && sudo apt install -y git curl
git clone -b nghiem-thu https://github.com/phongpt2005/phattrienphantan.git dms
cd dms
```

> Mẹo: dùng SSH từ Windows (`ssh <tài-khoản>@<địa-chỉ-máy-ảo>`) để dán lệnh dễ hơn gõ trong cửa sổ VirtualBox. Địa chỉ máy ảo xem bằng lệnh `ip -4 addr`.

---

## 2. Tạo khóa tham gia mạng riêng (Máy 1, làm một lần)

Ba máy nối với nhau qua **Tailscale**. Để hai bạn vào mạng mà không phải đăng nhập tài khoản của ai, tạo một **khóa tham gia**:

1. Vào https://login.tailscale.com và đăng nhập (ví dụ bằng Google). Đây là tài khoản của nhóm.
2. Mở https://login.tailscale.com/admin/settings/keys → **Generate auth key...**
3. Bật **Reusable** (dùng cho cả 3 máy), **Expiration** chọn 90 ngày, bật **Pre-approved** nếu có → **Generate key**.
4. Chép khóa (dạng `tskey-auth-...`). Khóa này là bí mật: không commit, không đăng công khai.

## 3. Chuẩn bị máy 1 và dựng cụm (Máy 1)

Trong thư mục `dms` của máy ảo, thay `tskey-auth-...` bằng khóa vừa tạo:

```bash
TS_AUTHKEY=tskey-auth-... bash scripts/swarm/00-prepare-node.sh
```

Script kiểm tra RAM và ổ đĩa, cài Docker và Tailscale, rồi mở cổng cho Swarm. **Đăng xuất rồi đăng nhập lại**, sau đó:

```bash
TS_AUTHKEY=tskey-auth-... bash scripts/swarm/10-init-cluster.sh
```

Script này:
- Tạo cụm, tạo mạng `dms-net`, gắn nhãn máy `m1`, chạy kho image nội bộ.
- **Sinh tệp `~/HUONG-DAN-MAY-2-3.md`**: chính là `docs/16a` nhưng đã điền sẵn khóa Tailscale và lệnh tham gia cụm (token và địa chỉ máy 1).

Gửi riêng tệp đó cho hai bạn (lấy về Windows bằng `scp <tài-khoản>@<địa-chỉ-máy-ảo>:HUONG-DAN-MAY-2-3.md .`). Không cần trao đổi gì thêm.

## 4. Máy 2 và Máy 3 tham gia cụm

Hai bạn làm theo tệp `HUONG-DAN-MAY-2-3.md` từ đầu tới cuối:
- Cài máy ảo.
- Chạy lệnh bước 3 (đã có khóa Tailscale).
- Chạy lệnh bước 4 (đã có lệnh tham gia). Lệnh này tự chờ máy 1, tự tham gia và **tự gắn nhãn** `m2` / `m3` theo tên máy.

Máy 1 kiểm tra:

```bash
bash scripts/swarm/12-label-nodes.sh
```

Kết quả đúng là 3 dòng `m1`, `m2`, `m3`, tất cả `ready` và `reachable`. Nếu nhãn thiếu, script này gắn lại.

---

## 5. Triển khai hệ thống lên cụm (Máy 1)

Máy 1 cần tệp `.env` và `departments/*.env` (chứa mật khẩu, không có trong git). Chép từ máy đang chạy hệ thống sang máy ảo, ví dụ từ Windows:

```powershell
scp .env departments\*.env <tài-khoản>@<địa-chỉ-máy-ảo-1>:~/dms/
```

Rồi trên Máy 1:

```bash
bash scripts/swarm/20-build-push.sh     # build image, đẩy lên kho nội bộ (lần đầu khoảng 10-15 phút)
bash scripts/swarm/30-deploy.sh         # triển khai lõi và 3 phòng ban, chờ tất cả khỏe
```

`30-deploy.sh` in ra địa chỉ để mở giao diện: `http://<địa-chỉ-Tailscale-của-máy-bất-kỳ>:8000`. Gateway chạy trên cả 3 máy, và cổng 8000 của máy nào thì tới gateway của chính máy đó.

**Kho tệp lần đầu cần đủ 3 máy.** MinIO chỉ định dạng 6 ổ khi thấy cả 3 máy. Nếu lúc triển khai còn thiếu máy, các phòng ban vẫn được triển khai nhưng bỏ qua bước tạo bucket: tải tệp lên và tải về báo lỗi. Khi đủ máy, chạy lại cho từng phòng (chạy lại không làm hỏng gì đã có):

```bash
bash scripts/swarm/31-deploy-department.sh HR    # lặp lại cho ACC, SALES
```

Các script vận hành khác (chạy trên Máy 1):

| Script | Việc |
|---|---|
| `40-rebalance.sh [--dry-run]` | Đưa máy chính của từng CSDL về máy ưu tiên (theo phòng: trung tâm và HR máy 1; ACC máy 2; SALES máy 3). `47-dua-chinh-ve-may.sh phong|m1|m2|m3` đổi bố trí và đặt luôn cho failback. Chạy sau khi một máy quay lại cụm |
| `48-co-gian-phong.sh cai\|trang-thai\|nhat-ky\|go` | Bộ tự co giãn backend phòng ban: phòng nào đông thì thêm bản, thưa thì bớt, luôn giữ ít nhất 1 bản mỗi máy. Cài bằng `sudo` trên từng máy điều khiển cụm (chỉ máy có nhãn nhỏ nhất đang sống ra quyết định). Chạy lại `31-deploy-department.sh` đưa số bản về 1 mỗi máy; bộ co giãn tự thêm lại nếu còn đông |
| `50-demo-su-co.sh <ca>` | Các ca sự cố có đo RTO, RPO (xem `docs/17-kich-ban-demo-su-co.md`). Cần đủ 3 máy và mạng nối thẳng |
| `60-backup.sh` | Sao lưu mã hóa CSDL và kho tệp ra thư mục ngoài máy (đặt bằng `BACKUP_DIR`) |
| `61-restore-test.sh` | Khôi phục thử bản sao lưu mới nhất vào CSDL tạm, so số dòng từng bảng |

**Mạng phải nối thẳng.** Nếu `tailscale ping <máy khác>` báo "via DERP", gói tin đang đi vòng qua máy chuyển tiếp ở nước ngoài: mỗi lượt đi về mất hàng trăm ms và tốc độ chỉ vài chục KB/s. Cụm vẫn đứng nhưng CSDL đồng bộ, etcd và Kafka đều chậm theo, và nhiều yêu cầu hết thời gian chờ. Cách sửa khi ba máy ở ba nơi: dựng một trạm chuyển tiếp riêng trên một VPS nhỏ ở Việt Nam, xem `docs/16b-tram-chuyen-tiep.md`. Cách dự phòng: ngồi chung một mạng LAN (mục 6).

Chuyển dữ liệu từ hệ thống một máy sang cụm: chưa làm, vì cần một khoảng thời gian dừng để đọc dữ liệu cũ.

---

## 6. Ngày demo: ngồi chung một Wi-Fi

1. Cả ba bật máy ảo. Máy ảo ở chế độ Bridged nên tự có địa chỉ LAN (`ip -4 addr`).
2. Chọn một địa chỉ trống trong mạng làm **địa chỉ ảo**, ví dụ `192.168.1.250`.
3. Máy 1 chạy:

```bash
LAN_VIP=192.168.1.250 LAN_PEERS=<LAN máy 1>,<LAN máy 2>,<LAN máy 3> bash scripts/swarm/30-deploy.sh --lan-vip
```

Từ giờ mọi người vào `http://192.168.1.250:8000`. Tắt máy đang giữ địa chỉ này thì máy khác nhận thay sau vài giây.

4. Khi đã chung một mạng, nâng máy 2 và máy 3 thành manager, để mất máy 1 thì Swarm vẫn xếp lại được container:

```bash
docker node promote <tên máy 2> <tên máy 3>
docker node ls        # ba máy: Leader / Reachable
```

Không làm bước này khi các máy còn đi vòng qua máy chuyển tiếp: các manager cần trao đổi liên tục, và mạng chậm làm cụm mất đa số manager.

5. Chuẩn bị theo danh sách ở `docs/17-kich-ban-demo-su-co.md` mục 1 (bucket kho tệp, cân bằng máy chính, sao lưu, mở màn hình theo dõi).

---

## 7. Theo dõi khi demo

| Xem gì | Ở đâu |
|---|---|
| Máy nào sống, ai giữ vai trò chính, quy trình chuyển đổi từng bước | Giao diện, đăng nhập Ban Giám đốc, mục **Theo dõi chuyển đổi** |
| Dải thời gian vai trò của từng node | Grafana, bảng **Chuyển đổi và phục hồi** |
| Trạng thái từng service, máy nào đang chạy gì | `docker service ls`, `docker service ps <tên>` trên máy bất kỳ |

Kịch bản demo sự cố (tắt máy, chết CSDL, Redis, Kafka...): `docs/17-kich-ban-demo-su-co.md`.

---

## 8. Lỗi thường gặp

| Hiện tượng | Cách xử lý |
|---|---|
| `tailscale status` không thấy máy khác | Ba máy phải dùng khóa tham gia của **cùng một tài khoản** Tailscale; khóa hết hạn thì tạo khóa mới (bước 2) và chạy lại `10-init-cluster.sh` để sinh lại tệp hướng dẫn |
| `11-join-cluster.sh` chờ mãi không thấy máy 1 | Máy 1 phải đang bật và đã chạy bước 3; thử `ping <địa chỉ Tailscale máy 1>` |
| `permission denied` khi chạy `docker` | Chưa đăng xuất rồi đăng nhập lại sau bước 2 |
| Máy ảo không có địa chỉ LAN | VirtualBox → Settings → Network: chọn Bridged Adapter đúng card mạng đang dùng |
| Service kẹt `Pending` | Thiếu nhãn máy: chạy lại `12-label-nodes.sh`; hoặc máy đó đang tắt |
| Giao diện tải được nhưng gọi API lỗi lớn | Kiểm MTU: mạng phải tạo bằng `10-init-cluster.sh` (MTU 1230) |
| Đăng nhập lúc được lúc lỗi 500, log node ghi "Can't reach database server" | Mạng giữa các máy đang đi vòng qua máy chuyển tiếp (`tailscale ping` báo "via DERP"). Đưa các máy về cùng mạng LAN |
| Service kẹt `Pending` dù máy đã quay lại cụm | Swarm đôi khi không xếp lại: `docker service update --force <tên service>` |
| Máy rời cụm sau một lúc không dùng | Máy ngủ hoặc Ubuntu tự tắt: chỉnh "ngủ khi cắm sạc" thành Never, gập nắp chọn Do nothing, và `.wslconfig` có `vmIdleTimeout=-1` |
| Kho tệp báo 503 mãi | Lần đầu MinIO chờ đủ 3 máy. Bật máy còn thiếu |
| Máy chạy Ubuntu trong VirtualBox rất chậm, mạng tới nó trễ hàng giây, tải hệ thống rất cao dù ít việc | VirtualBox đang ở chế độ chậm vì Windows bật Hyper-V (biểu tượng con rùa xanh ở góc cửa sổ máy ảo). Trên Windows, quyền Admin: `bcdedit /set hypervisorlaunchtype off`, tắt Core isolation → Memory integrity, khởi động lại. Thành công khi biểu tượng thành chữ "V" |
| CSDL trên một máy báo `start failed`, log có `postgres --version ... SIGSEGV` | PostgreSQL cũ trong image sập trên nhân Linux mới (đã gặp với nhân 7.0). Dựng lại image Patroni từ `postgres:16-alpine` mới nhất (`20-build-push.sh patroni`) rồi cập nhật các node CSDL của máy đó; cùng Alpine nên giữ nguyên collation |
| Bản sao CSDL báo `requested timeline ... is not a child of this server's history` | Bản sao bị lệch nhánh sau một lần đổi máy chính. Dựng lại bản sao từ máy chính: trong `ctool` của `scripts/swarm/lib/common.sh` có lệnh `reinit <node>` (từ chối nếu node là máy chính) |
| Thay một máy (máy mới, ổ trống) | `docker node rm` máy cũ; máy mới chạy lệnh tham gia cụm (worker), gắn nhãn `machine=m2` (hoặc m3). etcd: gỡ thành viên cũ, thêm lại dạng **learner** (`etcdctl member add etcd-N --learner`), cho service etcd của máy đó chạy với `ETCD_INITIAL_CLUSTER_STATE=existing` và **ổ mới có gắn vào**, nâng lên (`member promote`) khi đã theo kịp. CSDL, Kafka, MinIO tự chép dữ liệu sang |
| Đã build và đẩy image mới (cùng tag, vd `:2.0`) nhưng container vẫn chạy mã cũ | `docker service update --image <tag>` với cùng tag: Swarm có thể coi là không đổi và không tạo lại container. Cập nhật theo digest: `docker service update --image $(docker image inspect <tag> --format '{{index .RepoDigests 0}}') <service>`, rồi kiểm nội dung trong container (`docker exec ... grep`). `30-deploy.sh`/`31-deploy-department.sh` dùng `stack deploy --resolve-image always` nên không gặp lỗi này |
| Trước buổi demo | `bash scripts/swarm/45-san-sang-demo.sh`: tự kiểm và sửa các lỗi trên, in **SẴN SÀNG DEMO** hoặc mục cần xử lý. Dữ liệu mẫu: `bash scripts/swarm/46-du-lieu-mau.sh` |
