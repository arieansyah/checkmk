# Panduan Monitoring: CPU, RAM, Disk, Service, Alert

Setelah Server A dan Server B terhubung ke Checkmk, dokumen ini menjelaskan **cara pakai sehari-hari**: baca grafik, atur threshold warning/critical, bikin dashboard, dan terima notifikasi.

---

## Daftar Isi

1. [Layar Monitor yang perlu Anda tahu](#1-layar-monitor-yang-perlu-anda-tahu)
2. [Melihat CPU, RAM, Disk per host](#2-melihat-cpu-ram-disk-per-host)
3. [Mengatur threshold (WARN / CRIT)](#3-mengatur-threshold-warn--crit)
4. [Memantau service spesifik (systemd, docker, mysql, nginx)](#4-memantau-service-spesifik)
5. [Membuat dashboard khusus Server A+B](#5-membuat-dashboard-khusus-server-ab)
6. [Notifikasi email / Slack / Telegram](#6-notifikasi-email--slack--telegram)
7. [Downtime & acknowledge](#7-downtime--acknowledge)
8. [Laporan performa historis](#8-laporan-performa-historis)
9. [Extending: plugin custom](#9-extending-plugin-custom)

---

## 1. Layar Monitor yang perlu Anda tahu

| Menu | Fungsi |
|---|---|
| **Monitor → Overview → All hosts** | Ringkasan semua host + jumlah service OK/WARN/CRIT. |
| **Monitor → Overview → All services** | Flat list service dari semua host. Bisa difilter. |
| **Monitor → Problems → Current problems** | Hanya tampilkan yang WARN/CRIT/UNKNOWN. Layar utama NOC. |
| **Monitor → System → Notifications** | History semua notifikasi terkirim. |
| **Monitor → Overview → Dashboard** | Dashboard utama (boleh dibuat custom). |

Shortcut keyboard:
- `F` fokus filter, `M` menu monitor, `S` menu setup, `/` quick search.

---

## 2. Melihat CPU, RAM, Disk per host

### CPU
1. `Monitor → All hosts → server-a` → scroll ke service **`CPU utilization`** dan **`CPU load`**.
2. Klik service → muncul grafik RRD 4 jam / 25 jam / 8 hari / 35 hari / 400 hari.
3. `CPU utilization` memecah ke **user / system / wait / steal / guest**.
   - `user` tinggi terus = aplikasi konsumsi berat.
   - `wait` tinggi = I/O bottleneck (disk/net).
   - `steal` tinggi di VM = hypervisor overcommit.
4. `CPU load` adalah Unix load average (1m / 5m / 15m). Rule of thumb: load > jumlah core = saturasi.

### RAM
Service **`Memory`** menampilkan:
- **RAM used**
- **Swap used**
- **Committed**, **Shared**, **Buffers**, **Cached**

Threshold default WARN 80% / CRIT 90% of total (kita akan tuning di bagian 3).

### Disk
Tiap mountpoint dimonitor sebagai **`Filesystem /`**, **`Filesystem /var`**, dst.
- Metrik: **% used**, **trend growth**, **inodes used**.
- Default: WARN 80 %, CRIT 90 %.

### Network
**`Interface eth0`** menampilkan throughput in/out, errors, discards. Berguna untuk cek saturasi bandwidth.

---

## 3. Mengatur threshold (WARN / CRIT)

Checkmk memakai sistem **Rules** — threshold diterapkan via rule yang bisa di-scope ke semua host, label tertentu, atau hostname spesifik.

### Contoh: CPU util WARN 70% / CRIT 90% untuk semua host

1. `Setup → Services → Service monitoring rules → CPU utilization on Linux/Unix`.
2. **Create rule in folder: Main**.
3. Set:
   - **Total CPU utilization** → Warning at: `70.0 %`, Critical at: `90.0 %`.
   - **Conditions → Host labels**: kosong (artinya semua host), atau isi `os:linux`.
4. Save → **Activate changes**.

### Contoh: Memory CRIT 85% khusus `server-a`

1. `Setup → Services → Service monitoring rules → Main memory usage for Linux`.
2. Create rule:
   - **Levels for RAM**: Warning `75%`, Critical `85%`.
   - **Conditions → Explicit hosts**: `server-a`.
3. Save → Activate.

### Contoh: Filesystem / — alert growth rate

1. `Setup → Services → Service monitoring rules → Filesystems (used space and growth)`.
2. Aktifkan **Trend levels for used space growth** = 5% per 24h WARN, 10% per 24h CRIT.
   → Akan alert jika disk tumbuh cepat meskipun belum penuh.
3. Save → Activate.

> Prinsip: **rule paling spesifik (match paling atas di daftar) menang**. Urutan rule bisa diatur di halaman rule.

---

## 4. Memantau service spesifik

### 4a. Systemd service
Otomatis: jika service gagal (`Failed=yes`), Checkmk menjadikannya CRIT.
Untuk men-target service spesifik (mis. `nginx.service` harus selalu active):

1. `Setup → Services → Service monitoring rules → Systemd single services`.
2. Create rule:
   - **Service pattern**: `nginx.service`
   - **States**: active → OK, failed → CRIT, inactive → WARN.
3. Apply ke host dengan label `service:nginx`.
4. Activate.

### 4b. Docker
Install paket **`mk_docker`** di Server A/B:

```bash
# Di Server A (Ubuntu dengan Docker):
sudo cp /usr/lib/check_mk_agent/plugins/mk_docker.py /usr/lib/check_mk_agent/plugins/60/
sudo pip3 install docker
```

Atau lewat Web UI: `Setup → Agents → Linux → Bakery → Docker monitoring` (hanya Enterprise/Cloud). Untuk Raw: copy plugin manual seperti di atas.

Setelah itu Checkmk auto-discover: jumlah container, image, status, konsumsi CPU/RAM per container.

### 4c. MySQL / MariaDB
```bash
# Di server MySQL:
sudo cp /usr/lib/check_mk_agent/plugins/mk_mysql /usr/lib/check_mk_agent/plugins/60/
sudo tee /etc/check_mk/mysql.cfg <<EOF
[client]
user=monitor
password=SECRET
EOF
sudo chmod 600 /etc/check_mk/mysql.cfg
```

Buat user `monitor` di MySQL:
```sql
CREATE USER 'monitor'@'localhost' IDENTIFIED BY 'SECRET';
GRANT PROCESS, REPLICATION CLIENT, SELECT ON *.* TO 'monitor'@'localhost';
```

Discover ulang → service `Mysql Version`, `Mysql InnoDB IO`, `Mysql Sessions`, dll.

### 4d. HTTP / TCP reachability (tanpa agent)

Kadang Anda ingin cek "apakah website masih hidup".

1. `Setup → Services → HTTP, TCP, Email, ... → Check HTTP service`.
2. Buat rule:
   - **Service name**: `HTTPS my-app`
   - **Host**: `my-app.example.com` (bisa beda dari host target; Checkmk men-check dari server)
   - **Expected response**: `200 OK`
   - **Certificate**: validasi, WARN 14 hari sebelum expire.

---

## 5. Membuat dashboard khusus Server A+B

1. `Customize → Dashboards → Add dashboard`.
2. Isi: **Name**: `server-a-b`, **Title**: `Servers A & B`, **Visibility**: public / user sendiri.
3. Tambah dashlet (klik **Add dashlet**):
   - **Host statistics** → filter hostname regex `^server-[ab]$`.
   - **Single metric** (mis. `CPU utilization`) → pilih host A, size 6×4.
   - **Graph** → host A, service `Memory`, ukuran 6×4.
   - **Event history** → filter host `server-a, server-b`.
4. Klik **Save**. Akses via `Monitor → Dashboards → Servers A & B`.

Tips: Gunakan **Host labels** (`env:prod`, `team:infra`) agar filter dashboard tidak perlu hardcoded hostname.

---

## 6. Notifikasi email / Slack / Telegram

Checkmk punya banyak cara. Contoh umum:

### 6a. Email
Sudah dibahas di `INSTALLATION.md` §9.

### 6b. Slack (Incoming Webhook)
1. Di Slack: buat "Incoming Webhook" → copy URL (mis. `https://hooks.slack.com/services/T00/B00/xxx`).
2. Checkmk: `Setup → Notifications → Notification rule → New rule`.
3. **Notification method**: `Slack`. Masukkan webhook URL.
4. **Contact selection**: pilih user yang punya atribut "Slack" (atau "all users").
5. **Conditions**: misal filter `Host in (server-a, server-b)` dan `Service state = CRIT`.
6. Save → Activate.

### 6c. Telegram (custom script)
Bikin script `notify-telegram.py` dan taruh di `/omd/sites/cmk/local/share/check_mk/notifications/`:

```python
#!/usr/bin/env python3
import os, urllib.parse, urllib.request
TOKEN = "xxx:yyy"
CHAT  = "123456789"
msg = f"[{os.environ['NOTIFY_HOSTNAME']}] {os.environ.get('NOTIFY_SERVICEDESC','Host')} -> {os.environ.get('NOTIFY_SERVICESTATE', os.environ.get('NOTIFY_HOSTSTATE'))}\n{os.environ.get('NOTIFY_SERVICEOUTPUT','')}"
urllib.request.urlopen(
    f"https://api.telegram.org/bot{TOKEN}/sendMessage",
    urllib.parse.urlencode({"chat_id": CHAT, "text": msg}).encode(),
)
```

```bash
chmod +x notify-telegram.py
# Di Web UI: Setup -> Notifications -> Add rule -> Notification method: "notify-telegram"
```

### Rule escalation contoh
- 0–5 menit CRIT: notify ke Slack channel #ops.
- >5 menit CRIT: notify via SMS (Twilio).
- >30 menit CRIT: escalation ke manager.

Semua diatur via multiple notification rule dengan kondisi **"Duration of problem"**.

---

## 7. Downtime & acknowledge

- **Planned maintenance** — `Monitor → Host → Commands → Schedule downtime` → alert disenyapkan selama window.
- **Acknowledge** — saat alert aktif, klik service → `Commands → Acknowledge` → alert tidak menotifikasi ulang sampai state berubah atau di-"remove acknowledgement".

---

## 8. Laporan performa historis

- **Klik service → tab `Service` → `Graph`**: pilih range (4h / 25h / 8d / 35d / 400d).
- Export PNG: klik icon camera.
- Export CSV metrik: klik service → `Metrics` → `Export as CSV`.
- API (REST):
  ```bash
  curl -s -u automation:SECRET \
    "http://host:5000/cmk/check_mk/api/1.0/domain-types/metric/actions/get/invoke" \
    -H 'Content-Type: application/json' \
    -d '{"host_name":"server-a","service_description":"CPU utilization","type":"single_metric","metric_id":"util","time_range":{"start":"2026-04-10T00:00:00Z","end":"2026-04-17T00:00:00Z"}}'
  ```

Panduan lengkap integrasi (Bearer, status service, `metric_id` / `graph_id`, chatbot): [REST-API-INTEGRATION.md](REST-API-INTEGRATION.md).

Automation user dibuat di `Setup → Users → Add user` dengan role `admin` + **Automation secret**.

---

## 9. Extending: plugin custom

Contoh: cek apakah folder `/data/uploads` berukuran <100 GB di Server A.

### 9a. Bikin skrip sederhana di Server A
```bash
sudo mkdir -p /usr/lib/check_mk_agent/local
sudo tee /usr/lib/check_mk_agent/local/check_uploads <<'EOF'
#!/bin/bash
SIZE=$(du -sb /data/uploads 2>/dev/null | awk '{print $1}')
MAX=$((100*1024*1024*1024))       # 100 GiB
WARN=$((80 *1024*1024*1024))
if   [ "$SIZE" -gt "$MAX"  ]; then STATE=2;
elif [ "$SIZE" -gt "$WARN" ]; then STATE=1;
else STATE=0; fi
echo "$STATE Uploads_Size size_bytes=$SIZE;$WARN;$MAX;0; Uploads folder = $((SIZE/1024/1024/1024)) GiB"
EOF
sudo chmod +x /usr/lib/check_mk_agent/local/check_uploads
```

Format output local check:
```
<state>  <item-name>  <metric>=<value>;<warn>;<crit>;<min>;<max>  <human text>
```

### 9b. Discover di Checkmk
`Monitor → server-a → Discovery → Full scan → Fix all → Activate`.

Service baru `Uploads_Size` muncul, ikut grafik, ikut notifikasi, ikut dashboard. Tanpa coding plugin penuh!

---

## Ringkas — skenario Anda (Server A + B)

1. **Persiapan sekali**:
   - `docker compose up -d` di host Checkmk.
   - Set password via `.env`.
2. **Tambah Server A (pull)**:
   - Install agent .deb.
   - Web UI → Add host → `server-a` (192.168.1.21) → Save + Discovery → Fix all → Activate.
3. **Tambah Server B (push)**:
   - Install agent .rpm.
   - Web UI → Add host → `server-b`, mode Push.
   - Di Server B: `cmk-agent-ctl register …`.
   - Activate changes.
4. **Tuning**:
   - Rule CPU 70/90, RAM 75/85, Filesystem trend 5%/10%.
5. **Notifikasi**:
   - Email ke tim ops (5 menit grace).
   - Slack untuk CRIT.
6. **Dashboard**:
   - Custom dashboard "Servers A & B".
7. **Operasional harian**:
   - Pantau `Monitor → Current problems`.
   - Schedule downtime sebelum maintenance.
   - `make backup` mingguan.

Selesai — infrastruktur monitoring Anda siap pakai.
