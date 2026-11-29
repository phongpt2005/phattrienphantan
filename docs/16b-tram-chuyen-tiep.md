# Trạm chuyển tiếp riêng cho cụm 3 máy (VPS ở Việt Nam)

**Dùng khi nào:** ba máy ở ba nơi khác nhau và `tailscale ping <máy khác>` báo `via DERP(...)`. Khi đó router hai đầu không cho nối thẳng, gói tin đi vòng qua trạm công cộng của Tailscale ở nước ngoài (đo được khoảng 0,5 giây mỗi lượt đi về, vài chục KB/s). Cụm vẫn đứng nhưng CSDL đồng bộ, etcd và Kafka chậm theo, nhiều yêu cầu hết thời gian chờ.

**Cách làm:** thuê một máy chủ ảo (VPS) nhỏ ở Việt Nam có địa chỉ Internet công khai, cho nó vào mạng Tailscale của nhóm và bật chế độ **Peer Relay**. Các cặp máy không nối thẳng được sẽ đi qua trạm này. Trạm chỉ chuyển tiếp gói tin đã mã hóa: không chứa dữ liệu, không vào cụm Swarm, không phải mở cổng nào trên router ở nhà. Đặt ở Việt Nam nên dự kiến chỉ khoảng 20–40 ms mỗi lượt đi về giữa hai nhà (số thật đo ở bước 4).

Người làm: chủ tài khoản Tailscale của nhóm (người dựng máy 1). Thời gian: khoảng 20 phút, chưa kể thời gian nhà cung cấp kích hoạt máy.

---

## 1. Thuê VPS

Chọn một nhà cung cấp VPS trong nước bất kỳ có thanh toán bằng chuyển khoản hoặc mã QR ngân hàng. Gói rẻ nhất là đủ. Khi đặt mua, chọn theo bảng:

| Mục | Chọn |
|---|---|
| Vị trí máy chủ | **Việt Nam.** Ba máy cùng miền thì chọn trung tâm dữ liệu miền đó (Hà Nội hoặc TP.HCM); khác miền thì chọn nơi có nhiều máy hơn |
| Cấu hình | 1 CPU, 1 GB RAM là đủ (trạm chỉ chuyển gói tin) |
| Hệ điều hành | **Ubuntu 24.04** (không có thì 22.04) |
| IP | **Có IPv4 công khai riêng** (gói VPS thông thường đều có). Không chọn gói "NAT VPS" hay "IPv6 only" |
| Thời hạn | 1 tháng là đủ cho đợt demo; gia hạn nếu cần |

Sau khi thanh toán, nhà cung cấp gửi email gồm **địa chỉ IP**, tài khoản (thường là `root`) và **mật khẩu**. Giữ email này riêng, không chuyển tiếp cho ai.

Nếu trang quản lý VPS có mục **Firewall / Tường lửa / Security group**, mở thêm 2 cổng **UDP** cho mọi nguồn: `40000` và `41641`. Không có mục này thì bỏ qua.

## 2. Cho phép dùng trạm trong Tailscale

1. Tạo khóa tham gia mới: <https://login.tailscale.com/admin/settings/keys> → **Generate auth key**. Bật **Pre-approved**, không bật Reusable. Chép khóa (dạng `tskey-auth-...`). Khóa là bí mật: không commit, không gửi qua nhóm chat.
2. Mở <https://login.tailscale.com/admin/acls/file>. Tệp chính sách có dạng JSON. **Thêm** hai phần sau, đừng xóa phần đang có:
   - trong mục `"tagOwners"` (chưa có thì tạo mới ở cấp ngoài cùng):
     ```json
     "tagOwners": {
       "tag:relay": ["autogroup:admin"]
     },
     ```
   - trong mảng `"grants"`, thêm một phần tử:
     ```json
     {
       "src": ["*"],
       "dst": ["tag:relay"],
       "app": { "tailscale.com/cap/relay": [] }
     },
     ```
3. Bấm **Save**. Nếu trang báo lỗi cú pháp, thường là do thiếu hoặc thừa dấu phẩy giữa các phần tử.

## 3. Vào VPS, cài Tailscale và bật trạm

Trên Windows, mở **PowerShell** và gõ (thay bằng IP trong email):

```powershell
ssh root@<IP-của-VPS>
```

Gõ `yes` khi được hỏi, rồi dán mật khẩu trong email (khi gõ hoặc dán mật khẩu, màn hình không hiện gì: dán xong nhấn Enter). Khi đã vào VPS, dán lần lượt các lệnh sau, thay `tskey-auth-...` bằng khóa ở bước 2:

```bash
# Nếu VPS có bật tường lửa ufw thì mở 2 cổng UDP (ufw không bật thì lệnh tự bỏ qua)
if command -v ufw >/dev/null && ufw status | grep -q active; then ufw allow 40000/udp; ufw allow 41641/udp; fi

# Cài Tailscale, vào mạng của nhóm với nhãn trạm chuyển tiếp, bật chế độ trạm
curl -fsSL https://tailscale.com/install.sh | sh
tailscale up --authkey=tskey-auth-... --hostname=dms-relay --advertise-tags=tag:relay
tailscale set --relay-server-port=40000
tailscale status
```

`tailscale status` phải liệt kê ba máy của nhóm. Gõ `exit` để thoát khỏi VPS.

Nên đổi mật khẩu `root` sau lần đăng nhập đầu (lệnh `passwd`), vì mật khẩu cũ đã nằm trong email.

## 4. Kiểm tra (trên máy 1)

```bash
tailscale ping <tên máy 3>
```

Đạt khi kết quả ghi **`via peer-relay(...)`** hoặc nối thẳng (`via <địa chỉ>:<cổng>`), **không còn `via DERP`**, và thời gian dưới khoảng 150 ms. Script `50-demo-su-co.sh` tự kiểm điều này trước mỗi ca.

Nếu vẫn là `via DERP`:
- Kiểm phần quyền ở bước 2, và tường lửa trên trang quản lý VPS (bước 1).
- Trên VPS chạy `tailscale set --relay-server-static-endpoints=<IP-của-VPS>:40000`, để trạm tự khai địa chỉ công khai của nó.
- Phiên bản Tailscale ở cả bốn máy phải từ 1.86 trở lên (`tailscale version`). Cũ hơn thì cập nhật bằng lệnh cài ở bước 3.
- Một số nhà cung cấp chặn UDP: hỏi bộ phận hỗ trợ của họ, hoặc đổi sang nhà cung cấp khác.

## 5. Bảo trì

- Trạm không giữ dữ liệu. Mất trạm thì chỉ chậm lại (Tailscale tự quay về trạm công cộng), cụm không mất gì.
- Hết hạn thuê thì gia hạn, hoặc thuê máy khác và làm lại bước 3 (bước 2 giữ nguyên).
- Cách khác nếu có thẻ thanh toán quốc tế: máy chủ ảo miễn phí của Azure for Students hoặc Oracle Cloud Always Free, cũng làm theo bước 2–4, đặt ở vùng Singapore.
