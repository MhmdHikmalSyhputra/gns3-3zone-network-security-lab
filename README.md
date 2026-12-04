# Enterprise 3-Zone Network Segmentation, Hardening & Packet Analysis Lab

![GNS3](https://img.shields.io/badge/Platform-GNS3-blue?style=flat-square)
![Cisco IOS](https://img.shields.io/badge/Switch-Cisco%20802.1Q-1BA0D7?style=flat-square)
![MikroTik](https://img.shields.io/badge/Router-MikroTik%20CHR-293239?style=flat-square)
![Ubuntu Server](https://img.shields.io/badge/Server-Ubuntu%2024.04-E95420?style=flat-square)
![Wireshark](https://img.shields.io/badge/Analysis-Wireshark-1679A7?style=flat-square)

Dokumentasi proyek simulasi infrastruktur jaringan dan keamanan berlapis (*Defense-in-Depth*) yang dibangun menggunakan **GNS3**. Proyek ini merancang arsitektur **3 Zona Keamanan** (*Client*, *Admin*, dan *Server/DMZ*) dengan isolasi Layer 2, penyaringan trafik *stateful* Layer 3, pengerasan (*hardening*) sistem operasi server Linux, serta validasi keamanan melalui simulasi serangan (*pentesting*) dan analisis paket (*packet sniffing*).

---

## Daftar Isi
- [Latar Belakang & Tujuan](#latar-belakang--tujuan)
- [Arsitektur & Topologi Jaringan](#arsitektur--topologi-jaringan)
- [Alokasi VLAN & Pengalamatan IP](#alokasi-vlan--pengalamatan-ip)
- [Implementasi Keamanan Berlapis](#implementasi-keamanan-berlapis)
  - [1. Layer 2 Isolation (CiscoSW1)](#1-layer-2-isolation-ciscosw1)
  - [2. Layer 3 Stateful Firewall (Mikrotik-1)](#2-layer-3-stateful-firewall-mikrotik-1)
  - [3. Server Hardening & Services (Ubuntu-Server-1)](#3-server-hardening--services-ubuntu-server-1)
- [Validasi Keamanan & Analisis Trafik](#validasi-keamanan--analisis-trafik)
- [Struktur Repositori](#struktur-repositori)
- [Pengembangan Lanjutan](#pengembangan-lanjutan)

---

## Latar Belakang & Tujuan
Infrastruktur jaringan tanpa segmentasi (*flat network*) rentan terhadap pergerakan lateral (*lateral movement*), penyadapan trafik lokal melalui *ARP Spoofing*, serta penyalahgunaan akses manajemen. Proyek ini bertujuan untuk:
1. Memisahkan *broadcast domain* pengguna umum, administrator, dan server layanan menggunakan standar **IEEE 802.1Q VLAN**.
2. Menerapkan prinsip *Least Privilege* dan *Zero-Trust* antar-segmen melalui **Stateful Firewall** pada router utama.
3. Melindungi layanan server internal menggunakan enkripsi **TLS 1.3**, autentikasi **SSH Public Key**, serta pembatasan akses tingkat host (**UFW** & **Fail2Ban**).
4. Memvalidasi efektivitas seluruh kontrol keamanan menggunakan **Nmap**, **Arpspoof**, dan **Wireshark**.

---

## Arsitektur & Topologi Jaringan

Jaringan menggunakan desain **Router-on-a-Stick (ROAS)** di mana satu tautan *trunk* 802.1Q menghubungkan router `Mikrotik-1` dengan distribusi switch `CiscoSW1`.

```text
                      [ NAT1 / Internet ]
                               | (Eth1 - DHCP WAN / Masquerade)
                        [ Mikrotik-1 ]
                               | (Eth2 - 802.1Q Trunk: VLAN 2, 3, 4)
                               |
                        [  CiscoSW1  ] (Et0/0)
             +-----------------+-----------------+
             | (Et0/2)         | (Et0/1)         | (Et0/3)
          VLAN 2            VLAN 3            VLAN 4
     [Debian-Client]    [Debian-Admin]    [Ubuntu-Server-1]
     192.168.21.8/29    192.168.21.0/29   192.168.21.16/29
```



---

## Alokasi VLAN & Pengalamatan IP

Setiap zona dialokasikan blok subnet ketat **`/29`** (maksimal 6 alamat IP *usable* per segmen) untuk meminimalkan permukaan serangan:

| Zona Keamanan | VLAN ID | Antarmuka Switch | Subnet IPv4 | Gateway Router | IP Endpoint & Metode |
| :--- | :---: | :--- | :--- | :--- | :--- |
| **WAN / Internet** | *Untagged* | `Mikrotik-1 (Eth1)` | Dinamis (NAT) | Gateway NAT1 | DHCP Client (Masquerade) |
| **Zona Admin** | `VLAN 3` | `CiscoSW1 (Et0/1)` | `192.168.21.0/29` | `192.168.21.1` | `192.168.21.2` (Statis) |
| **Zona Client** | `VLAN 2` | `CiscoSW1 (Et0/2)` | `192.168.21.8/29` | `192.168.21.9` | `192.168.21.10–.14` (DHCP) |
| **Zona Server (DMZ)** | `VLAN 4` | `CiscoSW1 (Et0/3)` | `192.168.21.16/29` | `192.168.21.17` | `192.168.21.21` (Statis) |

---

## Implementasi Keamanan Berlapis

### 1. Layer 2 Isolation (`CiscoSW1`)
* Pembuatan database VLAN terpisah (`VLAN 2 client`, `VLAN 3 admin`, `VLAN 4 server`).
* Konfigurasi *trunking* IEEE 802.1Q pada `Ethernet0/0` dengan pembatasan `allowed vlan 2,3,4`.
* Aktivasi `spanning-tree portfast` pada port akses endpoint (`Et0/1`–`Et0/3`).

### 2. Layer 3 Stateful Firewall (`Mikrotik-1`)
Evaluasi aturan filter RouterOS dijalankan secara berurutan (*top-down*):

| Rule | Chain | Sumber → Tujuan | Protokol & Port | Aksi | Kebijakan Keamanan |
| :---: | :--- | :--- | :--- | :---: | :--- |
| **`#0`** | `forward` | Semua Zona | `established,related` | `ACCEPT` | Mengizinkan paket balasan dari sesi komunikasi yang sah. |
| **`#1`** | `input` | Client → Router | TCP `22,23,80,443,8291` | `DROP` | Memblokir akses manajemen router (WinBox, SSH, WebFig) dari Client. |
| **`#2`** | `forward` | Client → Admin | Semua Protokol | `DROP` | Mengisolasi total segmen Admin dari akses maupun pemindaian Client. |
| **`#3`** | `forward` | Client → Server | TCP/UDP `53`, TCP `80,443` | `ACCEPT` | Membuka akses khusus untuk layanan DNS dan Web Server internal. |
| **`#4`** | `forward` | Client → Server | Semua Port Lainnya | `DROP` | Memblokir ICMP (`ping`), SSH (`2221`), dan port non-web dari Client. |
| **`#5`** | `forward` | Server → `all vlan` | `connection-state=new` | `DROP` | Mencegah *lateral movement* dari server DMZ ke jaringan lokal (tetap dapat mengakses internet via `Eth1`). |

### 3. Server Hardening & Services (`Ubuntu-Server-1`)
* **Host Firewall (`UFW`):** Kebijakan *default deny incoming*; akses SSH hanya diizinkan dari subnet Admin (`192.168.21.0/29`), sementara port DNS (`53`) dan Web (`80, 443`) dibuka untuk jaringan lokal.
* **SSH Hardening & `Fail2Ban`:** Memindahkan port SSH dari `22` ke port non-standar **`2221`**, menonaktifkan login `root` (`PermitRootLogin no`) serta kata sandi (`PasswordAuthentication no`), mewajibkan autentikasi **Public Key**, dan memantau percobaan intrusi melalui `Fail2Ban`.
* **DNS Lokal (`Bind9`):** Menyediakan zona *forward* (`portal.lab.local` → `192.168.21.21`) dan *reverse* (`21.168.192.in-addr.arpa`) untuk resolusi nama domain internal.
* **Web Server (`Nginx` + SSL/TLS):** Mengamankan portal internal dengan sertifikat RSA 2048-bit (*Subject Alternative Name*), mengaktifkan protokol **TLS 1.2/1.3**, serta menerapkan pengalihan otomatis (`HTTP 301`) dari port `80` ke HTTPS port `443`.

---

## Validasi Keamanan & Analisis Trafik

Seluruh kontrol keamanan diuji menggunakan skenario *penetration testing* dan inspeksi paket Wireshark:

* **Pemindaian Port Lintas VLAN (`nmap -sS`):** Pemindaian dari `Debian-Client` ke `Debian-Admin` menghasilkan status `filtered` untuk seluruh port. Pemindaian ke `Ubuntu-Server-1` hanya menampilkan port `53, 80, 443` (`open`), sedangkan port SSH `2221` berstatus `filtered` tanpa respons balik (*silent drop*).
* **Isolasi Serangan Layer 2 (`arpspoof`):** Simulasi *ARP Spoofing* pada VLAN 2 terkurung sepenuhnya di segmen Client tanpa memengaruhi tabel ARP di VLAN Admin maupun Server.
* **Inspeksi Paket Wireshark (HTTP vs. HTTPS):**
  * Akses ke `http://portal.lab.local` (port `80`) memperlihatkan permintaan `GET / HTTP/1.1` dalam teks terbuka yang langsung dibalas server dengan `301 Moved Permanently`.
  * Akses ke `https://portal.lab.local` (port `443`) memverifikasi terbentuknya sesi terenkripsi `TLSv1.3` (`Client Hello`, `Server Hello`, `Application Data`) sehingga muatan halaman tidak dapat dibaca melalui *Follow TCP Stream*.

---

## Struktur Repositori

```text
├── configs/
│   ├── cisco-sw1-running-config.txt     # Konfigurasi VLAN & Trunk Cisco IOS
│   ├── mikrotik-1-export.rsc            # Konfigurasi Interface, DHCP, NAT & Firewall
│   └── ubuntu-server/
│       ├── ufw-rules.txt                # Aturan Host Firewall UFW
│       ├── sshd_config                  # Konfigurasi Hardening SSH Port 2221
│       ├── named.conf.options           # Konfigurasi DNS Fowarding & Query
│       ├── named.conf.local             # Konfigurasi Zona DNS Bind9
│       ├── named.conf.db.lab.local      # KOnfigurasi File Foward
│       ├── named.conf.db.192.168.21     # Konfigurasi File Revese
│       └── portal.lab.local.conf        # Virtual Host Nginx HTTPS & Redirect 301
├── docs/
│   ├── Laporan_Dokumentasi_Jaringan_3_Zona.docx
│   └── Laporan_Pengujian_Capture_Wireshark.pdf
│
├── evidence/
│   ├── 01-mikrotik-firewall-counters.png
│   ├── 02-ssh-publickey-auth.png
│   ├── 03-wireshark-https-tls13.png
│   ├── 04-wireshark-http-301-redirect.png
│   └── 05-wireshark-nmap-stealth-scan.png
└── README.md
```

**Penulis:** Muhamad Hikmal Syahputra
