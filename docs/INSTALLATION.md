# Panduan Instalasi Checkmk Server (Docker) — Step by Step

Dokumen ini menjelaskan dari nol: menyiapkan host, menjalankan container, sampai login ke web UI dan setup awal (admin, site, email).

---

## Daftar Isi

1. [Instal prasyarat di host](#1-instal-prasyarat-di-host)
2. [Clone / siapkan folder proyek](#2-siapkan-folder-proyek)
3. [Konfigurasi `.env`](#3-konfigurasi-env)
4. [Jalankan container](#4-jalankan-container)
5. [Verifikasi container sehat](#5-verifikasi-container-sehat)
6. [Login pertama ke Web UI](#6-login-pertama-ke-web-ui)
7. [Tur singkat menu Checkmk](#7-tur-singkat-menu-checkmk)
8. [Ganti password & buat user baru](#8-ganti-password--buat-user-baru)
9. [Konfigurasi email notifikasi (opsional)](#9-email-notifikasi-opsional)
10. [Aktifkan agent receiver (push mode, opsional)](#10-aktifkan-agent-receiver-push-mode-opsional)
11. [Langkah berikutnya](#11-langkah-berikutnya)

---

## 1. Instal prasyarat di host

### Ubuntu / Debian

```bash
# Docker Engine + Compose plugin (metode resmi)
curl -fsSL https://get.docker.com | sudo sh
sudo usermod -aG docker $USER
newgrp docker          # atau logout-login

# Verifikasi
docker --version
docker compose version
```

### RHEL / Rocky / AlmaLinux

```bash
sudo dnf install -y dnf-plugins-core
sudo dnf config-manager --add-repo https://download.docker.com/linux/centos/docker-ce.repo
sudo dnf install -y docker-ce docker-ce-cli containerd.io docker-compose-plugin
sudo systemctl enable --now docker
sudo usermod -aG docker $USER && newgrp docker
```

### macOS (development)

Install **Docker Desktop** dari <https://www.docker.com/products/docker-desktop/> lalu pastikan "Use Docker Compose V2" aktif.

---

## 2. Siapkan folder proyek

Folder proyek sudah tersedia di `/Users/borneo/Roots/CheckMK/`. Isinya:

```
docker-compose.yml    .env.example    Makefile    README.md    docs/
```

Kalau di server production, `scp`/`rsync` folder ini ke server:

```bash
rsync -avz /Users/borneo/Roots/CheckMK/ user@server-monitoring:/opt/checkmk/
ssh user@server-monitoring
cd /opt/checkmk
```

---

## 3. Konfigurasi `.env`

```bash
cp .env.example .env
$EDITOR .env                 # atau: nano .env
```

Minimal yang **wajib** diganti:

| Variabel | Penjelasan |
|---|---|
| `CMK_PASSWORD` | Password untuk user `cmkadmin`. **Minimal 12 karakter, campur huruf-angka-simbol.** |
| `TZ` | Zona waktu, mis. `Asia/Jakarta` / `Asia/Makassar`. |

Nilai lain (port, nama site) boleh dibiarkan default.

> ⚠️ Jangan commit `.env` ke Git. `.gitignore` sudah mengabaikannya.

---

## 4. Jalankan container

```bash
cd /Users/borneo/Roots/CheckMK    # atau path server Anda
docker compose up -d
```

Alternatif via Makefile:

```bash
make init         # salin .env otomatis (jika belum)
make up
```

Output kira-kira:

```
[+] Running 3/3
 ✔ Volume checkmk-server-sites  Created
 ✔ Volume checkmk-server-etc    Created
 ✔ Container checkmk-server     Started
```

---

## 5. Verifikasi container sehat

```bash
docker compose ps
# STATUS harus: Up ... (healthy)

make status
# Output:
# Doing 'status' on site cmk:
# mkeventd:       running
# rrdcached:      running
# cmc:            running          (di Raw: "nagios" running)
# apache:         running
# ...
# Overall state:  running
```

Jika belum healthy setelah 1–2 menit:

```bash
make logs
```

---

## 6. Login pertama ke Web UI

1. Buka browser ke **`http://<ip-host>:5000/cmk/`**
   - `<ip-host>` = IP / hostname server Anda. Misal `http://192.168.1.10:5000/cmk/`.
   - Trailing slash `/` **penting**.
2. Login:
   - **Username**: `cmkadmin`
   - **Password**: yang Anda set di `.env` (`CMK_PASSWORD`).

Jika berhasil, Anda akan melihat dashboard "Main dashboard" (kemungkinan masih kosong / hanya ada satu host bernama nama container).

---

## 6b. Aktivasi trial Checkmk Ultimate (30 hari)

Karena proyek ini default memakai image `checkmk/check-mk-ultimate`, license trial **otomatis aktif** sejak site pertama kali dibuat. Tapi agar mendapat dukungan update paket agent, reporting, dan fitur premium penuh, hubungkan site ke Checkmk **license server**:

1. Daftar email gratis di <https://checkmk.com/free-trial?product=self-hosted&platform=docker> → pilih **Ultimate**. Checkmk akan mengirim link ke akun **customer portal**.
2. Login ke customer portal → **Licenses → Request trial** (otomatis dapat kode trial 30 hari).
3. Di Checkmk Web UI site Anda:
   - `Setup → Maintenance → Licensing`.
   - **Online verification**: klik **Request new license** → masukkan kredensial customer portal (atau subscription ID).
   - Atau **Offline**: upload file `license.pem` yang di-download dari portal.
4. Status berubah menjadi **"Licensed · Ultimate · trial · expires in 30 days"**.

> ℹ Tanpa langkah di atas, Ultimate tetap jalan, tapi akan menampilkan banner "trial mode (no license file)" dan auto-switch ke mode free setelah 30 hari.

Sisa hari trial bisa dipantau di `Setup → Maintenance → Licensing`. Jika trial habis tanpa di-renew, site akan masuk mode "free after trial":
- Maksimum ~750 service / 25 host.
- Fitur Agent Bakery & Reporting tetap bisa, namun beberapa premium dashboard dikunci.
- Solusi: beli lisensi, perpanjang trial, atau turun ke Raw (edit `.env` → `CMK_IMAGE=checkmk/check-mk-raw` → `make update`).

## 7. Tur singkat menu Checkmk

| Menu | Fungsi |
|---|---|
| **Monitor** | Lihat status host/service, grafik, history. Tab utama saat operasional. |
| **Customize** | Bikin dashboard custom, view, report. |
| **Setup** | Seluruh konfigurasi: Hosts, Services, Users, Notifications, Agents. **Setiap perubahan harus di-*Activate Changes* (tombol kuning ⚠ kanan atas) agar aktif.** |
| **User menu** (pojok kanan atas) | Ganti password sendiri, logout, preferensi. |

Konsep kunci: **"Pending changes" → Activate changes**. Checkmk memisahkan "mengedit konfigurasi" dan "menerapkannya" supaya Anda bisa mengubah banyak hal lalu apply sekaligus.

---

## 8. Ganti password & buat user baru

### Ganti password `cmkadmin` dari web UI
`User → Change password`.

### Buat user read-only untuk tim
1. `Setup → Users → Add user`.
2. Isi:
   - **Username**: `viewer`
   - **Full name**: `Tim NOC`
   - **Email**: (opsional, untuk notifikasi)
   - **Password**: set password
   - **Roles**: centang `Normal monitoring user` (bisa lihat, tidak bisa ubah config).
3. Save → **Activate changes**.

### Reset password dari command line
```bash
# Pastikan CMK_PASSWORD di .env = password baru yang diinginkan
make password
```

---

## 9. Email notifikasi (opsional)

Agar Checkmk bisa kirim email saat host/service DOWN/CRIT:

### 9a. Via SMTP relay eksternal (mis. Gmail, SES, Mailgun)

Edit `.env`:

```env
CMK_MAIL_RELAY=smtp.sendgrid.net
```

Lalu restart:

```bash
docker compose up -d
```

Setelah itu masuk ke Web UI:

`Setup → Notifications → Add rule` → pilih **Email**, atur filter host/service, set alamat tujuan. Activate changes.

### 9b. Tes notifikasi

`Setup → Notifications → Test notifications` → pilih user tujuan → **Send test notification**. Cek inbox.

---

## 10. Aktifkan agent receiver (push mode, opsional)

Default Checkmk memakai **pull** (server → agent, port 6556). Jika target berada di jaringan terbatas dan hanya bisa outbound, gunakan **push**:

1. Di Web UI: `Setup → Agents → Windows, Linux, Solaris, AIX → Agent receiver` (atau Setup → Global settings → Site management).
2. Pastikan "Enable agent receiver" = **ON**.
3. Activate changes.
4. Dari sisi agent nanti (di Server A/B), jalankan:
   ```bash
   cmk-agent-ctl register \
       --server <ip-host-checkmk>:8000 \
       --site cmk \
       --user cmkadmin --password '<password>' \
       --hostname server-a \
       --trust-cert        # opsional kalau self-signed
   ```
   Detail ada di [AGENT-SETUP.md](AGENT-SETUP.md).

---

## 11. Langkah berikutnya

Sekarang Checkmk server Anda siap. Lanjut ke:

1. **[docs/AGENT-SETUP.md](AGENT-SETUP.md)** — install agent di Server A dan Server B.
2. **[docs/MONITORING-GUIDE.md](MONITORING-GUIDE.md)** — tambahkan host ke Checkmk, baca grafik CPU/RAM, buat threshold alert, dashboard.

---

## Catatan operasional

- **Backup rutin**: `make backup` (simpan ke `./backups/`). Untuk otomatis → cron.
- **Upgrade versi**:
  ```bash
  # Backup dulu!
  make backup
  # Edit .env: CMK_VERSION=2.4.0-latest (atau versi baru)
  make update
  ```
- **Pindah host**: copy folder proyek + volume Docker (`docker volume export` atau `omd backup` → restore di host baru).
