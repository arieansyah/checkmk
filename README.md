# Checkmk Self-Hosted (Docker) — Monitoring Server

Setup **Checkmk** self-hosted untuk memonitor resource (CPU, RAM, disk, network, service, dll) pada banyak server.
Proyek ini memakai **Docker Compose** sehingga instalasi cukup satu perintah.

> Ringkasan: kita jalankan **Checkmk Server** di satu host (melalui Docker), lalu pasang **Checkmk Agent** di setiap server yang ingin dimonitor (Server A, Server B, dst). Server mengambil data dari agent lewat TCP port 6556 (pull) atau agent push ke server via port 8000.

---

## Daftar Isi

1. [Analisa dari halaman free-trial Checkmk](#-analisa-singkat-halaman-free-trial-checkmk)
2. [Arsitektur](#-arsitektur)
3. [Prasyarat](#-prasyarat)
4. [Instalasi Cepat (TL;DR)](#-instalasi-cepat-tldr)
5. [Struktur Folder](#-struktur-folder-proyek)
6. **[⭐ Quickstart Ubuntu 24.04 (end-to-end)](docs/UBUNTU-24.04-QUICKSTART.md)**
7. [Getting Started umum — step-by-step](docs/INSTALLATION.md)
8. [Install Agent di Server A & B](docs/AGENT-SETUP.md)
9. [Panduan monitoring CPU/RAM/Disk/Service](docs/MONITORING-GUIDE.md)
10. [Integrasi REST API (chatbot, metrik)](docs/REST-API-INTEGRATION.md)
11. [Perintah `make` yang tersedia](#-perintah-make-helper)
12. [Troubleshooting](#-troubleshooting)

---

## Analisa singkat halaman free-trial Checkmk

Dari halaman [checkmk.com/free-trial?product=self-hosted&platform=docker](https://checkmk.com/free-trial?product=self-hosted&platform=docker):

| Hal                             | Catatan                                                                                                                                                                                                                   |
| ------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Edisi trial**                 | **Checkmk Ultimate** — self-hosted, **30 hari trial penuh**, setelahnya otomatis turun ke fitur terbatas (tetap bisa dipakai untuk monitor <750 service).                                                                 |
| **Platform Docker**             | Image resmi: `checkmk/check-mk-ultimate` (trial) — proyek ini default memakainya.                                                                                                                                         |
| **Edisi alternatif**            | `checkmk/check-mk-ultimatemt` (multi-tenant / MSP), `checkmk/check-mk-cloud`, `checkmk/check-mk-raw` (open source, gratis).                                                                                               |
| **Registrasi**                  | Trial butuh email di halaman checkmk.com (untuk download paket agent premium, misal ada). Image Docker bisa langsung di-pull tanpa login.                                                                                 |
| **Fitur kunci Ultimate vs Raw** | Agent bakery (build paket agent otomatis), reporting PDF terjadwal, SLA & availability report advanced, Event Correlation, predictive monitoring, service distribution, dashboard premium, REST API penuh, LDAP/SAML SSO. |

### Rekomendasi untuk project Anda

Proyek ini default memakai **Checkmk Ultimate (trial 30 hari)** karena Anda meminta edisi ultimate:

- ✅ Fitur lengkap: Agent Bakery, predictive levels, PDF report terjadwal, dashboard advanced.
- ✅ Dukungan penuh auto-discovery CPU, RAM, disk, network, Docker, MySQL, Nginx, dll.
- ✅ Agent push + TLS registration, REST API penuh.
- ⚠ Setelah 30 hari: fitur premium non-aktif, tapi monitoring tetap berjalan (mode "free after trial" — terbatas ~750 service / 25 host). Anda bisa:
  - Beli lisensi Ultimate, **atau**
  - Turun ke edisi **Raw** (gratis selamanya) dengan mengubah `CMK_IMAGE=checkmk/check-mk-raw` di `.env` lalu restore backup.

> Switch edisi: edit `.env` → ubah `CMK_IMAGE`, contoh:
>
> ```
> CMK_IMAGE=checkmk/check-mk-raw         # gratis selamanya
> CMK_IMAGE=checkmk/check-mk-ultimate    # trial / lisensi Ultimate (default)
> CMK_IMAGE=checkmk/check-mk-ultimatemt  # multi-tenant
> CMK_IMAGE=checkmk/check-mk-cloud       # Cloud
> ```
>
> Lalu: `make update`. Data site akan otomatis di-convert Checkmk saat startup.

---

## Arsitektur

```
┌─────────────────────────────────────────────┐
│   HOST DOCKER  (mis. VPS monitoring)        │
│                                              │
│   ┌───────────────────────────────────┐     │
│   │  Container: checkmk-server         │     │
│   │  - Apache + Nagios core + RRDTool  │     │
│   │  - Web UI  : :5000                 │     │
│   │  - Agent   : :8000 (receiver)      │     │
│   └───────────────────────────────────┘     │
└──────────────▲──────────────────▲───────────┘
               │ pull 6556        │ push 8000
               │ (TCP TLS)        │ (optional)
      ┌────────┴─────────┐  ┌─────┴────────┐
      │ Server A         │  │ Server B     │
      │ check-mk-agent   │  │ check-mk-agent│
      │ (CPU/RAM/disk…)  │  │              │
      └──────────────────┘  └──────────────┘
```

- **Pull mode** (default, paling umum): Checkmk server menginisiasi koneksi ke agent di port **6556**. Cocok kalau server monitoring & target berada di jaringan yang sama / bisa saling akses.
- **Push mode**: Agent yang mengirim data ke server (port **8000**). Cocok kalau target ada di balik NAT / firewall yang hanya outbound.

---

## Prasyarat

Di host yang akan menjalankan Checkmk server:

- **Ubuntu 24.04 LTS** (rekomendasi — jalur utama panduan ini). Distro lain (Debian, RHEL, Rocky, macOS) juga jalan.
- **Docker Engine ≥ 24** + **Docker Compose v2** (`docker compose ...`)
- RAM **min 2 GB** (disarankan 4 GB) dan 10 GB disk kosong
- Port **5000** dan **8000** terbuka (atau diubah di `.env`)

> 👉 Jika Anda di Ubuntu 24.04, **langsung ikuti [Quickstart Ubuntu 24.04](docs/UBUNTU-24.04-QUICKSTART.md)** — satu dokumen berurutan dari install Docker sampai monitoring Server A & B jalan.

Di setiap server target (Server A, B, …):

- Bisa dijangkau dari host Checkmk (ping / TCP 6556), **atau** bisa outbound ke port 8000 host Checkmk (push mode)
- Akses `sudo` untuk install agent

---

## Instalasi Cepat (TL;DR)

```bash
# 1. Masuk ke folder proyek
cd /Users/borneo/Roots/CheckMK

# 2. Siapkan file konfigurasi
cp .env.example .env
#   Edit .env — minimal ganti CMK_PASSWORD!

# 3. Nyalakan Checkmk
docker compose up -d
#   atau: make up

# 4. Cek status
docker compose ps
docker exec -it checkmk-server omd status cmk

# 5. Buka browser:
#     http://<ip-host>:5000/cmk/
#     Login : cmkadmin
#     Pass  : (sesuai .env → CMK_PASSWORD)
```

Setelah login, lanjut ke **[docs/INSTALLATION.md](docs/INSTALLATION.md)** untuk wizard awal, lalu **[docs/AGENT-SETUP.md](docs/AGENT-SETUP.md)** untuk memasang agent di Server A dan B.

---

## Struktur folder proyek

```
CheckMK/
├── docker-compose.yml         # Definisi container Checkmk
├── .env.example               # Template konfigurasi (disalin jadi .env)
├── .gitignore
├── Makefile                   # Shortcut perintah (make up / down / logs …)
├── README.md                  # File yang sedang Anda baca
├── agents/                    # (dibuat otomatis) file agent .deb/.rpm/.msi
├── backups/                   # Tempat `omd backup` menyimpan arsip
└── docs/
    ├── UBUNTU-24.04-QUICKSTART.md  # ⭐ End-to-end khusus Ubuntu 24.04
    ├── INSTALLATION.md             # Wizard awal Checkmk, buat user, dsb
    ├── AGENT-SETUP.md              # Pasang agent di Server A/B (Linux/Windows)
    └── MONITORING-GUIDE.md         # Baca grafik, buat alert, dashboard
```

---

## Perintah `make` helper

```bash
make help          # Lihat semua perintah
make init          # Salin .env.example -> .env, buat folder backups/
make up            # Start Checkmk
make down          # Stop Checkmk (volume aman, data tidak hilang)
make restart       # Restart container
make logs          # Tail log
make status        # Status OMD site (seharusnya "overall state: running")
make shell         # Shell root di container
make site-shell    # Shell sebagai user site (cmk) — banyak perintah admin di sini
make password      # Reset password cmkadmin dari .env
make url           # Tampilkan URL web UI
make agent-linux   # Copy paket agent .deb/.rpm ke ./agents/
make agent-windows # Copy agent .msi ke ./agents/
make backup        # omd backup ke ./backups/
make update        # Pull image baru lalu recreate
make clean         # HATI-HATI: hapus container + semua volume
```

---

## Troubleshooting

### 1. Tidak bisa akses `http://host:5000/cmk/`

```bash
docker compose ps              # pastikan STATUS = Up (healthy)
make logs                      # cek error
make status                    # harus "overall state: running"
# Pastikan port 5000 tidak ditutup firewall:
sudo ufw allow 5000/tcp        # Ubuntu
sudo firewall-cmd --add-port=5000/tcp --permanent && sudo firewall-cmd --reload  # RHEL
```

### 2. Lupa password `cmkadmin`

```bash
# Ubah CMK_PASSWORD di .env, lalu:
make password
```

### 3. Host tampil "Check_MK agent not responding"

- Pastikan agent sudah terinstall di target (lihat `docs/AGENT-SETUP.md`).
- Dari host Docker, cek konektivitas: `nc -vz <ip-target> 6556`.
- Jika TLS diaktifkan, host **harus** diregistrasi (`cmk-agent-ctl register …`).

### 4. Container restart terus

```bash
docker compose logs --tail=200 checkmk
# Umumnya: konflik port, kapasitas shm/tmpfs, atau password terlalu pendek (<12 karakter).
```

### 5. Ingin backup otomatis

```bash
# Taruh cron di host:
0 3 * * * cd /Users/borneo/Roots/CheckMK && /usr/bin/make backup >> /var/log/checkmk-backup.log 2>&1
```

---

## Lisensi & Catatan

- Default proyek ini: `checkmk/check-mk-ultimate` — trial 30 hari penuh, setelahnya auto turun ke mode "free after trial" (limit ~750 service / 25 host). Registrasi trial (opsional agar mendapat license file): <https://checkmk.com/free-trial?product=self-hosted&platform=docker>.
- `checkmk/check-mk-raw` dilisensikan **GPLv2** (free & open source, tanpa batas host) — alternatif kalau tidak butuh fitur Ultimate.
- Referensi resmi: <https://docs.checkmk.com/latest/en/introduction_docker.html>
