<p align="center">
  <img src="icon.png" alt="Age of Empires - Rise of Rome" width="140">
</p>

<h1 align="center">Age of Empires - Rise of Rome trên Ubuntu 24.04</h1>

<p align="center">
  Script cài đặt và chạy <b>Age of Empires: Rise of Rome</b> trên Ubuntu 24.04 bằng Wine 11.22 (WoW64) portable.
</p>

## Tính năng chính

- Dùng **Wine 11.22 (`amd64-wow64`)** portable tại `~/.local/share/aoe-ror/wine-11.22` — không cần cài `winehq-stable`, không cần thêm kiến trúc `i386`.
- Tự động cấu hình prefix Wine (Windows 7, tắt popup crash, map font `Liberation`, bật `GrabFullscreen` để giữ chuột trong màn hình game).
- Tự động tắt bộ gõ tiếng Việt (`IBus` / `Fcitx` / `Unikey` / `Bamboo`) riêng trong tiến trình game để không bị kẹt hoặc mất phím nóng.
- Hỗ trợ chơi LAN: cài sẵn DirectPlay từ `Dplay60a.exe`, cấu hình sẵn dịch vụ TCP/IP và mở cổng `ufw`.
- Vô hiệu hóa log debug Wine (`WINEDEBUG=-all`) và chặn request tracking `WININET` qua `wininet.dll` stub cục bộ.
- Tạo sẵn shortcut kèm icon trong menu ứng dụng và hỗ trợ cập nhật cấu hình mà không cần cài lại Wine hay game.

## Yêu cầu

- Ubuntu 24.04 (`x86_64`)
- Có quyền `sudo` (để cài thư viện runtime qua `apt` và mở cổng `ufw`)
- Đã cài `curl` (nếu chưa có: `sudo apt update && sudo apt install -y curl`)

## Cài đặt

Chạy lệnh sau trong terminal:

```bash
curl -fsSL https://raw.githubusercontent.com/pvhieu9702/aoe-ubuntu-24.04/master/install.sh | bash
```

> Lưu ý: trong quá trình cài, terminal sẽ hỏi mật khẩu `sudo` để cài thư viện hệ thống và mở cổng mạng LAN trên `ufw` (nếu có).

## Cách chơi

- Mở **Age of Empires - Rise of Rome** từ menu ứng dụng Ubuntu (hoặc dock).
- Hoặc chạy trực tiếp từ terminal:

```bash
~/.local/bin/aoe-ror
```

> Trong game, bấm `Alt+Tab` để nhả chuột và chuyển sang cửa sổ khác.

## Chơi LAN

Script `install.sh` đã cài sẵn DirectPlay và mở các cổng `ufw` sau:
- `2300:2400/tcp` và `2300:2400/udp`
- `47624/tcp` và `47624/udp`
- Cho phép kết nối từ dải mạng nội bộ `192.168.0.0/16`

**Lưu ý khi chơi LAN:**
- Tất cả máy cùng chơi phải chung một mạng LAN và mở cổng tường lửa.
- Nếu mạng nội bộ dùng dải khác `192.168.0.0/16` (ví dụ `10.x.x.x` hoặc VPN), hãy mở thêm cổng cho dải mạng tương ứng trên `ufw`.
- Đổi tên người chơi trong mạng LAN:

```bash
curl -fsSL https://raw.githubusercontent.com/pvhieu9702/aoe-ubuntu-24.04/master/update.sh | bash -s -- --name "TenCuaBan"
```

## Cập nhật cấu hình (không cài lại Wine / game)

Khi có cập nhật cấu hình mới mà không muốn tải lại Wine hay giải nén lại game (giữ nguyên toàn bộ file game và `savegame`):

```bash
curl -fsSL https://raw.githubusercontent.com/pvhieu9702/aoe-ubuntu-24.04/master/update.sh | bash
```

Các tùy chọn khác:

```bash
curl -fsSL https://raw.githubusercontent.com/pvhieu9702/aoe-ubuntu-24.04/master/update.sh | bash -s -- --name "TenMoi"   # Đổi tên người chơi multiplayer
curl -fsSL https://raw.githubusercontent.com/pvhieu9702/aoe-ubuntu-24.04/master/update.sh | bash -s -- --firewall        # Áp dụng lại cấu hình tường lửa ufw
curl -fsSL https://raw.githubusercontent.com/pvhieu9702/aoe-ubuntu-24.04/master/update.sh | bash -s -- --help            # Xem hướng dẫn đầy đủ
```

## Gỡ cài đặt

Để xóa toàn bộ game, prefix Wine, runtime Wine, launcher, shortcut/icon và các rule `ufw` đã thêm:

```bash
curl -fsSL https://raw.githubusercontent.com/pvhieu9702/aoe-ubuntu-24.04/master/uninstall.sh | bash
```

## Vị trí các file sau khi cài

| Thành phần | Đường dẫn |
|---|---|
| Wine 11.22 portable | `~/.local/share/aoe-ror/wine-11.22` |
| Wine prefix & thư mục game | `~/.wine-aoe/drive_c/Program Files/AOEFULL` |
| Script khởi chạy | `~/.local/bin/aoe-ror` |
| Shortcut ứng dụng | `~/.local/share/applications/aoe-ror.desktop` |
| Icon ứng dụng | `~/.local/share/icons/hicolor/512x512/apps/aoe-ror.png` |
