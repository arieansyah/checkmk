# Install Agent di Server A & Server B

Tutorial ini memakai contoh nyata:

| Server | Hostname | IP (contoh) | OS |
|---|---|---|---|
| Checkmk Server | `checkmk-host` | `192.168.1.10` | Ubuntu 24.04 (jalankan Docker) |
| Server A | `server-a` | `192.168.1.21` | Ubuntu 22.04 |
| Server B | `server-b` | `192.168.1.22` | Rocky Linux 9 (contoh RPM-based) |

> Ganti IP/hostname sesuai lingkungan Anda.

---

## Daftar Isi

1. [Pilih mode: Pull vs Push](#1-pilih-mode-pull-vs-push)
2. [Download paket agent dari server Checkmk](#2-download-paket-agent)
3. [Install agent di Server A (Ubuntu/Debian)](#3-install-di-server-a-ubuntu-debian)
4. [Install agent di Server B (RHEL/Rocky/CentOS)](#4-install-di-server-b-rhelrockycentos)
5. [Install agent di Windows (bonus)](#5-bonus-install-di-windows)
6. [Tambahkan host ke Checkmk (Pull mode)](#6-tambahkan-host-ke-checkmk-pull-mode)
7. [Tambahkan host via Push mode + TLS](#7-tambahkan-host-via-push-mode--tls)
8. [Discovery service otomatis](#8-discovery-service-otomatis)
9. [Activate changes](#9-activate-changes)
10. [Verifikasi monitoring berjalan](#10-verifikasi-monitoring-berjalan)
11. [Firewall & hardening](#11-firewall--hardening)

---

## 1. Pilih mode: Pull vs Push

| | **Pull (default)** | **Push** |
|---|---|---|
| Siapa inisiasi koneksi | Server Checkmk → Agent | Agent → Server Checkmk |
| Port | TCP 6556 di **target** | TCP 8000 di **Checkmk** |
| Cocok bila | Target bisa di-reach server Checkmk (LAN / VPN) | Target di balik NAT/firewall restrictif, hanya outbound |
| Setup | Install agent → daftar host | Install agent → `cmk-agent-ctl register` |
| TLS | Opsional (tapi direkomendasikan) | Wajib (terenkripsi by default) |

Dalam panduan ini kita pakai **Pull mode** untuk Server A, dan **Push mode** untuk Server B (supaya Anda tahu keduanya).

---

## 2. Download paket agent

Paket agent berada **di dalam container Checkmk** dan menyesuaikan versi server. Ada 2 cara:

### 2a. Via Web UI (paling mudah)
1. Buka `Setup → Agents → Windows, Linux, Solaris, AIX`.
2. Pilih OS target (Linux .deb / Linux .rpm / Windows .msi / dll).
3. Klik tombol download atau salin tautan.

Struktur URL paket biasanya:
```
http://<ip-host>:5000/cmk/check_mk/agents/check-mk-agent_<versi>.deb
http://<ip-host>:5000/cmk/check_mk/agents/check-mk-agent-<versi>.x86_64.rpm
http://<ip-host>:5000/cmk/check_mk/agents/windows/check_mk_agent.msi
```

### 2b. Via Makefile (bulk copy ke host Docker)
Di host Docker (tempat `docker-compose.yml` berada):

```bash
make agent-linux        # salin .deb & .rpm ke ./agents/
make agent-windows      # salin .msi ke ./agents/
ls -lh agents/
```

Lalu transfer ke Server A/B:

```bash
scp agents/check-mk-agent_*.deb user@192.168.1.21:/tmp/
scp agents/check-mk-agent-*.rpm user@192.168.1.22:/tmp/
```

---

## 3. Install di Server A (Ubuntu/Debian)

SSH ke Server A:

```bash
ssh user@192.168.1.21
```

### 3a. Instal paket
```bash
cd /tmp
sudo apt install -y ./check-mk-agent_*.deb
```

Atau tanpa men-download dulu, langsung dari server Checkmk:

```bash
curl -O http://192.168.1.10:5000/cmk/check_mk/agents/check-mk-agent_2.4.0p1-1_all.deb
sudo apt install -y ./check-mk-agent_2.4.0p1-1_all.deb
```

Instalasi otomatis:
- Membuat user `cmk-agent`
- Menyiapkan **systemd socket** di port TCP **6556**
- Menyiapkan binary `cmk-agent-ctl` untuk registrasi TLS

### 3b. Verifikasi agent merespons
```bash
sudo systemctl status check-mk-agent.socket
# Active: active (listening)

# Coba dari Server A sendiri:
echo | nc 127.0.0.1 6556 | head -20
# Muncul output "check_mk" + data sistem (CPU, mem, df, dll)
```

### 3c. (Default) Agent **hanya** menerima koneksi terdaftar
Sejak versi 2.1+, agent datang dalam mode *"controller"* dan **menolak** request tanpa TLS registration. Untuk pull mode tanpa TLS (cara klasik):

```bash
# Nonaktifkan enforcement TLS agar port 6556 plain bisa dipakai server
sudo cmk-agent-ctl delete-all
sudo cmk-agent-ctl import-config --force   # opsional
```

Atau **lebih direkomendasikan**: tetap pakai TLS → daftar via `register` (lihat bagian [7](#7-tambahkan-host-via-push-mode--tls), prosesnya sama).

---

## 4. Install di Server B (RHEL/Rocky/CentOS)

SSH ke Server B:

```bash
ssh user@192.168.1.22

# Download paket RPM
curl -O http://192.168.1.10:5000/cmk/check_mk/agents/check-mk-agent-2.4.0p1-1.noarch.rpm

# Install
sudo dnf install -y ./check-mk-agent-*.rpm
# atau: sudo rpm -Uvh ./check-mk-agent-*.rpm
```

Lokasi file penting setelah install:
- Binary: `/usr/bin/check_mk_agent`, `/usr/bin/cmk-agent-ctl`
- Plugin folder: `/usr/lib/check_mk_agent/plugins/` (kustom) dan `/usr/lib/check_mk_agent/local/` (skrip Anda)
- Config: `/etc/check-mk-agent/`

Firewall (firewalld):

```bash
sudo firewall-cmd --permanent --add-port=6556/tcp
sudo firewall-cmd --reload
```

---

## 5. (Bonus) Install di Windows

1. Download `check_mk_agent.msi` dari `Setup → Agents → Windows`.
2. Double-click → Next → Install (atau `msiexec /i check_mk_agent.msi /qn`).
3. Service `CheckMKService` otomatis listen di port 6556.
4. Jika pakai TLS (rekomendasi), registrasi (PowerShell Admin):
   ```powershell
   & "C:\Program Files (x86)\checkmk\service\cmk-agent-ctl.exe" register `
     --server 192.168.1.10:8000 `
     --site cmk `
     --user cmkadmin --password 'YOUR_PASSWORD' `
     --hostname server-c `
     --trust-cert
   ```

---

## 6. Tambahkan host ke Checkmk (Pull mode)

Untuk **Server A** (pull, IP 192.168.1.21):

1. Buka Web UI → **`Setup → Hosts → Add host`**.
2. Isi form:
   - **Hostname**: `server-a`
   - **IPv4 address**: `192.168.1.21` (boleh kosong kalau DNS jalan)
   - **Monitoring agents → Checkmk agent / API integrations**: pilih **"Configured API integrations and Checkmk agent"** (default).
   - (Opsional) **Labels**: mis. `os:ubuntu`, `env:production` — berguna untuk filter.
3. Klik **Save & run service discovery**.
4. Checkmk akan menghubungi `192.168.1.21:6556`. Beberapa detik kemudian muncul daftar service yang terdeteksi (CPU load, CPU utilization, Memory, Filesystem /, /boot, Network interface eth0, Systemd services, dll).
5. Klik **Fix all** → **Accept all** untuk menambahkan semua service yang ditemukan.

---

## 7. Tambahkan host via Push mode + TLS

Untuk **Server B** (push). Skenario: Server B tidak bisa diakses dari Checkmk, tapi bisa outbound ke port 8000 Checkmk.

### 7a. Di Web UI Checkmk
1. `Setup → Hosts → Add host`:
   - Hostname: `server-b`
   - IP: boleh kosong (Checkmk tidak akan inisiasi koneksi)
   - **Monitoring agents → Checkmk agent / API integrations**: pilih **"Configured API integrations and Checkmk agent"**.
   - **Host → Connection mode**: **Push agent** (atau lewat rule `Setup → Agents → Push agent`).
2. Save → **Activate changes**.

### 7b. Di Server B
```bash
sudo cmk-agent-ctl register \
    --server 192.168.1.10:8000 \
    --site cmk \
    --hostname server-b \
    --user cmkadmin \
    --password 'YOUR_PASSWORD' \
    --trust-cert                 # pakai ini jika Checkmk pakai self-signed cert
```

Kalau sukses, output:
```
Registration complete.
```

Cek statusnya:
```bash
sudo cmk-agent-ctl status
# Connection: 192.168.1.10:8000 / site cmk
# Trust: ...   Registration: registered
```

Agent akan push data secara berkala (default setiap 60 detik).

---

## 8. Discovery service otomatis

Setelah host ditambahkan, Checkmk perlu men-"discover" service apa saja yang akan dimonitor:

1. `Setup → Hosts → <host> → klik ikon roda gigi → Service configuration` (atau tombol "Discovery" di halaman host).
2. Daftar muncul:
   - **Monitored services**: sudah aktif.
   - **Undecided services**: baru ditemukan, belum diputuskan.
   - **Vanished services**: sebelumnya ada, sekarang hilang.
3. Tekan **Fix all** untuk menerima undecided + menghapus vanished.

Tipikal service yang otomatis terdeteksi per host Linux:

| Service | Apa yang dimonitor |
|---|---|
| CPU load | Load average 1/5/15 menit |
| CPU utilization | Persentase user/system/iowait |
| Memory | RAM + swap used |
| Filesystem / | Kapasitas disk root |
| Filesystem /boot, /var | Per-mountpoint |
| Interface eth0 | Traffic in/out, error |
| Kernel Performance | Context switches, fork |
| Uptime | Server uptime |
| Number of threads | Total thread |
| Systemd services | Service yang gagal start |
| TCP Connections | Jumlah koneksi |

---

## 9. Activate changes

Setiap setelah menambah/ubah host atau service:

1. Klik banner kuning "**X pending changes**" di kanan atas.
2. Pilih sites yang akan di-apply (biasanya hanya `cmk`).
3. **Activate on selected sites**.

Tanpa langkah ini, konfigurasi tidak aktif — monitoring belum jalan.

---

## 10. Verifikasi monitoring berjalan

1. `Monitor → Overview → All hosts`.
2. Server A dan Server B seharusnya bertanda hijau **UP**.
3. Klik salah satu host → daftar service muncul, semua hijau **OK** (atau WARN/CRIT kalau ada yang bermasalah).
4. Klik service **Memory** → grafik RRD muncul (pertama kali kosong, grafik terbangun tiap menit).

Output command-line yang berguna:

```bash
# Dari host Checkmk:
docker exec -it -u cmk checkmk-server cmk -v --debug -II server-a  # discovery manual
docker exec -it -u cmk checkmk-server cmk -nv server-a            # dry-run check
docker exec -it -u cmk checkmk-server cmk -D server-a             # detail config host
```

---

## 11. Firewall & hardening

### Port yang terlibat
| Port | Arah | Pihak |
|---|---|---|
| 5000/tcp | inbound ke host Docker | Web UI |
| 8000/tcp | inbound ke host Docker | Agent push + TLS register |
| 6556/tcp | inbound ke target (Server A/B) | Pull agent |

### Contoh aturan UFW di Server A (pull mode)
```bash
# Hanya izinkan host Checkmk (192.168.1.10) yang konek ke agent
sudo ufw allow from 192.168.1.10 to any port 6556 proto tcp
sudo ufw reload
```

### Wajibkan TLS
- Pull mode: lakukan `cmk-agent-ctl register` supaya komunikasi 6556 terenkripsi.
- Push mode: otomatis TLS via port 8000.

### Non-root monitoring
Agent default berjalan sebagai user `cmk-agent` (tidak root). Untuk plugin yang butuh root (mis. baca `/proc/<pid>/*` service tertentu), pakai entry di `/etc/sudoers.d/`.

---

Selesai. Sekarang Server A & Server B sudah dimonitor. Lanjut ke **[MONITORING-GUIDE.md](MONITORING-GUIDE.md)** untuk baca grafik CPU/RAM, buat alert threshold, dan dashboard khusus.
