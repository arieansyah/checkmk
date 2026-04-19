# Integrasi REST API Checkmk (chatbot, metrik, status service)

Dokumen ini merangkum cara memanggil **REST API Checkmk** dari aplikasi eksternal — misalnya **chatbot** yang menjawab pertanyaan tentang CPU load, RAM, atau status service. Materi ini melengkapi [MONITORING-GUIDE.md](MONITORING-GUIDE.md) (penggunaan UI) dan mengacu pada spesifikasi OpenAPI resmi: [The Checkmk REST API](https://docs.checkmk.com/latest/en/rest_api.html).

---

## Daftar isi

1. [Konsep singkat](#1-konsep-singkat)
2. [URL dasar & versi API](#2-url-dasar--versi-api)
3. [Autentikasi](#3-autentikasi)
4. [Cara 1: status & output check terakhir (disarankan untuk chatbot)](#4-cara-1-status--output-check-terakhir-disarankan-untuk-chatbot)
5. [Cara 2: data metrik time series (RRD)](#5-cara-2-data-metrik-time-series-rrd)
6. `[metric_id` vs `graph_id](#6-metric_id-vs-graph_id)`
7. [Parameter `reduce` & `time_range](#7-parameter-reduce--time_range)`
8. [Endpoint `metric/actions/filter/invoke](#8-endpoint-metricactionsfilterinvoke)`
9. [Contoh: host Kibana, service CPU load](#9-contoh-host-kibana-service-cpu-load)
10. [Keamanan & operasional](#10-keamanan--operasional)
11. [Referensi](#11-referensi)

---

## 1. Konsep singkat

| Kebutuhan                                                                | Pendekatan API                                                                              |
| ------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------- |
| Jawaban singkat: OK/WARN/CRIT + teks check terakhir (load, memory, dll.) | `POST .../domain-types/service/collections/all` dengan kolom `plugin_output`, `state`, dll. |
| Angka historis / grafik (load1, utilisasi CPU, dll.)                     | `POST .../domain-types/metric/actions/get/invoke` dengan `metric_id` atau `graph_id`.       |

**Catatan:** Kode HTTP sukses tidak selalu berarti “efek bisnis” sudah benar; untuk operasi konfigurasi, verifikasi di UI atau lewat query status. Untuk baca metrik/status, cukup periksa body JSON.

---

## 2. URL dasar & versi API

Polanya:

```text
http(s)://<HOST>:<PORT>/<SITE>/check_mk/api/<VERSI_API>/
```

Contoh (Docker default di proyek ini, sitenya sering `cmk`):

```text
http://[HOST]/cmk/check_mk/api/1.0/
```

- `**SITE**`: nama site OMD (folder di bawah `/omd/sites/`), mis. `cmk`.
- `**VERSI_API**`: biasanya `1.0` — harus sama dengan yang tertera di dokumentasi OpenAPI di server Anda (**Help → Developer resources → REST API documentation**).

Dokumentasi interaktif biasanya di:

```text
http(s)://<HOST>:<PORT>/<SITE>/check_mk/api/doc/
```

Anda juga bisa menyimpan export OpenAPI ke file (mis. `openapi-doc.yaml` di root repo) untuk dibaca offline.

---

## 3. Autentikasi

Untuk skrip atau backend chatbot, gunakan **user otomasi** (automation user) dan header:

```http
Authorization: Bearer <username> <automation_secret>
Accept: application/json
```

Contoh:

```http
Authorization: Bearer automation s3cr3t….
```

Pastikan role/izin user tersebut mengizinkan akses ke endpoint Monitoring yang Anda pakai.

**Jangan** menyimpan secret di repositori Git; pakai variabel lingkungan atau secret manager.

---

## 4. Cara 1: status & output check terakhir (disarankan untuk chatbot)

**Endpoint:** `POST /domain-types/service/collections/all`

Body memakai filter Livestatus bentuk nested (sama seperti di OpenAPI). Kolom tersedia mengikuti tabel `services` (lihat deskripsi panjang di OpenAPI: `plugin_output`, `perf_data`, `state`, `description`, dll.).

Contoh minimal: host **Kibana**, service **CPU load** (nama harus **persis** seperti di Monitor):

```json
{
  "sites": ["cmk"],
  "host_name": "Kibana",
  "columns": [
    "host_name",
    "description",
    "state",
    "plugin_output",
    "perf_data",
    "last_check"
  ],
  "query": {
    "op": "and",
    "expr": [
      {"op": "=", "left": "host_name", "right": "Kibana"},
      {"op": "=", "left": "description", "right": "CPU load"}
    ]
  }
}
```

**State service:** `0` = OK, `1` = WARN, `2` = CRIT, `3` = UNKNOWN (sesuai konvensi Checkmk/Livestatus).

`plugin_output` dan `perf_data` cocok untuk di-format ke jawaban chatbot tanpa mengetahui `metric_id`.

---

## 5. Cara 2: data metrik time series (RRD)

**Endpoint (antarmuka yang didukung untuk “Get a graph”):**

```http
POST /domain-types/metric/actions/get/invoke
Content-Type: application/json
```

Isi body mengikuti skema `Get` di OpenAPI: discrimator field `**type**`:

| `type`             | Field wajib tambahan                                          |
| ------------------ | ------------------------------------------------------------- |
| `single_metric`    | `host_name`, `service_description`, `metric_id`, `time_range` |
| `predefined_graph` | `host_name`, `service_description`, `graph_id`, `time_range`  |

Field opsional yang umum: `site` (disarankan di lingkungan besar), `reduce` (`min` | `max` | `average`).

Contoh `**single_metric**` (load rata-rata 1 menit):

```json
{
  "type": "single_metric",
  "host_name": "Kibana",
  "service_description": "CPU load",
  "site": "cmk",
  "metric_id": "load1",
  "reduce": "average",
  "time_range": {
    "start": "2026-04-19T10:00:00",
    "end": "2026-04-19T10:30:00"
  }
}
```

Contoh `**predefined_graph**` (semua kurva pada grafik CPU load):

```json
{
  "type": "predefined_graph",
  "host_name": "Kibana",
  "service_description": "CPU load",
  "site": "cmk",
  "graph_id": "cpu_load",
  "reduce": "average",
  "time_range": {
    "start": "2026-04-19T10:00:00",
    "end": "2026-04-19T10:30:00"
  }
}
```

Format waktu di contoh OpenAPI server bisa menyertakan fraksi detik; sesuaikan dengan yang diterima instalasi Anda.

---

## 6. `metric_id` vs `graph_id`

- `**metric_id**`: mengidentifikasi **satu** deret metrik (satu kurva). Diperoleh dari UI:
  1. **Monitor** → pilih host → klik service (mis. **CPU load**).
  2. Buka opsi tampilan (**Display** / modify display options).
  3. Aktifkan **Show internal graph and metric IDs** (nama dapat sedikit berbeda per versi).
  4. Di legenda atau bagian **Service metrics**, baca ID — mis. untuk CPU load Linux umum: `load1`, `load5`, `load15`.
- `**graph_id`**: mengidentifikasi **grafik predefined** (banyak metrik). Judul grafik di UI biasanya menampilkan teks seperti `(Graph ID: cpu_load)` — contoh nyata untuk service CPU load: `**cpu_load`\*\*.

**Jangan mencampur:** untuk body `single_metric` jangan mengisi `graph_id` sebagai pengganti `metric_id`; gunakan `predefined_graph` jika Anda ingin `graph_id`.

---

## 7. Parameter `reduce` & `time_range`

- `**reduce`**: cara merangkum titik data di dalam `**time_range**`. Nilai yang valid: `**min**`, `**max**`, `**average\*\*`— bukan`avg`.
- `**time_range**`: rentang sampel dari penyimpanan metrik. Untuk angka yang **mendekati** kondisi terbaru, gunakan rentang **pendek** (beberapa menit terakhir) di akhir periode yang Anda pedulikan.

Jika yang dibutuhkan adalah **teks check terakhir** persis seperti di layar service, utamakan endpoint `**service/collections/all`\*\* (`plugin_output`), bukan endpoint metrik.

---

## 8. Endpoint `metric/actions/filter/invoke`

Endpoint ini ada di OpenAPI dengan label **Metric (internal)** — dapat berubah tanpa pemberitahuan; dokumentasi resmi mengarahkan ke `**metric/actions/get/invoke`\*\* untuk antarmuka yang lebih stabil.

Jika tetap memakai `filter/invoke` dengan `type: single_metric`, skema meminta `**metric_id**` dan objek `**filter**` (mis. `siteopt`, `host`, `service`), **bukan** menyalin seluruh contoh panjang dari dokumen (hostregex, host_labels, dll.) kecuali Anda benar-benar membutuhkannya — semua bagian filter di-**AND**-kan.

---

## 9. Contoh: host Kibana, service CPU load

Sesuai tampilan service **CPU load** (grafik “CPU Load - … (Graph ID: cpu_load)”):

| Kebutuhan               | Nilai tipikal                                 |
| ----------------------- | --------------------------------------------- |
| `service_description`   | `CPU load` (sesuaikan kapitalisasi dengan UI) |
| `graph_id` (predefined) | `cpu_load`                                    |
| `metric_id` (single)    | `load1`, `load5`, `load15`                    |

Alur integrasi chatbot yang praktis:

1. Panggil `**service/collections/all`\*\* untuk menjawab “bagaimana CPU load Kibana?” dengan `plugin_output` + `state`.
2. Jika perlu grafik/angka historis, panggil `**metric/actions/get/invoke**` dengan `load1` / `load5` / `load15` atau `graph_id` `**cpu_load**`.

---

## 10. Keamanan & operasional

- Gunakan **HTTPS** di produksi agar `Authorization` dan payload tidak bocor di jaringan.
- Gunakan **automation user** dengan secret panjang; batasi izin seminimal mungkin.
- Rotasi secret jika pernah terpapar (log, chat, repo).
- `**curl`:\*\* sertakan skema `http://` atau `https://` pada URL lengkap.

---

## 11. Referensi

- [The Checkmk REST API (User Guide)](https://docs.checkmk.com/latest/en/rest_api.html)
- Dokumentasi OpenAPI / ReDoc di site Anda: **Help → Developer resources → REST API documentation**
- Panduan monitoring harian: [MONITORING-GUIDE.md](MONITORING-GUIDE.md) (§ laporan / metrik)
- [Livestatus — referensi filter](https://docs.checkmk.com/latest/en/livestatus_references.html) (untuk membangun `query` pada endpoint status)
