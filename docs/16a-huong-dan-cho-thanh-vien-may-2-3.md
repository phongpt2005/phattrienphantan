# HƯỚNG DẪN CÀI ĐẶT MÁY THAM GIA CỤM 3 MÁY

Mỗi người chuẩn bị **một máy ảo Ubuntu**. Ba máy của nhóm sẽ được nối thành một cụm, mỗi máy chạy một phần ba hệ thống. Tắt hẳn một máy bất kỳ, hệ thống vẫn chạy.

- Tổng thời gian khoảng **1 giờ**, phần lớn là chờ tải và cài.
- Mọi lệnh cần dán đều có sẵn trong tài liệu này. **Làm lần lượt từ trên xuống là xong**, không cần chờ ai.
- Tài liệu có **khóa bí mật** của nhóm: không đăng công khai, không gửi ra ngoài nhóm.

> Người làm **máy 2** đặt tên mọi thứ là `dms-may-2`, người làm **máy 3** đặt là `dms-may-3`. Chỉ khác nhau đúng chỗ này.

---

## Bước 0. Kiểm tra máy có đủ không (5 phút)

Mở **PowerShell** trên Windows (bấm Start, gõ `PowerShell`, Enter), dán lệnh sau rồi Enter:

```
$o=Get-CimInstance Win32_OperatingSystem; $c=Get-CimInstance Win32_Processor; "$($o.Caption) | RAM $([math]::Round($o.TotalVisibleMemorySize/1MB)) GB | CPU $($c.NumberOfLogicalProcessors) luồng | ổ trống $([math]::Round((Get-PSDrive C).Free/1GB)) GB"
```

So kết quả với bảng sau:

| Mục | Cần có | Nếu thiếu |
|---|---|---|
| RAM | từ 12 GB | Máy 8 GB vẫn làm được: ở bước 1 cấp cho máy ảo 6144 MB và đóng bớt ứng dụng khi chạy |
| CPU | từ 4 luồng | 2 luồng vẫn chạy được, chậm hơn |
| Ổ trống | từ 35 GB | Dọn trước: xóa tệp trong Downloads, gỡ ứng dụng không dùng, dọn Thùng rác |

---

## Bước 1. Cài VirtualBox và Ubuntu (30–45 phút)

1. Tải và cài **VirtualBox**. Ở trang tải, bấm **Windows hosts**: https://www.virtualbox.org/wiki/Downloads
   Cài theo mặc định, bấm Next liên tục. Nếu Windows hỏi cài driver mạng, chọn **Install**.
2. Tải **Ubuntu Server 24.04 LTS** (tệp `.iso`, khoảng 2,6 GB): https://ubuntu.com/download/server
3. Mở VirtualBox, bấm **New** và điền:
   - **Name:** `dms-may-2` hoặc `dms-may-3`
   - **ISO Image:** chọn tệp `.iso` vừa tải
   - Tích ô **Skip Unattended Installation**
   - **Base Memory:** `8192` MB (RAM máy dưới 12 GB thì `6144`)
   - **Processors:** `4` (máy chỉ có 4 luồng thì `2`)
   - **Hard Disk:** `40` GB
   - Bấm **Finish**
4. **Chưa bật máy ảo vội.** Chọn máy ảo vừa tạo → **Settings** → **Network** → **Adapter 1**:
   - **Attached to:** chọn **Bridged Adapter**
   - **Name:** chọn card mạng đang dùng (tên có chữ *Wi-Fi* / *Wireless* nếu dùng Wi-Fi)
   - Bấm **OK**
5. Bấm **Start** để cài Ubuntu. Hầu hết các màn hình chỉ cần nhấn **Enter** (giữ mặc định), **trừ các mục sau**:
   - Màn **Profile configuration:**
     - *Your name:* tên bạn
     - *Your servers name:* `dms-may-2` hoặc `dms-may-3` (**gõ đúng tên này**, script dựa vào nó)
     - *Pick a username* và *Choose a password:* tự đặt và **nhớ kỹ**
   - Màn **SSH configuration:** di chuyển tới ô *Install OpenSSH server*, nhấn phím cách để tích `[X]`, rồi Done
   - Màn **Featured server snaps:** không chọn gì, chọn **Done**
6. Đợi cài xong (10–20 phút). Khi hiện **Reboot Now**, nhấn Enter. Nếu máy báo cần gỡ đĩa cài, nhấn Enter tiếp.
7. Đăng nhập bằng tên và mật khẩu vừa tạo. Lúc gõ mật khẩu màn hình không hiện ký tự, đó là bình thường.

> **Mẹo cho dễ dán lệnh** (nên làm):
> 1. Trong máy ảo gõ `ip -4 addr` và tìm dòng `inet 192.168.x.x` (hoặc `10.x.x.x`) ở mục không phải `lo`.
> 2. Trên Windows mở PowerShell, gõ `ssh <tên-đăng-nhập>@<địa-chỉ-vừa-tìm>`, gõ `yes`, nhập mật khẩu.
> 3. Từ giờ dán lệnh vào cửa sổ PowerShell này bằng **chuột phải**, không phải gõ tay trong cửa sổ VirtualBox.

---

## Bước 2. Tải mã nguồn (2 phút)

Dán lần lượt từng dòng:

```
sudo apt update && sudo apt install -y git curl
```
```
git clone -b nghiem-thu https://github.com/phongpt2005/phattrienphantan.git ~/dms
```
```
cd ~/dms
```

Khi máy hỏi `[sudo] password`, nhập mật khẩu đăng nhập Ubuntu.

---

## Bước 3. Cài Docker và nối vào mạng riêng của nhóm (10 phút)

Dán **nguyên** lệnh dưới đây (đã có khóa tham gia mạng riêng của nhóm):

```
TS_AUTHKEY=__TS_AUTHKEY__ bash scripts/swarm/00-prepare-node.sh
```

Script tự cài Docker, cài Tailscale (mạng riêng nối 3 máy) và kiểm tra máy. Cuối cùng nó in ra tên máy và địa chỉ. Dòng `Địa chỉ Tailscale` phải có dạng `100.x.y.z`.

Sau đó **đăng xuất rồi đăng nhập lại** để dùng được Docker: gõ `exit`, rồi `ssh` (hoặc đăng nhập) lại. Kiểm tra:

```
cd ~/dms && docker ps && tailscale status
```

Đạt khi cả hai điều sau đúng:
- **Không** có chữ `permission denied`.
- Danh sách `tailscale status` có máy tên **`dms-may-1`**.

---

## Bước 4. Tham gia cụm (2 phút)

Dán **nguyên** lệnh dưới đây (đã có sẵn mã tham gia và địa chỉ máy 1):

```
cd ~/dms && __JOIN_COMMAND__
```

Nếu máy 1 đang tắt, lệnh tự chờ tới 30 phút. Không cần chạy lại, để nguyên cửa sổ là được.

Lệnh in ra **`XONG. Máy này đã ở trong cụm.`** và danh sách các máy trong cụm là hoàn tất.

**Phần việc của bạn đến đây là hết.** Hệ thống sẽ tự chạy phần của máy bạn khi máy 1 triển khai.

---

## Những ngày làm việc tiếp theo

- **Bật:** mở VirtualBox, chọn máy ảo `dms-may-x`, bấm **Start**. Không cần đăng nhập vào máy ảo, các thành phần tự lên.
- **Tắt:** trong VirtualBox chọn máy ảo → menu **Machine** → **ACPI Shutdown**. Tắt đột ngột cũng không mất dữ liệu đã lưu, nhưng nên tắt đúng cách.
- **Cập nhật mã nguồn** (khi nhóm báo có bản mới): `cd ~/dms && git pull`
- **Xem các máy trong cụm:** `docker node ls`. Máy nào `Ready` là đang sống.
- **Xem phần hệ thống chạy trên máy mình:** `docker ps --format '{{.Names}}'`

## Ngày demo

1. Mang máy, kết nối **cùng một Wi-Fi** với cả nhóm, bật máy ảo.
2. Trong máy ảo gõ `ip -4 addr`, ghi lại địa chỉ LAN (`192.168.x.x`) và báo cho người chạy máy 1, để cài địa chỉ ảo chung cho cả nhóm.
3. Trong buổi demo, nhóm sẽ thử **tắt hẳn một máy** để chứng minh hệ thống vẫn chạy. Đó là kịch bản có chủ đích, không phải lỗi.

---

## Gặp lỗi thì làm gì

| Lỗi | Cách xử lý |
|---|---|
| Bấm Start máy ảo báo lỗi **VT-x / AMD-V** | Bật ảo hóa trong BIOS: khởi động lại máy, nhấn F2 / F10 / Del (tùy hãng) để vào BIOS, tìm *Intel Virtualization Technology* hoặc *SVM Mode*, chọn **Enabled**, lưu và khởi động lại |
| Máy ảo không có địa chỉ `192.168...` | VirtualBox → Settings → Network: phải là **Bridged Adapter**, đúng card mạng đang dùng; khởi động lại máy ảo |
| `permission denied` khi gõ `docker` | Chưa đăng xuất rồi đăng nhập lại sau bước 3 |
| Bước 3 báo lỗi Tailscale / khóa không hợp lệ | Dán lại đúng nguyên dòng lệnh ở bước 3 (không thừa thiếu ký tự); kiểm tra Internet: `ping -c 3 google.com` |
| `tailscale status` không thấy `dms-may-1` | Máy 1 đang tắt: cứ làm bước 4, lệnh tự chờ |
| Bước 4 báo **Tên máy phải là dms-may-2 hoặc dms-may-3** | Đặt lại tên: `sudo hostnamectl set-hostname dms-may-2` (hoặc `dms-may-3`), chạy lại bước 3 rồi bước 4 |
| Bước 4 báo **already part of a swarm** | Máy đã tham gia rồi, không cần làm lại |
| `git clone` hoặc `apt` báo lỗi mạng | Kiểm tra Internet trong máy ảo: `ping -c 3 google.com`; nếu không được, kiểm tra lại mục Bridged Adapter |
| Máy ảo rất chậm | Tắt máy ảo, tăng RAM/CPU trong Settings; đóng bớt ứng dụng trên Windows |

Gặp lỗi khác: chụp màn hình toàn bộ cửa sổ lệnh và gửi vào nhóm.
