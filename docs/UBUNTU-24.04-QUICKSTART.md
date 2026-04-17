# Quickstart Ubuntu 24.04 — dari nol sampai monitoring jalan

Panduan end-to-end khusus **Ubuntu 24.04 LTS (Noble Numbat)**. Ikuti urut.

Skenario contoh:

| Peran                            | Hostname       | IP contoh      | OS           |
| -------------------------------- | -------------- | -------------- | ------------ |
| Server Checkmk (jalankan Docker) | `checkmk-host` | `192.168.1.10` | Ubuntu 24.04 |
| Server A (monitored)             | `server-a`     | `192.168.1.21` | Ubuntu 24.04 |
| Server B (monitored)             | `server-b`     | `192.168.1.22` | Ubuntu 24.04 |

---

## Bagian 1 — Host Checkmk (192.168.1.10)

### 1.1 Update sistem & install Docker

```bash
# Login ke host Checkmk
ssh user@192.168.1.10

# Update
sudo apt update && sudo apt upgrade -y

# Ubuntu 24.04 tidak menyertakan docker.io terbaru + compose v2 plugin.
# Pakai repo resmi Docker:
sudo apt install -y ca-certificates curl gnupg
sudo install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg | \
  sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg
sudo chmod a+r /etc/apt/keyrings/docker.gpg

echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] \
https://download.docker.com/linux/ubuntu $(lsb_release -cs) stable" | \
  sudo tee /etc/apt/sources.list.d/docker.list >/dev/null

sudo apt update
sudo apt install -y docker-ce docker-ce-cli containerd.io \
                    docker-buildx-plugin docker-compose-plugin

# Izinkan user Anda pakai docker tanpa sudo
sudo usermod -aG docker $USER
newgrp docker     # atau logout-login

# Verifikasi
docker --version
docker compose version
```

### 1.2 Siapkan folder proyek

Kalau folder ini masih di laptop (`/Users/borneo/Roots/CheckMK`), salin ke host:

```bash
# Dari laptop:
rsync -avz /Users/borneo/Roots/CheckMK/ user@192.168.1.10:/opt/checkmk/

# Kalau sudah di host Ubuntu:
cd /opt/checkmk
ls
# docker-compose.yml  .env.example  Makefile  README.md  docs/ ...
```

### 1.3 Konfigurasi `.env`

```bash
cp .env.example .env
nano .env
```

Minimal ubah:

```env
CMK_PASSWORD=KataSandi-Panjang-Minimal-12Chr!
TZ=Asia/Jakarta
```

Biarkan `CMK_IMAGE=checkmk/check-mk-ultimate` (default, edisi trial Ultimate).

### 1.4 Jalankan Checkmk

```bash
docker compose up -d

# Tunggu ~30 detik lalu cek:
docker compose ps
# STATUS: Up (healthy)

docker exec -it checkmk-server omd status cmk
# Overall state:  running
```

### 1.5 Buka firewall Ubuntu 24.04 (UFW)

```bash
# Kalau UFW aktif:
sudo ufw allow 5000/tcp    # Web UI
sudo ufw allow 8000/tcp    # Agent receiver (push + TLS register)
sudo ufw reload
sudo ufw status
```

### 1.6 Login ke Web UI

Buka browser ke **`http://192.168.1.10:5000/cmk/`**

- User: `cmkadmin`
- Pass: dari `.env` (`CMK_PASSWORD`)

### 1.7 Aktifkan license Ultimate trial (opsional tapi direkomendasikan)

1. Daftar email di <https://checkmk.com/free-trial?product=self-hosted&platform=docker> → pilih **Ultimate**.
2. Dapat akses customer portal → request trial license → download `license.pem`.
3. Web UI Checkmk → `Setup → Maintenance → Licensing` → **Online verification** (masukkan kredensial portal) **atau** **Offline → Upload license file**.
4. Banner top-right akan tampilkan `Licensed · Ultimate · trial · 30 days left`.

---

## Bagian 2 — Server A (pull mode, paling umum di LAN)

### 2.1 Install agent di Server A

```bash
ssh user@192.168.1.21

# Download paket .deb langsung dari host Checkmk.
# (URL di-generate otomatis saat container start; versi tergantung Anda.)
curl -OJ http://192.168.1.10:5000/cmk/check_mk/agents/check_mk_agent.deb

# Install
sudo apt install -y ./check-mk-agent_*.deb

# Verifikasi service agent
sudo systemctl status check-mk-agent.socket
# Active: active (listening) - port 6556

# Tes lokal
echo '' | sudo ss -ltnp | grep 6556
```

> Di Ubuntu 24.04, agent Checkmk otomatis pakai **systemd socket activation** → tidak ada daemon idle, hemat resource.

### 2.2 Registrasi TLS (direkomendasikan Ultimate)

Edisi Ultimate memakai **Agent Bakery** yang mewajibkan TLS. Daftarkan Server A:

```bash
sudo cmk-agent-ctl register \
    --server 192.168.1.10:8000 \
    --site cmk \
    --hostname server-a \
    --user cmkadmin \
    --password 'KataSandi-Panjang-Minimal-12Chr!' \
    --trust-cert

# Output akhir:
# Registration complete.

sudo cmk-agent-ctl status
```

### 2.3 Firewall Server A

```bash
# Hanya izinkan host Checkmk yang boleh konek ke port 6556
sudo ufw allow from 192.168.1.10 to any port 6556 proto tcp
sudo ufw reload
```

### 2.4 Tambahkan Server A di Web UI

1. `Setup → Hosts → Add host`
2. Isi:
   - **Hostname**: `server-a`
   - **IPv4 address**: `192.168.1.21`
   - Biarkan monitoring agents default ("Configured API integrations and Checkmk agent").
   - (Opsional) **Labels**: `os:ubuntu-24.04`, `env:prod`.
3. Klik **Save & run service discovery**.
4. Muncul daftar service — klik **Fix all** lalu **Accept all**.
5. Klik banner kuning **X changes → Activate on selected sites**.

Server A sekarang muncul hijau di `Monitor → All hosts`.

---

## Bagian 3 — Server B (push mode, kalau server di balik NAT/firewall)

Pakai push kalau dari host Checkmk **tidak bisa** akses Server B (misal Server B di cloud provider berbeda, hanya outbound).

### 3.1 Install agent di Server B

Identik dengan 2.1:

```bash
ssh user@192.168.1.22
curl -OJ http://192.168.1.10:5000/cmk/check_mk/agents/check_mk_agent.deb
sudo apt install -y ./check-mk-agent_*.deb
```

### 3.2 Tambah host (mode Push) di Web UI dulu

1. `Setup → Hosts → Add host`:
   - Hostname: `server-b`
   - IP: kosong
   - **Monitoring agents → Checkmk agent**: pilih **"Configured API integrations and Checkmk agent"**.
2. `Setup → Agents → Access to agents → Push agents` → buat rule:
   - **Explicit hosts**: `server-b`
   - **Push agent connection**: enabled.
3. Save → **Activate changes**.

### 3.3 Registrasi dari Server B

```bash
sudo cmk-agent-ctl register \
    --server 192.168.1.10:8000 \
    --site cmk \
    --hostname server-b \
    --user cmkadmin \
    --password 'KataSandi-Panjang-Minimal-12Chr!' \
    --trust-cert

sudo cmk-agent-ctl status
# mode: push  state: operational
```

Agent akan **push** data ke host Checkmk tiap 60 detik. Server B tidak perlu membuka port apapun.

### 3.4 Discovery + Activate

`Monitor → server-b → Service configuration → Fix all → Activate changes`.

---

## Bagian 4 — Verifikasi akhir

```bash
# Di host Checkmk:
docker exec -it -u cmk checkmk-server cmk -v server-a server-b
# Menampilkan status tiap check per host.

# Di Web UI:
#   Monitor → Overview → All hosts
#   → server-a: UP, 14 OK
#   → server-b: UP, 13 OK
```

Klik salah satu host → service **Memory** → grafik muncul dalam 1-2 menit. CPU, disk, network idem.

---

## Bagian 5 — Setup lanjutan khas Ubuntu 24.04

### 5.1 Monitor systemd service tertentu (mis. `ssh.service`, `nginx.service`)

`Setup → Services → Service monitoring rules → Systemd single services` → create:

- **Services to monitor (regex)**: `^(ssh|nginx|cron)\.service$`
- **States**: active→OK, inactive→WARN, failed→CRIT.
- **Conditions**: label `os:ubuntu-24.04`.
- Activate.

### 5.2 Monitor paket keamanan (apt unattended-upgrades)

Install plugin `mk_apt` (sudah termasuk di agent .deb, tinggal aktifkan):

```bash
# Di Server A dan B:
sudo mkdir -p /etc/check_mk
sudo ln -sf /usr/lib/check_mk_agent/plugins/mk_apt \
           /usr/lib/check_mk_agent/plugins/3600/mk_apt   # jalankan tiap jam
```

Discover ulang di Web UI → muncul service `APT Updates` (jumlah update tersedia + security updates).

### 5.3 Monitor Docker containers di Server A/B (kalau ada)

```bash
# Di host target yang menjalankan Docker:
sudo apt install -y python3-docker
sudo mkdir -p /usr/lib/check_mk_agent/plugins/300
sudo cp /usr/lib/check_mk_agent/plugins/mk_docker.py \
        /usr/lib/check_mk_agent/plugins/300/mk_docker.py
```

Discover → muncul service per container: status, CPU, memory, restart count.

### 5.4 Backup otomatis ke `/opt/checkmk/backups/`

```bash
# Cron di host Docker:
echo "0 3 * * * cd /opt/checkmk && /usr/bin/make backup >> /var/log/checkmk-backup.log 2>&1" | \
  sudo tee /etc/cron.d/checkmk-backup

# Opsional: rotasi (simpan 14 backup terakhir)
echo "30 3 * * * find /opt/checkmk/backups -name '*.tar.gz' -mtime +14 -delete" | \
  sudo tee -a /etc/cron.d/checkmk-backup
```

---

## Troubleshooting khas Ubuntu 24.04

| Gejala                                                                 | Penyebab & solusi                                                                           |
| ---------------------------------------------------------------------- | ------------------------------------------------------------------------------------------- |
| `docker compose up` error **"permission denied /var/run/docker.sock"** | Belum masuk grup docker. `sudo usermod -aG docker $USER && newgrp docker`.                  |
| Port 5000 sudah dipakai (AirPlay/macOS, atau service lain)             | Edit `.env`: `CMK_HTTP_PORT=5080`. Akses `http://host:5080/cmk/`.                           |
| `cmk-agent-ctl register` error **"self-signed certificate"**           | Tambahkan `--trust-cert`. Sertifikat di-generate otomatis saat site dibuat.                 |
| Ubuntu 24.04 **AppArmor** memblokir agent plugin                       | `sudo aa-disable /usr/bin/check_mk_agent` atau buat profile. Umumnya tidak perlu.           |
| Agent `.deb` **"needs python3"**                                       | `sudo apt install -y python3` (Ubuntu 24.04 sudah punya 3.12 default).                      |
| Waktu host & container beda                                            | Tambah `TZ=Asia/Jakarta` di `.env` (sudah default). Cek: `docker exec checkmk-server date`. |
| UFW aktif tapi UI tak bisa diakses                                     | `sudo ufw status` → pastikan 5000/tcp allowed.                                              |

---

## Cheatsheet perintah

```bash
# ==== Host Checkmk ====
cd /opt/checkmk
make up            # start
make down          # stop
make logs          # tail log
make status        # cek omd status
make shell         # shell root ke container
make site-shell    # shell sebagai user 'cmk'
make password      # reset password cmkadmin (dari .env)
make backup        # backup ke ./backups
make update        # pull image baru + recreate

# ==== Server target (A/B) ====
sudo systemctl status check-mk-agent.socket
sudo cmk-agent-ctl status
sudo cmk-agent-ctl register --server <cmk-host>:8000 --site cmk ...
sudo journalctl -u check-mk-agent@* -f    # log agent
check_mk_agent | head -40                  # output mentah agent
```

Selesai — monitoring Server A & B dari host Ubuntu 24.04 sudah siap. Lanjut ke [MONITORING-GUIDE.md](MONITORING-GUIDE.md) untuk tuning threshold, dashboard, dan notifikasi.
